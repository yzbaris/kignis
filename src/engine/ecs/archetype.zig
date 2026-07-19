const std = @import("std");

const Entity = @import("entity.zig").Entity;
const ComponentId = @import("component.zig").ComponentId;
const Column = @import("column.zig").Column;

pub const ArctypeMask = u64; //TODO: Rename this

pub const Archetype = struct {
    allocator: std.mem.Allocator,
    mask: ArctypeMask,
    entities: std.ArrayList(Entity),
    columns: std.AutoHashMap(ComponentId, Column),

    pub fn init(allocator: std.mem.Allocator) Archetype {
        return .{
            .allocator = allocator,
            .mask = 0,
            .entities = .empty,
            .columns = .empty,
        };
    }

    pub fn deinit(self: *Archetype) void {
        self.allocator.free(self.entities);

        const column_iter = self.columns.iterator();

        while (column_iter.next()) |*column| {
            column.deinit();
        }

        self.allocator.free(self.columns);
    }

    pub fn add_entity(self: *Archetype, entity: Entity, component_ids: []ComponentId, component_data: []anyopaque) !void {
        try self.entities.append(self.allocator, entity);

        //TODO:  Complete the add entity
        for (component_ids, component_data) |component_id, *component| {
            if (self.columns.get(component_id)) |column| {
                column.add(component);
            }
        }
    }
};
