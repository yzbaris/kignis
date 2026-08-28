const std = @import("std");
const builtin = @import("builtin");

pub const is_web = builtin.target.os.tag == .emscripten;

pub const default_allocator: std.mem.Allocator =
    if (is_web) std.heap.c_allocator else std.heap.smp_allocator;

pub const default_assets_root: []const u8 = if (is_web) "/assets" else "assets";
