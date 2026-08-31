const std = @import("std");
const kignis_engine = @import("engine");

const Allocator = std.mem.Allocator;
const Engine = kignis_engine.Engine;
const Entity = kignis_engine.Entity;
const ComponentId = kignis_engine.ComponentId;
const World = kignis_engine.World;
const Scene = kignis_engine.Scene;
const SceneStructure = kignis_engine.SceneStructure;
const SceneEntity = kignis_engine.SceneEntity;

pub const name_capacity = 63;
pub const NameBuffer = [name_capacity:0]u8;

pub fn make_name(text: []const u8) NameBuffer {
    var buf: NameBuffer = @splat(0);
    const len = @min(text.len, name_capacity);
    @memcpy(buf[0..len], text[0..len]);
    return buf;
}

pub fn name_of(buf: *const NameBuffer) []const u8 {
    return std.mem.sliceTo(buf, 0);
}

pub fn EditorEntity(comptime ComponentSet: type) type {
    return struct {
        name: NameBuffer = @splat(0),
        components: ComponentSet = .{},
        entity: ?Entity = null,
    };
}

pub fn SceneDocument(comptime ComponentSet: type) type {
    return struct {
        const Self = @This();

        pub const Entry = EditorEntity(ComponentSet);
        pub const Structure = SceneStructure(ComponentSet);

        allocator: Allocator,
        arena: std.heap.ArenaAllocator,
        name: NameBuffer,
        entities: std.ArrayList(Entry),
        path: ?[]const u8,
        dirty: bool,

        pub fn init(allocator: Allocator) Self {
            return .{
                .allocator = allocator,
                .arena = .init(allocator),
                .name = make_name("untitled"),
                .entities = .empty,
                .path = null,
                .dirty = false,
            };
        }

        pub fn deinit(self: *Self) void {
            self.entities.deinit(self.allocator);
            self.arena.deinit();
        }

        pub fn reset(self: *Self, scene_name: []const u8) void {
            self.entities.clearRetainingCapacity();
            _ = self.arena.reset(.retain_capacity);
            self.name = make_name(scene_name);
            self.path = null;
            self.dirty = false;
        }

        pub fn add(self: *Self, entry_name: []const u8, components: ComponentSet) !usize {
            try self.entities.append(self.allocator, .{
                .name = make_name(entry_name),
                .components = components,
            });
            self.dirty = true;

            return self.entities.items.len - 1;
        }

        pub fn remove(self: *Self, world: *World, idx: usize) void {
            const entry = &self.entities.items[idx];
            if (entry.entity) |entity| world.remove_entity(entity) catch {};

            _ = self.entities.orderedRemove(idx);
            self.dirty = true;
        }

        pub fn unique_name(self: *Self, base: []const u8) NameBuffer {
            var candidate = make_name(base);
            var suffix: usize = 1;

            while (self.find(name_of(&candidate)) != null) : (suffix += 1) {
                var buf: NameBuffer = @splat(0);
                _ = std.fmt.bufPrint(&buf, "{s}_{d}", .{ base, suffix }) catch return candidate;
                candidate = buf;
            }

            return candidate;
        }

        pub fn find(self: *const Self, entry_name: []const u8) ?usize {
            for (self.entities.items, 0..) |*entry, idx| {
                if (std.mem.eql(u8, name_of(&entry.name), entry_name)) return idx;
            }

            return null;
        }

        pub fn rebuild_world(self: *Self, engine: *Engine) !void {
            engine.world.clear();

            for (self.entities.items) |*entry| {
                entry.entity = null;
                try self.spawn_entry(engine, entry);
            }
        }

        pub fn respawn_entry(self: *Self, engine: *Engine, idx: usize) !void {
            const entry = &self.entities.items[idx];

            if (entry.entity) |entity| {
                engine.world.remove_entity(entity) catch {};
                entry.entity = null;
            }

            try self.spawn_entry(engine, entry);
        }

        pub fn spawn_entry(_: *Self, engine: *Engine, entry: *Entry) !void {
            const fields = @typeInfo(ComponentSet).@"struct".fields;
            if (fields.len == 0) return;

            var comp_ids: [fields.len]ComponentId = undefined;
            var comp_data: [fields.len]*const anyopaque = undefined;
            var resolved: ResolvedStorage(ComponentSet) = undefined;
            var count: usize = 0;

            inline for (fields, 0..) |field, field_idx| {
                const Child = @typeInfo(field.type).optional.child;

                if (@field(entry.components, field.name)) |*value| {
                    if (comptime has_resolve_asset(Child)) {
                        resolved[field_idx] = try value.resolve_asset(&engine.asset_manager);
                        comp_ids[count] = try engine.world.get_or_register_comp(@TypeOf(resolved[field_idx]));
                        comp_data[count] = &resolved[field_idx];
                    } else {
                        comp_ids[count] = try engine.world.get_or_register_comp(Child);
                        comp_data[count] = value;
                    }

                    count += 1;
                }
            }

            if (count == 0) return;

            const entity = engine.world.create_entity();
            try engine.world.spawn(entity, comp_ids[0..count], comp_data[0..count]);
            entry.entity = entity;
        }

        pub fn save(self: *Self, engine: *Engine, asset_path: []const u8) !void {
            const entries = try self.allocator.alloc(SceneEntity(ComponentSet), self.entities.items.len);
            defer self.allocator.free(entries);

            for (self.entities.items, entries) |*src, *dst| {
                dst.* = .{
                    .name = name_of(&src.name),
                    .components = src.components,
                };
            }

            const structure: Structure = .{
                .name = name_of(&self.name),
                .entities = entries,
            };

            const scene: Scene(ComponentSet) = .{};
            try scene.save_scene(engine, structure, asset_path);

            self.path = try self.arena.allocator().dupe(u8, asset_path);
            self.dirty = false;
        }

        pub fn load(self: *Self, engine: *Engine, asset_path: []const u8) !void {
            const file_path = try std.Io.Dir.path.join(self.allocator, &.{ engine.assets_root, asset_path });
            defer self.allocator.free(file_path);

            const content = try std.Io.Dir.cwd().readFileAlloc(
                engine.io,
                file_path,
                self.allocator,
                .limited(8 * 1024 * 1024),
            );
            defer self.allocator.free(content);

            var parsed = try std.json.parseFromSlice(
                Structure,
                self.allocator,
                content,
                .{ .allocate = .alloc_always },
            );
            defer parsed.deinit();

            self.reset(parsed.value.name);

            const arena_alloc = self.arena.allocator();
            for (parsed.value.entities) |scene_entity| {
                var components = scene_entity.components;
                try dupe_strings(ComponentSet, arena_alloc, &components);

                _ = try self.add(scene_entity.name, components);
            }

            self.path = try arena_alloc.dupe(u8, asset_path);
            self.dirty = false;
        }
    };
}

fn has_resolve_asset(comptime T: type) bool {
    if (@typeInfo(T) != .@"struct") return false;

    return @hasDecl(T, "resolve_asset");
}

fn ResolvedType(comptime T: type) type {
    if (!has_resolve_asset(T)) return T;

    const return_type = @typeInfo(@TypeOf(T.resolve_asset)).@"fn".return_type.?;

    return @typeInfo(return_type).error_union.payload;
}

fn ResolvedStorage(comptime ComponentSet: type) type {
    const fields = @typeInfo(ComponentSet).@"struct".fields;

    var types: [fields.len]type = undefined;
    for (fields, 0..) |field, i| {
        types[i] = ResolvedType(@typeInfo(field.type).optional.child);
    }

    const frozen = types;

    return std.meta.Tuple(&frozen);
}

pub fn dupe_strings(comptime T: type, allocator: Allocator, value: *T) !void {
    switch (@typeInfo(T)) {
        .@"struct" => |info| inline for (info.fields) |field| {
            try dupe_strings(field.type, allocator, &@field(value, field.name));
        },
        .optional => |info| {
            if (value.* != null) try dupe_strings(info.child, allocator, &value.*.?);
        },
        .@"union" => |info| {
            if (info.tag_type == null) return;

            switch (value.*) {
                inline else => |_, tag| {
                    const Field = @FieldType(T, @tagName(tag));
                    try dupe_strings(Field, allocator, &@field(value, @tagName(tag)));
                },
            }
        },
        .pointer => |info| {
            if (info.size == .slice and info.child == u8) {
                value.* = try allocator.dupe(u8, value.*);
            }
        },
        else => {},
    }
}
