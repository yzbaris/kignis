const std = @import("std");
const rl = @import("raylib");
const engine = @import("engine");

const Config = engine.Config;
const AssetBank = engine.AssetBank;
const Scene = engine.Scene;

pub fn main(init: std.process.Init) !void {
    const gpa = std.heap.page_allocator;
    try Config.load(init.io, gpa);

    var asset_bank: AssetBank = try AssetBank.init(gpa);
    try asset_bank.load(init.io, gpa);
    try asset_bank.load_scene(Config.current.start_scene_path, init.io, gpa);

    initWindow();
    defer rl.closeWindow();

    var scene: Scene = try Scene.build(&asset_bank.curr_scene_file, &asset_bank, gpa);
    defer scene.deinit(gpa);

    var debug_buffer: [4028]u8 = undefined;

    while (!rl.windowShouldClose()) {
        const dt: f32 = rl.getFrameTime();

        if (rl.isKeyPressed(.r)) {
            std.debug.print("Reloading scene\n", .{});
            try asset_bank.load_scene(Config.current.start_scene_path, init.io, gpa);
            scene.deinit(gpa);
            scene = try Scene.build(&asset_bank.curr_scene_file, &asset_bank, gpa);
        }

        scene.update(dt);

        rl.beginDrawing();
        defer rl.endDrawing();

        scene.draw();
        drawDebugOverlay(&scene, dt, &debug_buffer);
    }
}

fn initWindow() void {
    const config = Config.current;

    rl.setTraceLogLevel(.debug);
    rl.initWindow(config.screen_width, config.screen_height, "kignis");

    if (config.disable_cursor) {
        rl.disableCursor();
    }

    rl.setTargetFPS(config.target_fps);
}

fn drawDebugOverlay(scene: *Scene, dt: f32, debug_buffer: []u8) void {
    var fps_buffer: [128]u8 = undefined;
    const fps_text = std.fmt.bufPrintZ(
        &fps_buffer,
        "FPS: {} | dt: {d:.4}s",
        .{ rl.getFPS(), dt },
    ) catch return;

    rl.drawRectangle(10, 10, 320, 93, .fade(.sky_blue, 0.5));
    rl.drawText(fps_text, 20, 20, 20, rl.Color.white);

    const animation_text = scene.player.animator.debugText(debug_buffer) catch "debug text too long";
    rl.drawText(animation_text, 20, 40, 20, rl.Color.white);
    rl.drawRectangleLines(10, 10, 320, 93, .blue);
}
