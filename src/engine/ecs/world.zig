const std = @import("std");
const ecs_archetype = @import("archetype.zig");
const ecs_component = @import("component.zig");

const Column = @import("column.zig").Column;
const Entity = @import("entity.zig").Entity;
const ComponentId = ecs_component.ComponentId;
const ComponentDataPtr = ecs_component.ComponentDataPtr;
const ComponentMeta = ecs_component.ComponentMeta;

const Archetype = ecs_archetype.Archetype;
const ArchetypeMask = ecs_archetype.ArchetypeMask;
const Allocator = std.mem.Allocator;

pub const ArchetypeLocation = struct {
    archetype_idx: usize,
    row_id: usize,
};

pub const World = struct {
    allocator: Allocator,
    component_registry: std.AutoHashMap(ComponentId, ComponentMeta),
    archetypes: std.ArrayList(Archetype),
    entity_locations: std.AutoHashMap(Entity, ArchetypeLocation),
    next_entity: Entity,
    next_comp_id: ComponentId,

    pub fn init(allocator: Allocator) World {
        return .{
            .allocator = allocator,
            .archetypes = .empty,
            .entity_locations = .init(allocator),
            .component_registry = .init(allocator),
            .next_entity = 1,
            .next_comp_id = 1,
        };
    }

    pub fn deinit(self: *World) void {
        for (self.archetypes.items) |*arche| {
            arche.deinit();
        }

        self.component_registry.deinit();
        self.archetypes.deinit(self.allocator);

        self.entity_locations.deinit();
    }

    pub fn clear(self: *World) void {
        self.deinit();

        self.archetypes = .empty;
        self.entity_locations = .init(self.allocator);
        self.component_registry = .init(self.allocator);
        self.next_comp_id = 1;
        self.next_entity = 1;
    }

    pub fn create_entity(self: *World) Entity {
        const curr_entity = self.next_entity;

        self.next_entity += 1;

        return curr_entity;
    }

    pub fn remove_entity(self: *World, entity: Entity) !void {
        const loc: ArchetypeLocation = self.entity_locations.get(entity) orelse return error.EntityNotFound;

        var arch: *Archetype = &self.archetypes.items[loc.archetype_idx];
        try arch.remove_entity(entity);

        if (loc.row_id < arch.entities.items.len) {
            const swapped_entity = arch.entities.items[loc.row_id];
            try self.entity_locations.put(swapped_entity, .{
                .archetype_idx = loc.archetype_idx,
                .row_id = loc.row_id,
            });
        }

        _ = self.entity_locations.remove(entity);
    }

    pub fn get_or_register_comp(self: *World, comptime T: type) !ComponentId {
        const type_name = @typeName(T);
        var iter = self.component_registry.iterator();

        while (iter.next()) |entry| {
            if (std.mem.eql(u8, entry.value_ptr.name, type_name)) {
                return entry.key_ptr.*;
            }
        }

        const new_comp_id = self.next_comp_id;
        std.debug.assert(new_comp_id <= 63); // bitmask is u64

        try self.component_registry.put(new_comp_id, .init(new_comp_id, T));
        self.next_comp_id += 1;

        return new_comp_id;
    }

    pub fn get_or_register_archetype(self: *World, comp_ids: []const ComponentId) !usize {
        const mask: ArchetypeMask = ecs_archetype.mask_of(comp_ids);

        for (self.archetypes.items, 0..) |*arch, i| {
            if (arch.mask == mask) {
                return i;
            }
        }

        var new_archetype: Archetype = .init(self.allocator);
        for (comp_ids) |comp_id| {
            const comp_meta = self.component_registry.get(comp_id) orelse return error.ComponentNotRegistered;
            try new_archetype.add_component_meta(comp_meta, null);
        }

        try self.archetypes.append(self.allocator, new_archetype);

        return self.archetypes.items.len - 1;
    }

    pub fn spawn(self: *World, entity: Entity, comp_ids: []const ComponentId, comp_data: []const ComponentDataPtr) !void {
        const arche_idx = try self.get_or_register_archetype(comp_ids);
        const arche = &self.archetypes.items[arche_idx];
        const row_idx = try arche.add_entity(entity, comp_ids, comp_data);

        try self.entity_locations.put(entity, .{
            .archetype_idx = arche_idx,
            .row_id = row_idx,
        });
    }

    //     pub fn add_component(self: *World, entity: Entity, comp_id: ComponentId, comp_data: *const anyopaque) !void {
    //         if (self.entity_locations.get(entity)) |loc| {
    //             const curr_archetype = self.archetypes.items[loc.archetype_idx];
    //
    //             const curr_comp_ids = curr_archetype.columns.keyIterator().items;
    //             const curr_comp_data = curr_archetype.columns.valueIterator().items;
    //             var new_comp_ids = try self.allocator.alloc(ComponentId, curr_comp_ids.len + 1);
    //             var new_comp_data = try self.allcator.alloc(ComponentId, curr_comp_ids.len + 1);
    //
    //             @memcpy(new_comp_ids[0..curr_comp_ids.len], curr_comp_ids);
    //             new_comp_ids[curr_comp_ids.len] = comp_id;
    //
    //             var new_archetype = self.get_or_register_archetype(new_comp_ids);
    //
    //             curr_archetype.remove_entity(entity);
    //
    //             new_archetype.add_entity(entity, new_comp_ids, new_comp_data);
    //
    //             return;
    //         }
    //
    //         return error.EntityNotSpawned;
    //     }
};

test "World creates unique entity ids" {
    var world = World.init(std.testing.allocator);
    defer world.deinit();

    const e1 = world.create_entity();
    const e2 = world.create_entity();

    try std.testing.expect(e1 != e2);
    try std.testing.expectEqual(@as(Entity, 1), e1);
    try std.testing.expectEqual(@as(Entity, 2), e2);
}

test "World adds first component to entity" {
    const Position = struct { x: f32, y: f32 };

    var world = World.init(std.testing.allocator);
    defer world.deinit();

    const entity = world.create_entity();

    const comp_id = try world.get_or_register_comp(Position);

    try world.spawn(entity, &.{comp_id}, &.{&Position{
        .x = 1.0,
        .y = 2.0,
    }});

    try std.testing.expectEqual(@as(usize, 1), world.archetypes.items.len);
    try std.testing.expectEqual(@as(usize, 1), world.entity_locations.count());

    const location = world.entity_locations.get(entity).?;
    const arch = &world.archetypes.items[location.archetype_idx];

    try std.testing.expectEqual(@as(usize, 1), arch.entities.items.len);
    try std.testing.expectEqual(entity, arch.entities.items[location.row_id]);
}

test "World stores component data in archetype column" {
    const Position = struct { x: f32, y: f32 };

    var world = World.init(std.testing.allocator);
    defer world.deinit();

    const entity = world.create_entity();

    const comp_id = try world.get_or_register_comp(Position);

    try world.spawn(entity, &.{comp_id}, &.{&Position{
        .x = 3.0,
        .y = 4.0,
    }});

    const location = world.entity_locations.get(entity).?;
    const arch = &world.archetypes.items[location.archetype_idx];

    const position_id = try world.get_or_register_comp(Position);
    const column = arch.columns.getPtr(position_id).?;
    const stored = column.get(Position, location.row_id);

    try std.testing.expectEqual(@as(f32, 3.0), stored.x);
    try std.testing.expectEqual(@as(f32, 4.0), stored.y);
}

test "World remove entity updates swapped entity location" {
    const Position = struct { x: f32, y: f32 };

    var world = World.init(std.testing.allocator);
    defer world.deinit();

    const comp_id = try world.get_or_register_comp(Position);

    const e1 = world.create_entity();
    const e2 = world.create_entity();
    const e3 = world.create_entity();

    try world.spawn(e1, &.{comp_id}, &.{&Position{ .x = 1.0, .y = 0.0 }});
    try world.spawn(e2, &.{comp_id}, &.{&Position{ .x = 2.0, .y = 0.0 }});
    try world.spawn(e3, &.{comp_id}, &.{&Position{ .x = 3.0, .y = 0.0 }});

    try world.remove_entity(e1);

    try std.testing.expectEqual(@as(usize, 2), world.entity_locations.count());
    try std.testing.expect(world.entity_locations.get(e1) == null);

    const e3_loc = world.entity_locations.get(e3).?;
    try std.testing.expectEqual(@as(usize, 0), e3_loc.row_id);

    const arch = &world.archetypes.items[e3_loc.archetype_idx];
    const column = arch.columns.getPtr(comp_id).?;
    const stored = column.get(Position, e3_loc.row_id);
    try std.testing.expectEqual(@as(f32, 3.0), stored.x);
}
