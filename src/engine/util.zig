const std = @import("std");
const Io = std.Io;

pub fn loadJson(
    comptime T: type,
    io: Io,
    allocator: std.mem.Allocator,
    path: []const u8,
) !std.json.Parsed(T) {
    const contents = try Io.Dir.cwd().readFileAlloc(
        io,
        path,
        allocator,
        .limited(1024 * 1024),
    );
    defer allocator.free(contents);

    return try std.json.parseFromSlice(
        T,
        allocator,
        contents,
        .{ .allocate = .alloc_always },
    );
}
