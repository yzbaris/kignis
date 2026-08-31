const std = @import("std");
const ecs_world = @import("world.zig");
const ecs_archetype = @import("archetype.zig");

const ComponentId = @import("component.zig").ComponentId;

const World = ecs_world.World;
const Mask = ecs_archetype.ArchetypeMask;
const Archetype = ecs_archetype.Archetype;

pub const QueryIterator = struct {
    world: *World,
    mask: Mask,
    idx: usize,
    row_idx: usize,

    pub fn init(world: *World, mask: Mask) QueryIterator {
        return .{
            .world = world,
            .mask = mask,
            .idx = 0,
            .row_idx = 0,
        };
    }

    pub fn next(self: *QueryIterator) ?QueryResult {
        while (self.idx < self.world.archetypes.items.len) {
            const arch = &self.world.archetypes.items[self.idx];

            if ((arch.mask & self.mask) != self.mask) {
                self.idx += 1;
                continue;
            }

            if (self.row_idx >= arch.entities.items.len) {
                self.idx += 1;
                self.row_idx = 0;
                continue;
            }
            const row = self.row_idx;
            self.row_idx += 1;

            return .{
                .archetype = arch,
                .row_idx = row,
            };
        }

        return null;
    }
};

pub const QueryResult = struct {
    archetype: *Archetype,
    row_idx: usize,

    pub fn get(self: *const QueryResult, comp_id: ComponentId, comptime T: type) *T {
        return self.archetype.columns.getPtr(comp_id).?.get(T, self.row_idx);
    }

    pub fn get_const(self: *const QueryResult, comp_id: ComponentId, comptime T: type) *const T {
        return self.archetype.columns.getPtr(comp_id).?.get(T, self.row_idx);
    }
};

test "basic  query iterator" {
    var world = World.init(std.testing.allocator);
    defer world.deinit();

    const Position = struct { x: f32, y: f32 };

    const comp_id = try world.get_or_register_comp(Position);
    const num_of_entites = 16;

    for (0..num_of_entites) |i| {
        const entity = world.create_entity();

        try world.spawn(entity, &.{comp_id}, &.{&Position{
            .x = @floatFromInt(i),
            .y = @floatFromInt(2 * i),
        }});
    }

    const mask = ecs_archetype.mask_of(&.{comp_id});
    var query_it: QueryIterator = .init(&world, mask);

    const res_1 = query_it.next();
    try std.testing.expect(res_1 != null);

    const res_2 = query_it.next();
    try std.testing.expect(res_2 != null);
    try std.testing.expect(res_2.?.row_idx == 1);
}

test "query iterator yields each row exactly once" {
    var world = World.init(std.testing.allocator);
    defer world.deinit();

    const Position = struct { x: f32 };
    const Health = struct { hp: u32 };

    const position_id = try world.get_or_register_comp(Position);
    const health_id = try world.get_or_register_comp(Health);

    for (0..3) |i| {
        const entity = world.create_entity();
        try world.spawn(entity, &.{position_id}, &.{&Position{ .x = @floatFromInt(i) }});
    }

    for (0..2) |i| {
        const entity = world.create_entity();
        try world.spawn(
            entity,
            &.{ position_id, health_id },
            &.{ &Position{ .x = @floatFromInt(i) }, &Health{ .hp = 10 } },
        );
    }

    const mask = ecs_archetype.mask_of(&.{position_id});
    var query_it: QueryIterator = .init(&world, mask);

    var seen: usize = 0;
    while (query_it.next()) |_| seen += 1;

    try std.testing.expectEqual(@as(usize, 5), seen);
}

test "query iterator skips empty matching archetype" {
    var world = World.init(std.testing.allocator);
    defer world.deinit();

    const Position = struct { x: f32 };

    const position_id = try world.get_or_register_comp(Position);
    _ = try world.get_or_register_archetype(&.{position_id});

    const mask = ecs_archetype.mask_of(&.{position_id});
    var query_it: QueryIterator = .init(&world, mask);

    try std.testing.expect(query_it.next() == null);
}
