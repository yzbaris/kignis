const std = @import("std");
const rl = @import("raylib");

const ecs_engine = @import("engine");

const App = ecs_engine.App;

const Archetype = ecs_engine.Archetype;
const Query = ecs_engine.Query;

const Engine = ecs_engine.Engine;
const World = ecs_engine.World;
const StaticRenderable = ecs_engine.StaticRenderable;
const Transform = ecs_engine.Transform;

pub fn main(_: std.process.Init) !void {
    const gpa = std.heap.page_allocator;

    try App.init(.{
        .allocator = gpa,
        .title = "Sokoban",
        .window_width = 1200,
        .window_height = 800,
    });
    defer App.close();

    var engine: Engine = .init(gpa);
    defer engine.deinit();

    var world: *World = &engine.world;
    var main_cam = &engine.camera;

    // registering components
    const comp_tr = try world.get_or_register_comp(Transform);
    const comp_static_renderable = try world.get_or_register_comp(StaticRenderable);

    // registering systems
    try engine.add_system(render_static_system);

    // initializations
    // player
    const pl_width: f32 = 10;
    const pl_height: f32 = 10;
    const pl_tr = Transform{ .position = .{ .x = pl_width / 2, .y = pl_height / 2, .z = pl_width / 2 } };

    const ent_pl = world.create_entity();
    const pl_mesh = rl.genMeshCylinder(pl_width / 2, pl_height, 120);
    const pl_model = try rl.loadModelFromMesh(pl_mesh);
    defer rl.unloadModel(pl_model);

    const pl_img = rl.genImageGradientRadial(pl_width, pl_height, 15, .blue, .yellow);
    const pl_texture = try rl.loadTextureFromImage(pl_img);
    defer rl.unloadImage(pl_img);
    defer rl.unloadTexture(pl_texture);
    pl_model.materials[0].maps[@intFromEnum(rl.MaterialMapIndex.albedo)].texture = pl_texture;

    try world.spawn(
        ent_pl,
        &.{
            comp_tr,
            comp_static_renderable,
        },
        &.{
            &pl_tr,
            &StaticRenderable{
                .model = .{ .model = pl_model },
                .tint = .red,
            },
        },
    );

    // plane
    const ent_ground = world.create_entity();
    const ground_mesh = rl.genMeshPlane(100, 100, 10, 10);
    const ground_model = try rl.loadModelFromMesh(ground_mesh);
    defer rl.unloadModel(ground_model);

    const ground_img = rl.genImageChecked(100, 100, pl_width / 2, pl_height / 2, .black, .white);
    const ground_texture = try rl.loadTextureFromImage(ground_img);
    defer rl.unloadImage(ground_img);
    defer rl.unloadTexture(ground_texture);
    ground_model.materials[0].maps[@intFromEnum(rl.MaterialMapIndex.albedo)].texture = ground_texture;

    try world.spawn(
        ent_ground,
        &.{
            comp_tr,
            comp_static_renderable,
        },
        &.{
            &Transform{ .position = .zero() },
            &StaticRenderable{
                .model = .{ .model = ground_model },
                .tint = .white,
            },
        },
    );

    // stones
    const stone_width: f32 = 10;
    const stone_height: f32 = 10;

    const stone_img = rl.genImageGradientRadial(stone_width, stone_height, 50, .brown, .dark_gray);
    const stone_texture = try rl.loadTextureFromImage(stone_img);
    defer rl.unloadImage(stone_img);
    defer rl.unloadTexture(stone_texture);

    const stone_transform_list = [3]Transform{
        Transform{ .position = .{ .x = -20, .y = stone_height / 2, .z = 15 } },
        Transform{ .position = .{ .x = 30, .y = stone_height / 2, .z = 40 } },
        Transform{ .position = .{ .x = 10, .y = stone_height / 2, .z = 25 } },
    };

    //TODO: defer unload models
    for (0..3) |i| {
        const ent_stone = world.create_entity();
        const stone_tr = stone_transform_list[i];
        const stone_mesh = rl.genMeshCube(stone_width, stone_height, stone_width);
        const stone_model = try rl.loadModelFromMesh(stone_mesh);

        stone_model.materials[0].maps[@intFromEnum(rl.MaterialMapIndex.albedo)].texture = stone_texture;

        try world.spawn(
            ent_stone,
            &.{
                comp_tr,
                comp_static_renderable,
            },
            &.{
                &stone_tr,
                &StaticRenderable{
                    .model = .{ .model = stone_model },
                    .tint = .white,
                },
            },
        );
    }

    main_cam.set_pos(.init(-pl_tr.position.x, 60, -pl_tr.position.y));
    main_cam.look_at(pl_tr.position);

    while (!App.is_running()) {
        rl.clearBackground(.sky_blue);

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

        rl.drawModel(renderable.model.model, .init(tr.position.x, tr.position.y, tr.position.z), tr.scale.x, renderable.tint);
    }
}
