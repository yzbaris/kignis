const std = @import("std");
const rl = @import("raylib");
const kignis_engine = @import("engine");

const Config = kignis_engine.Config;
const AssetBank = kignis_engine.AssetBank;
const Scene = kignis_engine.Scene;
const App = kignis_engine.App;
const Engine = kignis_engine.Engine;
const ComponentId = kignis_engine.ComponentId;
const Model = kignis_engine.AssetManager.Model;
const Query = kignis_engine.Query;
const World = kignis_engine.World;
const Archetype = kignis_engine.Archetype;

const Transform = struct { x: f32, y: f32, z: f32 };

pub fn main(init: std.process.Init) !void {
    _ = init;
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

    var world: *World = &kignis.world;

    const comp_tr = try world.get_or_register_comp(Transform);
    const comp_model = try world.get_or_register_comp(Model);

    try kignis.add_system(render_system);

    const mage_model_id = try kignis.asset_manager.load_model("assets/models/Mage.glb");

    const player = world.create_entity();
    const player_comp_ids = [_]ComponentId{ comp_tr, comp_model };
    const player_comp_data_list = [_]*const anyopaque{
        &Transform{
            .x = 0,
            .y = 0,
            .z = 0,
        },
        &try kignis.asset_manager.get_model(mage_model_id),
    };

    try world.spawn(player, &player_comp_ids, &player_comp_data_list);

    kignis.camera.set_target(.{ .x = 0, .y = 0, .z = 0 }, .{ .x = 0, .y = 1, .z = 0 });

    while (!App.is_running()) {
        rl.clearBackground(.white);

        rl.beginDrawing();
        defer rl.endDrawing();
        try kignis.run_systems();
    }
}

pub fn render_system(engine: *Engine) anyerror!void {
    const comp_tr: ComponentId = try engine.world.get_or_register_comp(Transform);
    const comp_model: ComponentId = try engine.world.get_or_register_comp(Model);
    const mask = Archetype.mask_of(&.{ comp_tr, comp_model });

    var query: Query.QueryIterator = .init(&engine.world, mask);

    rl.beginMode3D(engine.camera.cam);
    defer rl.endMode3D();

    while (query.next()) |res| {
        const tr = res.get_const(comp_tr, Transform);
        const model = res.get_const(comp_model, Model);

        rl.drawModel(model.model, .init(tr.x, tr.y, tr.z), 1.0, .white);
    }
}
