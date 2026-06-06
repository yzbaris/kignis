const std = @import("std");

const rl = @import("raylib");
const Debug = @import("debug.zig");

const Config = @import("config.zig");
const Terrain = @import("terrain.zig").Terrain;
const Camera = @import("camera.zig").Camera;
const CharacterAssets = @import("assets.zig").CharacterAssets;
const Player = @import("player.zig").Player;
const Animations = @import("animations.zig");
const AssetLoader = @import("asset_loader.zig");
const AssetBank = AssetLoader.AssetBank;
const Scene = @import("scene.zig").Scene;

pub fn main(init: std.process.Init) !void {
    const gpa = std.heap.page_allocator;
    try Config.load(init.io, gpa);

    var asset_bank: AssetBank = try AssetBank.init(gpa);
    try asset_bank.load(init.io, gpa);
    try asset_bank.load_scene(Config.current.start_scene_path, init.io, gpa);

    set_initials();
    defer rl.closeWindow();
    var scene: Scene = try Scene.build(&asset_bank.curr_scene_file, &asset_bank, gpa);
    defer scene.deinit(gpa);

    var debug_buffer: [4028]u8 = undefined;

    while (!rl.windowShouldClose()) {
        const dt: f32 = rl.getFrameTime();

        if (rl.isKeyPressed(.r)) {
            std.debug.print("Reloading scene \n", .{});

            try asset_bank.load_scene(Config.current.start_scene_path, init.io, gpa);
            scene.deinit(gpa);

            scene = try Scene.build(&asset_bank.curr_scene_file, &asset_bank, gpa);
        }

        scene.update(dt);
        rl.beginDrawing();
        defer rl.endDrawing();

        scene.draw();

        rl.drawRectangle(10, 10, 320, 93, .fade(.sky_blue, 0.5));
        drawDebugText(dt);
        const text = scene.player.animator.debugText(&debug_buffer) catch "debug text too long";
        rl.drawText(text, 20, 40, 20, rl.Color.white);
        rl.drawRectangleLines(10, 10, 320, 93, .blue);
    }
}

fn set_initials() void {
    const config = Config.current;

    const screen_width = config.screen_width;
    const screen_height = config.screen_height;
    rl.setTraceLogLevel(rl.TraceLogLevel.debug);

    rl.initWindow(screen_width, screen_height, "test title");

    if (config.disable_cursor) {
        rl.disableCursor();
    }
    rl.setTargetFPS(config.target_fps);
}

fn drawDebugText(dt: f32) void {
    var buf: [128]u8 = undefined;

    const text = std.fmt.bufPrintZ(
        &buf,
        "FPS: {} | dt: {d:.4}s",
        .{ rl.getFPS(), dt },
    ) catch return;

    rl.drawText(text, 20, 20, 20, rl.Color.white);
}
