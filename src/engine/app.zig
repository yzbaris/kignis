const std = @import("std");
const rl = @import("raylib");

pub const App = struct {
    pub fn init(prop: AppProperties) !void {
        rl.setTargetFPS(prop.target_fps);

        const window_title = try prop.allocator.dupeSentinel(u8, prop.title, 0);
        rl.initWindow(prop.window_width, prop.window_height, window_title);

        const c_val: rl.TraceLogLevel = @enumFromInt(@as(c_int, @intCast(@intFromEnum(prop.log_level))));
        rl.setTraceLogLevel(c_val);
    }

    pub fn close() void {
        rl.closeWindow();
    }

    pub fn should_close() bool {
        return rl.windowShouldClose();
    }
};

const AppProperties = struct {
    allocator: std.mem.Allocator,
    target_fps: i32 = 60,
    title: []const u8 = "Kignis",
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
