const std = @import("std");
const rl = @import("raylib");
const engine = @import("engine");
const Viewer = @import("viewer.zig").Viewer;
const viewer = @import("viewer.zig");
const Editor = @import("editor.zig").Editor;

pub fn main() !void {
    const gpa = std.heap.page_allocator;
    var arena: std.heap.ArenaAllocator = .init(gpa);
    defer arena.deinit();

    const allocator = arena.allocator();

    rl.setTraceLogLevel(.debug);
    rl.initWindow(1500, 800, "kignis editor");
    defer rl.closeWindow();

    rl.setTargetFPS(60);

    var model: rl.Model = try engine.Assets.loadModel("assets/models/Mage.glb", allocator);
    defer rl.unloadModel(model);

    const model_animations: []rl.ModelAnimation = try engine.Assets.loadAnimations("assets/animations/Untitled.glb", gpa);
    defer rl.unloadModelAnimations(model_animations);

    const model_viewer_int = try Viewer.create(gpa, 100, 200, &model, "Animations");
    var model_viewer: *Viewer = @ptrCast(@alignCast(model_viewer_int.ptr));
    try model_viewer.add_attachment(try viewer.AnimationAttachment.create(gpa, 0, 0, model_animations));

    var shader_model = try rl.loadModelFromMesh(rl.genMeshCube(2, 2, 2));
    defer rl.unloadModel(shader_model);
    const shader_viewer_int = try Viewer.create(gpa, 500, 300, &shader_model, "Shader");
    var shader_viewer: *Viewer = @ptrCast(@alignCast(shader_viewer_int.ptr));
    try shader_viewer.add_attachment(try viewer.ShaderAttachment.create(gpa, try engine.Assets.loadShader(gpa, null, "assets/shaders/solid_color.fs")));

    var shader_model2 = try rl.loadModelFromMesh(rl.genMeshTorus(0.25, 4, 16, 32));
    defer rl.unloadModel(shader_model2);
    const shader_viewer2_int = try Viewer.create(gpa, 800, 300, &shader_model2, "Shader2");
    var shader_viewer2: *Viewer = @ptrCast(@alignCast(shader_viewer2_int.ptr));
    try shader_viewer2.add_attachment(try viewer.ShaderAttachment.create(gpa, try engine.Assets.loadShader(gpa, null, "assets/shaders/solid_color.fs")));

    var editor: Editor = .init(gpa);
    defer editor.deinit();

    try editor.register_view(model_viewer_int);
    try editor.register_view(shader_viewer_int);
    try editor.register_view(shader_viewer2_int);

    while (!rl.windowShouldClose()) {
        editor.run();
    }
}
