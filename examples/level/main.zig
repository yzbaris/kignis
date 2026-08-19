const std = @import("std");
const rl = @import("raylib");
const kignis_engine = @import("engine");
const kignis_editor = @import("editor");

const App = kignis_engine.App;
const Engine = kignis_engine.Engine;
const World = kignis_engine.World;
const Scene = kignis_engine.Scene;
const DefaultSceneComponentSet = kignis_engine.DefaultSceneComponentSet;
const Archetype = kignis_engine.Archetype;
const Query = kignis_engine.Query;
const Transform = kignis_engine.Transform;
const StaticRenderable = kignis_engine.StaticRenderable;

pub fn main(init: std.process.Init) !void {
    const gpa = std.heap.page_allocator;

    try App.init(.{
        .allocator = gpa,
        .title = "level demo",
        .window_width = 800,
        .window_height = 500,
    });
    defer App.close();

    var engine: Engine = .init(gpa);
    defer engine.deinit();

    const world: *World = &engine.world;

    var editor = try kignis_editor.init_editor(gpa, &engine);
    defer editor.deinit();

    const scene: Scene(DefaultSceneComponentSet) = .{ .allocator = gpa };
    try scene.load_scene_from_json(init.io, "examples/level/demo_level.json", world, &engine.asset_manager);

    engine.camera.frame(.init(1, 0.3, 0.5), .init(1, 1, 1), 6, 1.0);

    try engine.add_system(render_static_system);

    while (!App.is_running()) {
        rl.clearBackground(.white);

        rl.beginDrawing();
        defer rl.endDrawing();
        try engine.run_systems();
    }
}

pub fn render_static_system(engine: *Engine) anyerror!void {
    const comp_tr = try engine.world.get_or_register_comp(Transform);
    const comp_static_renderable = try engine.world.get_or_register_comp(StaticRenderable);
    const mask = Archetype.mask_of(&.{ comp_tr, comp_static_renderable });
    var query: Query.QueryIterator = .init(&engine.world, mask);

    engine.camera.begin_capture();
    defer engine.camera.end_capture();

    while (query.next()) |res| {
        const tr = res.get_const(comp_tr, Transform);
        const renderable = res.get_const(comp_static_renderable, StaticRenderable);

        const model_asset = try engine.asset_manager.get_model(renderable.model);
        rl.drawModel(model_asset.model, .init(tr.position.x, tr.position.y, tr.position.z), tr.scale.x, renderable.tint);
    }
}
