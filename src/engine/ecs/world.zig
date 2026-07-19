const std = @import("std");
const archetype = @import("archetype.zig");
const component = @import("component.zig");

const Column = @import("column.zig").Column;
const Entity = @import("entity.zig").Entity;
const ComponentId = component.ComponentId;

const Archetype = archetype.Archetype;
const Allocator = std.mem.Allocator;

pub const ArchetypeLocation = struct {
    archetype: Archetype, // id would be better
    row_id: usize,
};

pub const World = struct {
    allocator: Allocator,
    component_registry: component.ComponentRegistry,
    archetypes: std.ArrayList(Archetype),
    entity_locations: std.AutoHashMap(Entity, ArchetypeLocation),

    pub fn init(allocator: Allocator) World {
        return .{
            .allocator = allocator,
            .archetypes = .empty,
            .entity_locations = .init(allocator),
            .component_registry = .init(allocator),
        };
    }

    pub fn deinit(self: *World) void {
        self.component_registry.deinit();
    }

    pub fn create_entity(self: *World) Entity {
        _ = self;
        //TODO: create entity
        return .{
            .id = 0,
        };
    }

    pub fn add_component(self: *World, entity_id: Entity, comptime T: type, value: T) !void {
        const comp_id = try self.component_registry.register(T);
        const comp_mask = component.component_mask(comp_id);

        _ = entity_id;
        _ = value;
        _ = comp_mask;
    }
};
