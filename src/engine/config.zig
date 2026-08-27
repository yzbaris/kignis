const std = @import("std");
const util = @import("util.zig");
const Engine = @import("engine.zig").Engine;

const config_path: []const u8 = "./config.json";

pub const Config = struct {
    screen_width: i32 = 400,
    screen_height: i32 = 400,
    start_scene_path: []const u8 = "",
    log_level: u8 = 2, // debug
    disable_cursor: bool = false,
    target_fps: i32 = 60,
};

pub var current = Config{};

pub fn load(engine: *Engine) !void {
    const parsed = try util.load_json_file(Config, engine.io, engine.allocator, config_path);
    current = parsed.value;
}
