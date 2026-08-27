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
const Phase = kignis_engine.Phase;
const Editor = kignis_editor.Editor;

const Options = struct {
    editor: bool = false,
    level_path: []const u8 = "examples/level/demo_level.json",
};

pub fn main(init: std.process.Init) !void {
    const gpa = std.heap.page_allocator;

    var app_options: Options = .{};
    const argv = try init.minimal.args.toSlice(init.arena.allocator());

    for (argv[1..], 1..) |arg, idx| {
        if (std.mem.eql(u8, arg, "--editor")) {
            app_options.editor = true;
        } else if (std.mem.eql(u8, arg, "--level") and (idx + 1) < argv.len) {
            app_options.level_path = argv[idx + 1];
        }
    }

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

    var editor: ?Editor(DefaultSceneComponentSet) = if (app_options.editor) .init(gpa) else null;
    defer if (editor) |*e| e.deinit();

    if (editor) |*e| {
        try e.setup(&engine);
        try e.create_scene_entity(.{ .transforms = .{
            .position = .init(12, 44.5, 124),
            .rotation = .init(1, 2, 4),
            .scale = .init(4, 2, 1),
        } });
    }

    var scene: ?Scene(DefaultSceneComponentSet) = if (!app_options.editor) .{ .allocator = gpa } else null;
    defer if (scene) |*s| s.deinit();

    if (scene) |*s| {
        try s.load_scene_from_json(init.io, app_options.level_path, world, &engine.asset_manager);
    }

    engine.camera.frame(.init(1, 0.3, 0.5), .init(1, 1, 1), 6, 1.0);

    try engine.add_system(.render_3d, .stateless(render_static_system));

    while (!App.should_close()) {
        try engine.run_systems();
    }
}

pub fn render_static_system(_: *anyopaque, engine: *Engine) anyerror!void {
    const comp_tr = try engine.world.get_or_register_comp(Transform);
    const comp_static_renderable = try engine.world.get_or_register_comp(StaticRenderable);
    const mask = Archetype.mask_of(&.{ comp_tr, comp_static_renderable });
    var query: Query.QueryIterator = .init(&engine.world, mask);

    while (query.next()) |res| {
        const tr = res.get_const(comp_tr, Transform);
        const renderable = res.get_const(comp_static_renderable, StaticRenderable);

        const model_asset = try engine.asset_manager.get_model(renderable.model);
        rl.drawModel(model_asset.model, .init(tr.position.x, tr.position.y, tr.position.z), tr.scale.x, renderable.tint.to_rl());
    }
}
