const std = @import("std");
const jsn = std.json;
const Io = std.Io;
const Allocator = std.mem.Allocator;
const Alignment = std.mem.Alignment;

pub fn load_json_file(
    comptime T: type,
    io: Io,
    allocator: Allocator,
    path: []const u8,
) !jsn.Parsed(T) {
    const content = try Io.Dir.cwd().readFileAlloc(
        io,
        path,
        allocator,
        .limited(1024 * 1024),
    );
    defer allocator.free(content);

    return load_json_from_content(T, allocator, content);
}

pub fn load_json_from_content(
    comptime T: type,
    allocator: Allocator,
    content: []u8,
) !jsn.Parsed(T) {
    return try jsn.parseFromSlice(
        T,
        allocator,
        content,
        .{ .allocate = .alloc_always },
    );
}

pub fn write_json(
    comptime T: type,
    io: Io,
    allocator: Allocator,
    path: []const u8,
    data: T,
) !void {
    const content = try jsn.Stringify.valueAlloc(allocator, data, .{
        .whitespace = .indent_2,
        .emit_null_optional_fields = false,
    });
    defer allocator.free(content);

    try Io.Dir.cwd().writeFile(io, .{ .sub_path = path, .data = content });
}

pub fn alloc_aligned_bytes(
    allocator: Allocator,
    aligment: Alignment,
    len: usize,
) ![]u8 {
    return switch (aligment) {
        .@"1" => try allocator.alignedAlloc(u8, .@"1", len),
        .@"2" => try allocator.alignedAlloc(u8, .@"2", len),
        .@"4" => try allocator.alignedAlloc(u8, .@"4", len),
        .@"8" => try allocator.alignedAlloc(u8, .@"8", len),
        .@"16" => try allocator.alignedAlloc(u8, .@"16", len),
        .@"32" => try allocator.alignedAlloc(u8, .@"32", len),
        .@"64" => try allocator.alignedAlloc(u8, .@"64", len),
        else => error.UnsupportedAlignment,
    };
}

pub fn free_aligned_bytes(
    allocator: Allocator,
    alignment: Alignment,
    bytes: []u8,
) void {
    switch (alignment) {
        .@"1" => allocator.free(@as([]align(1) u8, @alignCast(bytes))),
        .@"2" => allocator.free(@as([]align(2) u8, @alignCast(bytes))),
        .@"4" => allocator.free(@as([]align(4) u8, @alignCast(bytes))),
        .@"8" => allocator.free(@as([]align(8) u8, @alignCast(bytes))),
        .@"16" => allocator.free(@as([]align(16) u8, @alignCast(bytes))),
        .@"32" => allocator.free(@as([]align(32) u8, @alignCast(bytes))),
        .@"64" => allocator.free(@as([]align(64) u8, @alignCast(bytes))),
        else => @panic("Unsupported alignment"),
    }
}
