const std = @import("std");
const rl = @import("raylib");
const kignis_engine = @import("engine");

const Config = kignis_engine.Config;
const AssetBank = kignis_engine.AssetBank;
const App = kignis_engine.App;
const Engine = kignis_engine.Engine;
const ComponentId = kignis_engine.ComponentId;
const Model = kignis_engine.AssetManager.Model;
const Animation = kignis_engine.AssetManager.Animation;
const Query = kignis_engine.Query;
const World = kignis_engine.World;
const Archetype = kignis_engine.Archetype;
const StaticRenderable = kignis_engine.StaticRenderable;
const AnimatedRenderable = kignis_engine.AnimatedRenderable;
const Transform = kignis_engine.Transform;
const Phase = kignis_engine.Phase;

const Velocity = struct { speed: f32, acc: f32 };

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
    const comp_static_renderable = try world.get_or_register_comp(StaticRenderable);
    const comp_anim_renderable = try world.get_or_register_comp(AnimatedRenderable);
    const comp_velocity = try world.get_or_register_comp(Velocity);

    try kignis.add_system(render_static_system);
    try kignis.add_system(render_animated_system);
    try kignis.add_system(move_system);
    try kignis.add_system(animation_system);

    for (0..5) |i| {
        const mage_model_id = try kignis.asset_manager.load_model_instance("assets/models/Mage.glb");
        const pos: f32 = @floatFromInt(i);
        const player = world.create_entity();
        const player_comp_ids = [_]ComponentId{ comp_tr, comp_static_renderable, comp_velocity };
        const player_comp_data_list = [_]*const anyopaque{
            &Transform{
                .position = .{
                    .x = pos,
                    .y = 0,
                    .z = pos,
                },
            },
            &StaticRenderable{
                .model = mage_model_id,
            },
            &Velocity{
                .speed = pos / 10,
                .acc = pos / 100,
            },
        };

        try world.spawn(player, &player_comp_ids, &player_comp_data_list);
    }

    for (5..10) |i| {
        const mage_model_id = try kignis.asset_manager.load_model_instance("assets/models/Mage.glb");
        const mage_anim_id = try kignis.asset_manager.load_animations("assets/animations/Untitled.glb");
        const pos: f32 = @floatFromInt(i);
        const player = world.create_entity();
        const player_comp_ids = [_]ComponentId{ comp_tr, comp_anim_renderable, comp_velocity };
        const player_comp_data_list = [_]*const anyopaque{
            &Transform{
                .position = .{
                    .x = pos,
                    .y = 0,
                    .z = pos,
                },
            },
            &AnimatedRenderable{
                .model = mage_model_id,
                .animation = mage_anim_id,
                .anim_idx = i,
            },
            &Velocity{
                .speed = pos / 10,
                .acc = pos / 100,
            },
        };

        try world.spawn(player, &player_comp_ids, &player_comp_data_list);
    }

    while (!App.is_running()) {
        try kignis.run_systems();
    }
}

pub fn render_static_system(engine: *Engine, phase: Phase) anyerror!void {
    if (phase != .render_3d) return;

    const comp_tr: ComponentId = try engine.world.get_or_register_comp(Transform);
    const comp_static_renderable: ComponentId = try engine.world.get_or_register_comp(StaticRenderable);
    const mask = Archetype.mask_of(&.{ comp_tr, comp_static_renderable });

    var query: Query.QueryIterator = .init(&engine.world, mask);

    engine.camera.begin_capture();
    defer engine.camera.end_capture();

    while (query.next()) |res| {
        const tr = res.get_const(comp_tr, Transform);
        const renderable = res.get_const(comp_static_renderable, StaticRenderable);

        rl.drawModel((try engine.asset_manager.get_model(renderable.model)).model, .init(tr.position.x, tr.position.y, tr.position.z), tr.scale.x, .white);
    }
}

pub fn render_animated_system(engine: *Engine, phase: Phase) anyerror!void {
    if (phase != .render_3d) return;
    const comp_tr: ComponentId = try engine.world.get_or_register_comp(Transform);
    const comp_anim_renderable: ComponentId = try engine.world.get_or_register_comp(AnimatedRenderable);
    const mask = Archetype.mask_of(&.{ comp_tr, comp_anim_renderable });

    var query: Query.QueryIterator = .init(&engine.world, mask);

    engine.camera.begin_capture();
    defer engine.camera.end_capture();

    while (query.next()) |res| {
        const tr = res.get_const(comp_tr, Transform);
        const renderable = res.get_const(comp_anim_renderable, AnimatedRenderable);

        const model = try engine.asset_manager.get_model(renderable.model);
        const animations = try engine.asset_manager.get_animation(renderable.animation);

        rl.updateModelAnimation(model.model, animations[renderable.anim_idx], renderable.anim_frame);
        rl.drawModel(model.model, .init(tr.position.x, tr.position.y, tr.position.z), tr.scale.x, .white);
    }
}

pub fn animation_system(engine: *Engine, phase: Phase) anyerror!void {
    if (phase != .render_3d) return;

    const comp_anim_renderable: ComponentId = try engine.world.get_or_register_comp(AnimatedRenderable);

    const mask = Archetype.mask_of(&.{comp_anim_renderable});

    var query: Query.QueryIterator = .init(&engine.world, mask);

    while (query.next()) |res| {
        var renderable = res.get(comp_anim_renderable, AnimatedRenderable);
        const animations = try engine.asset_manager.get_animation(renderable.animation);

        renderable.anim_frame += renderable.anim_speed * engine.get_frame_time();
        if (renderable.anim_frame > @as(f32, @floatFromInt(animations[renderable.anim_idx].keyframeCount))) {
            renderable.anim_frame = 0;
        }
    }
}

pub fn move_system(engine: *Engine, phase: Phase) anyerror!void {
    if (phase != .update) return;

    const comp_tr: ComponentId = try engine.world.get_or_register_comp(Transform);
    const comp_velocity: ComponentId = try engine.world.get_or_register_comp(Velocity);

    const mask = Archetype.mask_of(&.{ comp_tr, comp_velocity });

    var query: Query.QueryIterator = .init(&engine.world, mask);

    while (query.next()) |res| {
        var tr = res.get(comp_tr, Transform);
        var velocity = res.get(comp_velocity, Velocity);
        const delta_time = rl.getFrameTime();

        if (velocity.acc > 0) {
            velocity.speed += velocity.acc * delta_time;
            velocity.acc -= delta_time;
        }

        if (velocity.speed > 0) {
            tr.position.x += velocity.speed * delta_time;
            tr.position.y += velocity.speed * delta_time;
            tr.position.z += velocity.speed * delta_time;
        }
    }
}
