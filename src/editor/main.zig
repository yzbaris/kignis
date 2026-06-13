const std = @import("std");
const rl = @import("raylib");
const engine = @import("engine");
const viewer = @import("viewer.zig");

pub fn main() !void {
    const gpa = std.heap.page_allocator;

    rl.setTraceLogLevel(.debug);
    rl.initWindow(1500, 800, "kignis editor");
    defer rl.closeWindow();

    rl.setTargetFPS(60);

    var model: rl.Model = try engine.Assets.loadModel("assets/models/Mage.glb", gpa);
    defer rl.unloadModel(model);

    const model_animations: []rl.ModelAnimation = try engine.Assets.loadAnimations("assets/animations/Untitled.glb", gpa);
    defer rl.unloadModelAnimations(model_animations);

    var model_viewer: viewer.ModelViewer = try .init(gpa, 100, 200, &model, model_animations);
    defer model_viewer.deinit(gpa);
    var camera = rl.Camera3D{
        .position = .{ .x = 4, .y = 3, .z = 4 },
        .target = .{ .x = 0, .y = 1, .z = 0 },
        .up = .{ .x = 0, .y = 1, .z = 0 },
        .fovy = 45,
        .projection = .perspective,
    };

    while (!rl.windowShouldClose()) {
        model_viewer.update();

        rl.beginDrawing();
        defer rl.endDrawing();

        rl.updateCamera(&camera, .orbital);

        rl.clearBackground(.dark_gray);
        rl.drawText("Kignis Editor", 20, 20, 24, rl.Color.white);
        rl.drawText("Editor UI will live here. Engine code is imported through the build.", 20, 56, 18, rl.Color.light_gray);

        rl.beginMode3D(camera);
        rl.drawCircle3D(.zero(), 5, .one(), 0, rl.Color.blue);
        rl.endMode3D();

        model_viewer.render_gui();
    }
}
