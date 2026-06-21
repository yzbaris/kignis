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

    var model_viewer: viewer.Viewer = try .init(100, 200, &model, "Animations");
    try model_viewer.add_attachment(gpa, try viewer.AnimationAttachment.create(gpa, 0, 0, model_animations));
    defer model_viewer.deinit(gpa);

    var shader_model = try rl.loadModelFromMesh(rl.genMeshCube(2, 2, 2));
    defer rl.unloadModel(shader_model);
    var shader_viewer: viewer.Viewer = try .init(500, 300, &shader_model, "Shader");
    try shader_viewer.add_attachment(gpa, try viewer.ShaderAttachment.create(gpa, try engine.Assets.loadShader(gpa, null, "assets/shaders/solid_color.fs")));
    defer shader_viewer.deinit(gpa);

    var shader_model2 = try rl.loadModelFromMesh(rl.genMeshTorus(0.25, 4, 16, 32));
    defer rl.unloadModel(shader_model2);
    var shader_viewer2: viewer.Viewer = try .init(800, 300, &shader_model2, "Shader2");
    try shader_viewer2.add_attachment(gpa, try viewer.ShaderAttachment.create(gpa, try engine.Assets.loadShader(gpa, null, "assets/shaders/solid_color.fs")));
    defer shader_viewer2.deinit(gpa);

    var camera = rl.Camera3D{
        .position = .{ .x = 4, .y = 3, .z = 4 },
        .target = .{ .x = 0, .y = 1, .z = 0 },
        .up = .{ .x = 0, .y = 1, .z = 0 },
        .fovy = 45,
        .projection = .perspective,
    };

    while (!rl.windowShouldClose()) {
        rl.updateCamera(&camera, .orbital);

        model_viewer.update();
        shader_viewer.update();
        shader_viewer2.update();

        rl.beginDrawing();
        defer rl.endDrawing();

        rl.clearBackground(.dark_gray);

        rl.beginMode3D(camera);
        model_viewer.render();
        shader_viewer.render();
        shader_viewer2.render();
        rl.endMode3D();

        model_viewer.render_gui();
        shader_viewer.render_gui();
        shader_viewer2.render_gui();

        rl.drawText("Kignis Editor", 20, 20, 24, rl.Color.white);
    }
}
