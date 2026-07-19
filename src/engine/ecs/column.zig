const std = @import("std");
const util = @import("../util.zig");

const Allocator = std.mem.Allocator;
const Alignment = std.mem.Alignment;
const ComponentInfo = @import("component.zig").ComponentInfo;

pub const Column = struct {
    raw_bytes: [*]u8,
    count: usize,
    cap: usize,
    allocator: Allocator,
    component_info: ComponentInfo,

    pub fn init(allocator: Allocator, component_info: ComponentInfo) !Column {
        const initial_cap = 8;
        const slice = try util.alloc_aligned_bytes(allocator, component_info.alignment, component_info.size * initial_cap);

        return .{
            .allocator = allocator,
            .raw_bytes = slice.ptr,
            .component_info = component_info,
            .count = 0,
            .cap = initial_cap,
        };
    }

    pub fn deinit(self: *Column) void {
        util.free_aligned_bytes(self.allocator, self.component_info.alignment, self.raw_bytes[0 .. self.cap * self.component_info.size]);
    }

    pub fn get(self: *Column, comptime T: type, index: usize) *T {
        std.debug.assert(index < self.count);

        const offset = index * self.component_info.size;
        const item_ptr = self.raw_bytes + offset;

        return @ptrCast(@alignCast(item_ptr));
    }

    pub fn add(self: *Column, component_ptr: *const anyopaque) !void {
        if (self.count == self.cap) {
            const new_cap = self.cap * 2;

            const old_size = self.cap * self.component_info.size;
            const old_slice = self.raw_bytes[0..old_size];

            const new_slice = try util.alloc_aligned_bytes(self.allocator, self.component_info.alignment, self.component_info.size * new_cap);
            @memcpy(new_slice[0..old_size], old_slice);

            self.raw_bytes = new_slice.ptr;

            util.free_aligned_bytes(self.allocator, self.component_info.alignment, old_slice);

            self.cap = new_cap;
        }

        const start_idx = self.count * self.component_info.size;
        const end_idx = start_idx + self.component_info.size;

        const byte_ptr: [*]const u8 = @ptrCast(component_ptr);
        @memcpy(self.raw_bytes[start_idx..end_idx], byte_ptr[0..self.component_info.size]);

        self.count += 1;
    }

    pub fn remove(self: *Column, index: usize) void {
        std.debug.assert(index < self.count);

        const last_idx = self.count - 1;
        if (index != last_idx) {
            const start_idx = index * self.component_info.size;
            const end_idx = start_idx + self.component_info.size;

            const delete_from_slice = self.raw_bytes[start_idx..end_idx];

            const last_item_start_idx = last_idx * self.component_info.size;
            const last_item_end_idx = last_item_start_idx + self.component_info.size;
            const last_item_slice = self.raw_bytes[last_item_start_idx..last_item_end_idx];

            @memcpy(delete_from_slice, last_item_slice);
        }

        self.count -= 1;
    }
};

test "Column basic operations and memory safety" {
    const Position = struct { x: f32, y: f32 };
    const comp_info: ComponentInfo = .{
        .alignment = std.mem.Alignment.of(Position),
        .size = @sizeOf(Position),
        .id = 1,
        .name = @typeName(Position),
    };

    const testing = std.testing;

    var col = try Column.init(testing.allocator, comp_info);
    defer col.deinit();

    try testing.expectEqual(0, col.count);

    // 1. Test Add
    try col.add(&Position{ .x = 1.0, .y = 2.0 });
    try col.add(&Position{ .x = 3.0, .y = 4.0 });
    try col.add(&Position{ .x = 5.0, .y = 6.0 });

    try testing.expectEqual(3, col.count);

    // 2. Test Get and Mutate
    const p1 = col.get(Position, 0);
    try testing.expectEqual(1.0, p1.x);

    // Mutate the value directly in the buffer
    p1.x = 10.0;
    try testing.expectEqual(10.0, col.get(Position, 0).x);

    // 3. Test Remove (Swap and Pop)
    // Deleting index 0. The element at index 2 (5.0, 6.0) should take its place.
    col.remove(0);

    try testing.expectEqual(2, col.count);
    try testing.expectEqual(5.0, col.get(Position, 0).x); // Validates the swap
    try testing.expectEqual(3.0, col.get(Position, 1).x); // Validates untouched data

    // 4. Test Dynamic Resizing
    // Capacity starts at 8. We currently have 2 elements.
    // Adding 7 more will push count to 9, triggering a resize.
    var i: usize = 0;
    while (i < 7) : (i += 1) {
        try col.add(&Position{ .x = @floatFromInt(i), .y = 0.0 });
    }

    try testing.expectEqual(9, col.count);
    try testing.expectEqual(16, col.cap);
}
