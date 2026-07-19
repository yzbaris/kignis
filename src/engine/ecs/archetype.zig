const std = @import("std");
const component = @import("component.zig");

const Entity = @import("entity.zig").Entity;
const ComponentId = component.ComponentId;
const ComponentInfo = component.ComponentInfo;
const Column = @import("column.zig").Column;

pub const ArctypeMask = u64; //TODO: Rename this

pub const Archetype = struct {
    allocator: std.mem.Allocator,
    mask: ArctypeMask,
    entities: std.ArrayList(Entity),
    columns: std.AutoHashMap(ComponentId, Column),

    pub fn init(allocator: std.mem.Allocator, component_ids: []const ComponentId, component_info_list: []const ComponentInfo) !Archetype {
        var column_map: std.AutoHashMap(ComponentId, Column) = .init(allocator);
        var mask: ArctypeMask = 0;

        for (component_ids, component_info_list) |component_id, component_info| {
            try column_map.put(component_id, try .init(allocator, component_info));
            mask |= @as(u64, 1) << @as(u6, @intCast(component_id));
        }

        return .{
            .allocator = allocator,
            .mask = mask,
            .entities = .empty,
            .columns = column_map,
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

    pub fn add_entity(self: *Archetype, entity: Entity, component_ids: []const ComponentId, component_data: []const *const anyopaque) !void {
        try self.entities.append(self.allocator, entity);

        for (component_ids, component_data) |component_id, comp_data| {
            if (self.columns.getPtr(component_id)) |column| {
                try column.add(comp_data);
            }
        }
    }
};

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

    const comp_info_list = [_]ComponentInfo{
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

    var archetype = try Archetype.init(
        testing.allocator,
        &comp_id_list,
        &comp_info_list,
    );
    defer archetype.deinit();

    const p0 = Position{ .x = 1.0, .y = 2.0 };
    const v0 = Velocity{ .dx = 0.5, .dy = 1.5 };

    const p1 = Position{ .x = 4.0, .y = 6.0 };
    const v1 = Velocity{ .dx = 2.5, .dy = 3.5 };

    try archetype.add_entity(
        1,
        &comp_id_list,
        &[_]*const anyopaque{ &p0, &v0 },
    );

    try archetype.add_entity(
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
