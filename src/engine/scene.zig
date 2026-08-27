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
        allocator: std.mem.Allocator,

        const Self = @This();

        pub fn load_scene_from_json(self: Self, engine: *Engine, path: []const u8) !void {
            var parsed = try util.load_json_file(SceneStructure(ComponentSet), engine.io, self.allocator, path);
            defer parsed.deinit();

            try self.load_scene(parsed.value, &engine.world, &engine.asset_manager);
        }

        pub fn load_scene(_: Self, scene_file: SceneStructure(ComponentSet), world: *World, asset_manager: *AssetManager) !void {
            const fields = @typeInfo(ComponentSet).@"struct".fields;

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

                            var resolved: RuntimeChild = try value.resolve_asset(asset_manager);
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

        pub fn save_scene(_: *Self, scene_file: SceneStructure(ComponentSet), output_path: []const u8) !void {
            try util.write_json(output_path, SceneStructure(ComponentSet), scene_file);
        }

        pub fn deinit(_: *Self) void {}
    };
}
