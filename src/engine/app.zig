const std = @import("std");
const rl = @import("raylib");
const platform = @import("platform.zig");

var threaded: std.Io.Threaded = undefined;
var initialized: bool = false;

pub const App = struct {
    pub fn init(prop: AppProperties) !void {
        threaded = .init(platform.default_allocator, .{});
        initialized = true;

        rl.setTargetFPS(prop.target_fps);
        rl.initWindow(prop.window_width, prop.window_height, prop.title);

        const c_val: rl.TraceLogLevel = @enumFromInt(@as(c_int, @intCast(@intFromEnum(prop.log_level))));
        rl.setTraceLogLevel(c_val);
    }

    pub fn close() void {
        rl.closeWindow();
    }

    pub fn io() std.Io {
        std.debug.assert(initialized);
        return threaded.io();
    }

    pub fn run(ctx: *anyopaque, frame: *const fn (*anyopaque) anyerror!void) !void {
        if (platform.is_web) {} else {
            while (!rl.windowShouldClose()) try frame(ctx);
        }
    }
};

const AppProperties = struct {
    target_fps: i32 = 60,
    title: [:0]const u8 = "Kignis",
    window_width: i32 = 200,
    window_height: i32 = 400,
    log_level: AppLogLevel = AppLogLevel.info,
};

const AppLogLevel = enum(c_int) {
    all = 0,
    trace = 1,
    debug = 2,
    info = 3,
    warning = 4,
    err = 5,
    fatal = 6,
    none = 7,
};
