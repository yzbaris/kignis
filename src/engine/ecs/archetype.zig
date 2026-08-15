const std = @import("std");
const component = @import("component.zig");

const Entity = @import("entity.zig").Entity;
const ComponentId = component.ComponentId;
const ComponentDataPtr = component.ComponentDataPtr;
const ComponentMeta = component.ComponentMeta;
const Column = @import("column.zig").Column;

pub const ArchetypeMask = u64; //TODO: Rename this

pub const Archetype = struct {
    allocator: std.mem.Allocator,
    mask: ArchetypeMask,
    entities: std.ArrayList(Entity),
    columns: std.AutoHashMap(ComponentId, Column),

    pub fn init(allocator: std.mem.Allocator) Archetype {
        return .{
            .allocator = allocator,
            .mask = 0,
            .entities = .empty,
            .columns = .init(allocator),
        };
    }

    pub fn deinit(self: *Archetype) void {
        self.entities.deinit(self.allocator);

        var column_iter = self.columns.valueIterator();

        while (column_iter.next()) |column| {
            column.deinit();
        }

        self.columns.deinit();
    }

    pub fn add_component_meta(self: *Archetype, component_meta: ComponentMeta, default_val: ?*const anyopaque) !void {
        const new_comp_id = component_meta.id;
        if (self.columns.contains(new_comp_id)) {
            return error.ComponentAlreadyExist;
        }

        if (self.entities.items.len > 0 and default_val == null) {
            return error.DefaultValRequired;
        }

        try self.columns.put(new_comp_id, try .init(self.allocator, component_meta));

        var new_column: *Column = self.columns.getPtr(new_comp_id) orelse return error.RuntimeError;

        if (default_val) |val| {
            for (self.entities.items) |_| {
                try new_column.add(val);
            }
        }

        self.mask |= @as(u64, 1) << @as(u6, @intCast(new_comp_id));
    }

    pub fn add_entity(self: *Archetype, entity: Entity, component_ids: []const ComponentId, component_data: []const ComponentDataPtr) !usize {
        try self.entities.append(self.allocator, entity);

        for (component_ids, component_data) |component_id, comp_data| {
            if (self.columns.getPtr(component_id)) |column| {
                try column.add(comp_data);
            }
        }

        return self.entities.items.len - 1;
    }

    pub fn remove_entity(self: *Archetype, entity: Entity) !void {
        var found_idx: ?usize = null;

        for (self.entities.items, 0..) |ent, idx| {
            if (ent == entity) {
                found_idx = idx;
                break;
            }
        }

        const ent_idx = found_idx orelse return error.EntityNotFound;

        var val_it = self.columns.valueIterator();

        while (val_it.next()) |column| {
            column.remove(ent_idx);
        }

        _ = self.entities.swapRemove(ent_idx);
    }
};

pub fn mask_of(comp_ids: []const ComponentId) ArchetypeMask {
    var mask: ArchetypeMask = 0;
    for (comp_ids) |id| {
        mask |= @as(ArchetypeMask, 1) << @as(u6, @intCast(id));
    }
    return mask;
}

test "Archetype stores multiple component columns" {
    const testing = std.testing;

    const Position = struct { x: f32, y: f32 };
    const Velocity = struct { dx: f32, dy: f32 };

    const position_id: ComponentId = 1;
    const velocity_id: ComponentId = 2;

    const comp_id_list = [_]ComponentId{
        position_id,
        velocity_id,
    };

    const comp_info_list = [_]ComponentMeta{
        .{
            .id = position_id,
            .name = @typeName(Position),
            .size = @sizeOf(Position),
            .alignment = std.mem.Alignment.of(Position),
        },
        .{
            .id = velocity_id,
            .name = @typeName(Velocity),
            .size = @sizeOf(Velocity),
            .alignment = std.mem.Alignment.of(Velocity),
        },
    };

    var archetype = Archetype.init(
        testing.allocator,
    );
    defer archetype.deinit();

    for (comp_info_list) |comp_meta| {
        try archetype.add_component_meta(comp_meta, null);
    }

    const p0 = Position{ .x = 1.0, .y = 2.0 };
    const v0 = Velocity{ .dx = 0.5, .dy = 1.5 };

    const p1 = Position{ .x = 4.0, .y = 6.0 };
    const v1 = Velocity{ .dx = 2.5, .dy = 3.5 };

    _ = try archetype.add_entity(
        1,
        &comp_id_list,
        &[_]*const anyopaque{ &p0, &v0 },
    );

    _ = try archetype.add_entity(
        2,
        &comp_id_list,
        &[_]*const anyopaque{ &p1, &v1 },
    );

    try testing.expectEqual(@as(usize, 2), archetype.entities.items.len);
    try testing.expectEqual(@as(Entity, 1), archetype.entities.items[0]);
    try testing.expectEqual(@as(Entity, 2), archetype.entities.items[1]);

    const position_column = archetype.columns.getPtr(position_id).?;
    const velocity_column = archetype.columns.getPtr(velocity_id).?;

    try testing.expectEqual(@as(usize, 2), position_column.count);
    try testing.expectEqual(@as(usize, 2), velocity_column.count);

    const stored_p0 = position_column.get(Position, 0);
    const stored_p1 = position_column.get(Position, 1);

    try testing.expectEqual(@as(f32, 1.0), stored_p0.x);
    try testing.expectEqual(@as(f32, 2.0), stored_p0.y);
    try testing.expectEqual(@as(f32, 4.0), stored_p1.x);
    try testing.expectEqual(@as(f32, 6.0), stored_p1.y);

    const stored_v0 = velocity_column.get(Velocity, 0);
    const stored_v1 = velocity_column.get(Velocity, 1);

    try testing.expectEqual(@as(f32, 0.5), stored_v0.dx);
    try testing.expectEqual(@as(f32, 1.5), stored_v0.dy);
    try testing.expectEqual(@as(f32, 2.5), stored_v1.dx);
    try testing.expectEqual(@as(f32, 3.5), stored_v1.dy);
}
