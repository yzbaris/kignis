const std = @import("std");
const World = @import("world.zig").World;
const Entity = @import("entity.zig").Entity;
const ComponentId = @import("component.zig").ComponentId;

pub const EntityBuilder = struct {
    arena: std.heap.ArenaAllocator,
    comp_id_list: std.ArrayList(ComponentId),
    comp_data_list: std.ArrayList(*anyopaque),
    world: *World,

    pub fn init(allocator: std.mem.Allocator, world: *World) EntityBuilder {
        return .{
            .arena = .init(allocator),
            .world = world,
            .comp_id_list = .empty,
            .comp_data_list = .empty,
        };
    }

    pub fn add_comp(self: *EntityBuilder, comptime T: type, component: T) !void {
        const comp_id = try self.world.get_or_register_comp(T);

        const arena_alloc = self.arena.allocator();

        const ptr = try arena_alloc.create(T);
        ptr.* = component;

        try self.comp_id_list.append(arena_alloc, comp_id);
        try self.comp_data_list.append(arena_alloc, ptr);
    }

    pub fn finalize(self: *EntityBuilder) !Entity {
        const entity_id = self.world.create_entity();

        try self.world.spawn(entity_id, self.comp_id_list.items, self.comp_data_list.items);

        return entity_id;
    }

    pub fn deinit(self: *EntityBuilder) void {
        self.arena.deinit();
    }
};
