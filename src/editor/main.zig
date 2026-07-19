const std = @import("std");
const engine = @import("engine");
const ModelAnimationViewer = @import("viewer.zig").ModelAnimationViewer;
const viewer = @import("viewer.zig");
const Editor = @import("editor.zig").Editor;
const App = engine.App;
const Engine = engine.Engine;

pub fn main() !void {
    const gpa = std.heap.page_allocator;

    try App.init(.{
        .allocator = gpa,
        .title = "Kignis",
        .window_width = 1500,
        .window_height = 800,
    });
    defer App.close();

    var kignis: Engine = .init(gpa);
    defer kignis.deinit();

    const mage_model_id = try kignis.asset_manager.load_model("assets/models/Mage.glb");
    const mage_anim_id = try kignis.asset_manager.load_animations("assets/animations/Untitled.glb");
    const model = try kignis.asset_manager.get_model(mage_model_id);
    const animation = try kignis.asset_manager.get_animation(mage_anim_id);

    const model_viewer_int = try ModelAnimationViewer.create(
        .{
            .allocator = gpa,
            .x = 100,
            .y = 200,
            .title = "Model Animation Viewer",
        },
        model,
        animation,
    );
    var model_viewer: *ModelAnimationViewer = @ptrCast(@alignCast(model_viewer_int.ptr));
    try model_viewer.add_attachment(try viewer.AnimationAttachment.create(gpa, 0, 0, animation));

    var editor: Editor = .init(gpa);
    defer editor.deinit();

    try editor.register_view(model_viewer_int);

    while (!App.is_running()) {
        editor.run();
    }
}
