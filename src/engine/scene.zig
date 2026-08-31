const std = @import("std");
const util = @import("util.zig");
const ecs_component = @import("ecs/component.zig");

const AssetManager = @import("asset_manager.zig").AssetManager;
const Entity = @import("ecs/entity.zig").Entity;
const World = @import("ecs/world.zig").World;
const Engine = @import("engine.zig").Engine;
const DefaultSceneComponentSet = @import("components.zig").DefaultSceneComponentSet;
const ComponentId = ecs_component.ComponentId;
const ComponentDataPtr = ecs_component.ComponentDataPtr;

pub fn SceneEntity(comptime ComponentSet: type) type {
    return struct { name: []const u8, components: ComponentSet };
}

pub fn SceneStructure(comptime ComponentSet: type) type {
    return struct { name: []const u8, entities: []SceneEntity(ComponentSet) };
}

pub const DefaultSceneStructre = SceneStructure(DefaultSceneComponentSet);

pub fn Scene(comptime ComponentSet: type) type {
    return struct {
        const Self = @This();

        pub fn load_scene_from_json(self: Self, engine: *Engine, scene_asset_path: []const u8) !void {
            const file_path = try std.Io.Dir.path.join(engine.allocator, &.{ engine.assets_root, scene_asset_path });
            defer engine.allocator.free(file_path);

            var parsed = try util.load_json_file(SceneStructure(ComponentSet), engine.io, engine.allocator, file_path);
            defer parsed.deinit();

            try self.load_scene(engine, parsed.value);
        }

        pub fn load_scene(_: Self, engine: *Engine, scene_file: SceneStructure(ComponentSet)) !void {
            const fields = @typeInfo(ComponentSet).@"struct".fields;
            var world = &engine.world;

            for (scene_file.entities) |*scene_entities| {
                var comp_ids: [fields.len]ComponentId = undefined;
                var comp_data: [fields.len]ComponentDataPtr = undefined;
                var count: usize = 0;

                inline for (fields) |field| {
                    const OptChildType = @typeInfo(field.type).optional.child;

                    if (@field(scene_entities.components, field.name)) |*value| {
                        if (comptime @hasDecl(OptChildType, "resolve_asset")) {
                            const ReturnType = @typeInfo(@TypeOf(OptChildType.resolve_asset)).@"fn".return_type.?;
                            const RuntimeChild = @typeInfo(ReturnType).error_union.payload;

                            var resolved: RuntimeChild = try value.resolve_asset(&engine.asset_manager);
                            comp_ids[count] = try world.get_or_register_comp(RuntimeChild);
                            comp_data[count] = &resolved;
                        } else {
                            comp_ids[count] = try world.get_or_register_comp(OptChildType);
                            comp_data[count] = value;
                        }

                        count += 1;
                    }
                }

                const entity = world.create_entity();
                try world.spawn(entity, comp_ids[0..count], comp_data[0..count]);
            }
        }

        pub fn save_scene(_: Self, engine: *Engine, scene_file: SceneStructure(ComponentSet), scene_asset_path: []const u8) !void {
            const file_path = try std.Io.Dir.path.join(engine.allocator, &.{ engine.assets_root, scene_asset_path });
            defer engine.allocator.free(file_path);

            try util.write_json(
                SceneStructure(ComponentSet),
                engine.io,
                engine.allocator,
                file_path,
                scene_file,
            );
        }

        pub fn deinit(_: *Self) void {}
    };
}
