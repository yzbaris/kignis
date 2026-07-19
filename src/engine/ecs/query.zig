const world = @import("world.zig");

const World = world.World;
const Mask = world.ComponentMask;
const Archetype = world.Archetype;

pub const QueryIterator = struct {
    world: *World,
    mask: Mask,
    idx: usize = 0,
    row_idx: usize = 0,

    pub fn next(self: *QueryIterator) ?*QueryResult {
        while (self.idx < self.world.archetypes.items.len) {
            const arch = self.world.archetypes[self.idx];

            if ((arch.mask & self.mask) != self.mask) {
                self.row_idx += 1;
                continue;
            }

            if (self.row_idx >= arch.len) {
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
    archetype: Archetype,
    row_idx: usize,
};
