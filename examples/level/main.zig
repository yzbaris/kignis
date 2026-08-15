const std = @import("std");
const rl = @import("raylib");
const kignis_engine = @import("engine");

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
        .title = "Kignis",
        .window_width = 800,
        .window_height = 500,
    });
    defer App.close();

    var kignis: Engine = .init(gpa);
    defer kignis.deinit();

    const world: *World = &kignis.world;

    const scene: Scene(DefaultSceneComponentSet) = .{ .allocator = gpa };
    try scene.load_scene_from_json(init.io, "examples/level/demo_level.json", world, &kignis.asset_manager);

    kignis.camera.frame(.init(1, 0.3, 0.5), .init(1, 1, 1), 6, 1.0);

    try kignis.add_system(render_static_system);

    while (!App.is_running()) {
        rl.clearBackground(.white);

        rl.beginDrawing();
        defer rl.endDrawing();
        try kignis.run_systems();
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
