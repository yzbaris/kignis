const std = @import("std");
const ecs_world = @import("world.zig");
const archetype = @import("archetype.zig");

const World = ecs_world.World;
const Mask = archetype.ArchetypeMask;
const Archetype = archetype.Archetype;

pub const QueryIterator = struct {
    world: *World,
    mask: Mask,
    idx: usize = 0,
    row_idx: usize = 0,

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

    const mask = @as(u64, 1) << @as(u6, @intCast(comp_id));
    var query_it: QueryIterator = .init(&world, mask);

    const res_1 = query_it.next();
    try std.testing.expect(res_1 != null);

    const res_2 = query_it.next();
    try std.testing.expect(res_2 != null);
    try std.testing.expect(res_2.?.row_idx == 1);
}
