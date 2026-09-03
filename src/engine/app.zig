const std = @import("std");
const rl = @import("raylib");
const platform = @import("platform.zig");

pub const App = struct {
    pub fn init(prop: AppProperties) !void {
        rl.initWindow(prop.window_width, prop.window_height, prop.title);
        rl.setTargetFPS(if (platform.is_web) 0 else prop.target_fps);

        const c_val: rl.TraceLogLevel = @enumFromInt(@as(c_int, @intCast(@intFromEnum(prop.log_level))));
        rl.setTraceLogLevel(c_val);
    }

    pub fn close() void {
        rl.closeWindow();
    }

    pub fn screen_width() f32 {
        return @floatFromInt(rl.getScreenWidth());
    }

    pub fn screen_height() f32 {
        return @floatFromInt(rl.getScreenHeight());
    }

    pub fn run(ctx: *anyopaque, frame: *const fn (*anyopaque) anyerror!void) !void {
        if (platform.is_web) {
            web_frame = frame;
            emscripten_set_main_loop_arg(webTick, ctx, 0, true);
            return; // unreachable in practice the call above throws
        }
        while (!rl.windowShouldClose()) try frame(ctx);
    }
};

extern fn emscripten_set_main_loop_arg(
    func: *const fn (*anyopaque) callconv(.c) void,
    arg: *anyopaque,
    fps: c_int,
    simulate_infinite_loop: bool,
) void;

var web_frame: *const fn (*anyopaque) anyerror!void = undefined;

fn webTick(ctx: *anyopaque) callconv(.c) void {
    web_frame(ctx) catch |err| std.log.err("frame failed: {t}", .{err});
}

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
