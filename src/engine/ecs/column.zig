const std = @import("std");

const Allocator = std.mem.Allocator;
const Alignment = std.mem.Alignment;

pub const Column = struct {
    raw_bytes: [*]u8,
    count: usize,
    cap: usize,
    item_size: usize,
    item_alignment: Alignment,
    allocator: Allocator,

    free_fn: *const fn (allocator: Allocator, bytes: [*]u8, cap: usize, item_size: usize) void,
    grow_fn: *const fn (allocator: Allocator, bytes: [*]u8, old_cap: usize, new_cap: usize, item_size: usize) Allocator.Error![*]u8,

    pub fn init(comptime T: type, allocator: Allocator) !Column {
        const initial_cap = 8;
        const size = @sizeOf(T);
        const alignment: std.mem.Alignment = comptime Alignment.fromByteUnits(@alignOf(T));
        const slice = try allocator.alignedAlloc(u8, alignment, size * initial_cap);

        return .{
            .allocator = allocator,
            .raw_bytes = slice.ptr,
            .count = 0,
            .cap = initial_cap,
            .item_size = size,
            .item_alignment = comptime Alignment.fromByteUnits(@alignOf(T)),
            .free_fn = struct {
                fn do_free(alloc: Allocator, bytes: [*]u8, cap: usize, item_size: usize) void {
                    const total_bytes = cap * item_size;
                    const old_slice = bytes[0..total_bytes];
                    const aligned_slice: []align(@alignOf(T)) u8 = @alignCast(old_slice);

                    alloc.free(aligned_slice);
                }
            }.do_free,
            .grow_fn = struct {
                fn do_grow(alloc: Allocator, bytes: [*]u8, old_cap: usize, new_cap: usize, item_size: usize) Allocator.Error![*]u8 {
                    const old_size = old_cap * item_size;
                    const old_slice = bytes[0..old_size];
                    const align_val = comptime Alignment.fromByteUnits(@alignOf(T));
                    const new_slice = try alloc.alignedAlloc(u8, align_val, item_size * new_cap);
                    @memcpy(new_slice[0..old_size], old_slice);

                    const aligned_old_slice: []align(@alignOf(T)) u8 = @alignCast(old_slice);
                    alloc.free(aligned_old_slice);

                    return new_slice.ptr;
                }
            }.do_grow,
        };
    }

    pub fn deinit(self: *Column) void {
        self.free_fn(self.allocator, self.raw_bytes, self.cap, self.item_size);
    }

    pub fn get(self: *Column, comptime T: type, index: usize) *T {
        std.debug.assert(index < self.count);

        const offset = index * self.item_size;
        const item_ptr = self.raw_bytes + offset;

        return @ptrCast(@alignCast(item_ptr));
    }

    pub fn add(self: *Column, component_ptr: *const anyopaque) !void {
        if (self.count == self.cap) {
            const new_cap = self.cap * 2;
            self.raw_bytes = try self.grow_fn(self.allocator, self.raw_bytes, self.cap, new_cap, self.item_size);
            self.cap = new_cap;
        }

        const start_idx = self.count * self.item_size;
        const end_idx = start_idx + self.item_size;

        const byte_ptr: [*]const u8 = @ptrCast(component_ptr);
        @memcpy(self.raw_bytes[start_idx..end_idx], byte_ptr[0..self.item_size]);

        self.count += 1;
    }

    pub fn remove(self: *Column, index: usize) void {
        std.debug.assert(index < self.count);

        const last_idx = self.count - 1;
        if (index != last_idx) {
            const start_idx = index * self.item_size;
            const end_idx = start_idx + self.item_size;

            const delete_from_slice = self.raw_bytes[start_idx..end_idx];

            const last_item_start_idx = last_idx * self.item_size;
            const last_item_end_idx = last_item_start_idx + self.item_size;
            const last_item_slice = self.raw_bytes[last_item_start_idx..last_item_end_idx];

            @memcpy(delete_from_slice, last_item_slice);
        }

        self.count -= 1;
    }
};

test "Column basic operations and memory safety" {
    const Position = struct { x: f32, y: f32 };
    // We use testing.allocator because it automatically detects memory leaks!
    // If our free_fn is broken, this test will fail.
    const testing = std.testing;

    var col = try Column.init(Position, testing.allocator);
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
