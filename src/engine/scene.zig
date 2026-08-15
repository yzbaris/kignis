const std = @import("std");
const util = @import("util.zig");
const ecs_component = @import("ecs/component.zig");

const Entity = @import("ecs/entity.zig").Entity;
const World = @import("ecs/world.zig").World;
const DefaultComponentSet = @import("components.zig").DefaultComponentSet;
const ComponentId = ecs_component.ComponentId;
const ComponentDataPtr = ecs_component.ComponentDataPtr;

pub fn SceneEntity(comptime ComponentSet: type) type {
    return struct { name: []const u8, components: ComponentSet };
}

pub fn SceneStructure(comptime ComponentSet: type) type {
    return struct { name: []const u8, entities: []SceneEntity(ComponentSet) };
}

pub const DefaultSceneStructre = SceneStructure(DefaultComponentSet);

pub fn Scene(comptime ComponentSet: type) type {
    return struct {
        allocator: std.mem.Allocator,

        const Self = @This();

        pub fn load_scene_from_json(self: Self, io: std.Io, path: []const u8, world: *World) !void {
            var parsed = try util.load_json_file(SceneStructure(ComponentSet), io, self.allocator, path);
            defer parsed.deinit();

            self.load_scene(parsed.value, world);
        }

        pub fn load_scene(_: Self, scene_file: SceneStructure(ComponentSet), world: *World) void {
            const fields = @typeInfo(ComponentSet).@"struct".fields;

            for (scene_file.entities) |*scene_entities| {
                var comp_ids: [fields.len]ComponentId = undefined;
                var comp_data: [fields.len]ComponentDataPtr = undefined;
                var count: usize = 0;

                inline for (fields) |field| {
                    const OptChildType = @typeInfo(field.type).optional.child;

                    if (&@field(scene_entities.components, field.name)) |value_ptr| {
                        if (value_ptr.*) |*value| {
                            comp_ids[count] = try world.get_or_register_comp(OptChildType);
                            comp_data[count] = value;
                            count += 1;
                        }
                    }
                }

                const entity = world.create_entity();
                world.spawn(entity, comp_ids, comp_data);
            }
        }

        pub fn deinit(_: *Self) void {}
    };
}
