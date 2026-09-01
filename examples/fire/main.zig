const rl = @import("raylib");
const std = @import("std");
const kignis_engine = @import("engine");
const Archetype = kignis_engine.Archetype;
const Query = kignis_engine.Query;
const Gui = kignis_engine.Gui;
const App = kignis_engine.App;
const Engine = kignis_engine.Engine;
const World = kignis_engine.World;
const AssetManager = kignis_engine.AssetManager;

const EntityBuilder = kignis_engine.EntityBuilder;
const ComponentId = kignis_engine.ComponentId;
const Transform = kignis_engine.Transform;
const StaticRenderable = kignis_engine.StaticRenderable;
const Color = kignis_engine.Color;
const Vector3 = kignis_engine.Vector3;

const kignis_editor = @import("editor");
const Editor = kignis_editor.Editor;

const WORLD_WIDTH = 200;
const WORLD_HEIGHT = 200;

const BASE_UNIT_HEIGHT = 10;
const BASE_UNIT_WIDTH = 10;

pub const Velocity = struct { dx: f32 = 0.0, dy: f32 = 0.0, drag: f32 = 5.0, max_speed: f32 = 10 };
pub const PlayerController = struct { last_pressed: i64 = 0.0 };
pub const FireState = struct { val: f32 = 0, max: f32 = 10, decay: f32 = 0 };
pub const Spawner = struct { last_spawn_time: i64 = 0.0, spawn_interval: i32 = 5000, curr: usize = 0, max: usize = 10 };
pub const Combustible = struct { val: f32 = 1 };

const FireSceneComponentSet = struct {
    transform: ?Transform = .{ .position = .zero() },
    static_renderable: ?kignis_engine.SceneStaticRenderable = null,
    animated_renderable: ?kignis_engine.AnimatedRenderable = null,
    velocity: ?Velocity = null,
    player_controller: ?PlayerController = null,
    fire_state: ?FireState = null,
    spawner: ?Spawner = null,
    combustible: ?Combustible = null,
};

var prng = std.Random.DefaultPrng.init(12345);
const rand = prng.random();
pub fn main(init: std.process.Init) !void {
    try App.init(.{
        .title = "Fire",
        .window_width = 1200,
        .window_height = 800,
    });
    defer App.close();

    var engine: *Engine = try .create(.{ .io = init.io });
    defer engine.destroy();

    try engine.add_system(.render_3d, .stateless(render_static_system));
    try engine.add_system(.update, .stateless(update_move_system));
    try engine.add_system(.update, .stateless(player_controller_system));
    try engine.add_system(.update, .stateless(debug_system));
    try engine.add_system(.update, .stateless(spawner_system));

    const argv = try init.minimal.args.toSlice(init.arena.allocator());

    var editor_enabled: bool = false;
    for (argv[1..]) |arg| {
        if (std.mem.eql(u8, arg, "--editor")) {
            editor_enabled = true;
        }
    }

    var editor: Editor(FireSceneComponentSet) = undefined;

    if (editor_enabled) {
        editor = .init(engine.allocator);
        try editor.setup(engine);
    } else {
        try init_world(&engine.world, &engine.asset_manager);
    }
    defer if (editor_enabled) editor.deinit();

    engine.camera.frame(.zero(), .init(0, 1, 1), 50, 3);

    try engine.run();
}

pub fn init_world(world: *World, asset_manager: *AssetManager) !void {
    // PLAYER
    {
        const radius = BASE_UNIT_WIDTH / 2;
        const height = BASE_UNIT_HEIGHT;

        const model = try asset_manager.gen_mesh(
            .{
                .cylinder = .{
                    .radius = radius,
                    .height = height,
                },
            },
        );
        const texture = try asset_manager.gen_texture(.{
            .gradient_radial = .{
                .height = height,
                .width = radius, // @NotSure
                .density = 0.8, // @NotSure
                .inner = .beige,
                .outer = .dark_brown,
            },
        });

        try asset_manager.set_texture(model, texture);

        var builder: EntityBuilder = .init(world.allocator, world);
        defer builder.deinit();

        try builder.add_comp(Transform, Transform{ .position = .zero() });
        try builder.add_comp(StaticRenderable, StaticRenderable{ .model = model });
        try builder.add_comp(Velocity, .{});
        try builder.add_comp(PlayerController, .{});
        try builder.add_comp(FireState, .{});
        _ = try builder.finalize();
    }

    // PLANE
    {
        const height = WORLD_HEIGHT;
        const width = WORLD_WIDTH;

        const model = try asset_manager.gen_mesh(
            .{
                .plane = .{
                    .length = WORLD_HEIGHT,
                    .width = WORLD_WIDTH,
                    .res_x = 1,
                    .res_z = 1,
                },
            },
        );

        const texture = try asset_manager.gen_texture(.{
            .checked = .{
                .height = height,
                .width = width,
                .check_x = BASE_UNIT_WIDTH / 4, // @NotSure
                .check_y = BASE_UNIT_HEIGHT / 4, // @NotSure
                .a = .dark_blue,
                .b = .ray_white,
            },
        });
        try asset_manager.set_texture(model, texture);

        var builder: EntityBuilder = .init(world.allocator, world);
        defer builder.deinit();
        try builder.add_comp(Transform, Transform{ .position = .zero() });
        try builder.add_comp(StaticRenderable, StaticRenderable{ .model = model });
        _ = try builder.finalize();
    }

    // Spawner
    {
        var builder: EntityBuilder = .init(world.allocator, world);
        try builder.add_comp(Spawner, .{});
        _ = try builder.finalize();
    }
}

pub fn spawn_combustible(world: *World, asset_manager: *AssetManager) !void {
    var builder: EntityBuilder = .init(world.allocator, world);
    const pos = rand_pos().add(.init(0, BASE_UNIT_HEIGHT / 2, 0));
    try builder.add_comp(Transform, .{ .position = pos });
    try builder.add_comp(Combustible, .{});

    const model = try asset_manager.gen_mesh(.{ .sphere = .{ .radius = BASE_UNIT_WIDTH / 2 } });
    const texture = try asset_manager.gen_texture(.{ .gradient_radial = .{
        .height = 2 * BASE_UNIT_HEIGHT,
        .width = 2 * BASE_UNIT_WIDTH,
        .density = 0.8,
        .inner = .red,
        .outer = .yellow,
    } });
    try asset_manager.set_texture(model, texture);
    try builder.add_comp(StaticRenderable, .{ .model = model });

    _ = try builder.finalize();

    std.debug.print("SPAWNED {}", .{pos});
}

pub fn rand_pos() Vector3 {
    const x: f32 = @floatFromInt(rand.intRangeAtMost(i32, -WORLD_WIDTH + 1, WORLD_WIDTH - 1));
    const z: f32 = @floatFromInt(rand.intRangeAtMost(i32, -WORLD_HEIGHT + 1, WORLD_HEIGHT - 1));

    return .init(x / 2, 0, z / 2);
}

pub fn player_controller_system(_: *anyopaque, engine: *Engine) anyerror!void {
    const comp_player_controll = try engine.world.get_or_register_comp(PlayerController);
    const comp_velocity = try engine.world.get_or_register_comp(Velocity);

    const mask = Archetype.mask_of(&.{ comp_player_controll, comp_velocity });
    var query: Query.QueryIterator = .init(&engine.world, mask);

    const curr_time = std.Io.Timestamp.now(engine.io, .real).toMilliseconds();

    while (query.next()) |res| {
        var controllable = res.get(comp_player_controll, PlayerController);
        var velocity = res.get(comp_velocity, Velocity);

        if ((curr_time - controllable.last_pressed) < 100) continue;

        const speed = 10.0;

        if (rl.isKeyDown(.w)) {
            velocity.dy -= speed;
            controllable.last_pressed = curr_time;
        }
        if (rl.isKeyDown(.s)) {
            velocity.dy += speed;
            controllable.last_pressed = curr_time;
        }
        if (rl.isKeyDown(.a)) {
            velocity.dx -= speed;
            controllable.last_pressed = curr_time;
        }
        if (rl.isKeyDown(.d)) {
            velocity.dx += speed;
            controllable.last_pressed = curr_time;
        }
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

        if (!renderable.visible) continue;

        const model_asset = try engine.asset_manager.get_model(renderable.model);
        rl.drawModel(model_asset.model, .init(tr.position.x, tr.position.y, tr.position.z), tr.scale.x, renderable.tint.to_rl());
    }
}

pub fn update_move_system(_: *anyopaque, engine: *Engine) anyerror!void {
    const comp_tr = try engine.world.get_or_register_comp(Transform);
    const comp_velocity = try engine.world.get_or_register_comp(Velocity);
    const mask = Archetype.mask_of(&.{ comp_tr, comp_velocity });
    var query: Query.QueryIterator = .init(&engine.world, mask);

    const dt = engine.get_frame_time();

    while (query.next()) |res| {
        var tr = res.get(comp_tr, Transform);
        var v = res.get(comp_velocity, Velocity);

        if (v.dx == 0 and v.dy == 0) continue;

        const decay = std.math.exp(-v.drag * dt);

        v.dx *= decay;
        v.dy *= decay;

        if (@abs(v.dx) < 0.001) v.dx = 0.0;
        if (@abs(v.dy) < 0.001) v.dy = 0.0;

        const speed_sq = (v.dx * v.dx) + (v.dy * v.dy);
        if (speed_sq > 0.0) {
            const current_speed = @sqrt(speed_sq);

            if (current_speed > v.max_speed) {
                v.dx = (v.dx / current_speed) * v.max_speed;
                v.dy = (v.dy / current_speed) * v.max_speed;
            }
        }

        tr.position = tr.position.add(.init(v.dx * dt, 0, v.dy * dt));
    }
}

pub fn debug_system(_: *anyopaque, engine: *Engine) anyerror!void {
    const comp_player_controll = try engine.world.get_or_register_comp(PlayerController);
    const comp_tr = try engine.world.get_or_register_comp(Transform);
    const comp_velocity = try engine.world.get_or_register_comp(Velocity);
    const mask = Archetype.mask_of(&.{ comp_tr, comp_player_controll, comp_velocity });
    var query: Query.QueryIterator = .init(&engine.world, mask);

    while (query.next()) |res| {
        const tr = res.get_const(comp_tr, Transform);
        const velocity = res.get_const(comp_velocity, Velocity);
        const pos = tr.position;

        var buffer: [64]u8 = undefined;

        const position_string: [:0]const u8 = try std.fmt.bufPrintZ(&buffer, "X: {d:.2}, Y: {d:.2}, Z: {d:.2}", .{ pos.x, pos.y, pos.z });
        Gui.draw_text(position_string, 20, 10);

        const velocity_str: [:0]const u8 = try std.fmt.bufPrintZ(&buffer, "DX: {d:.2}, DY: {d:.2}", .{ velocity.dx, velocity.dy });
        Gui.draw_text(velocity_str, 20, 30);
    }
}

pub fn spawner_system(_: *anyopaque, engine: *Engine) anyerror!void {
    const comp_spawner = try engine.world.get_or_register_comp(Spawner);

    const mask = Archetype.mask_of(&.{comp_spawner});
    var query: Query.QueryIterator = .init(&engine.world, mask);

    const curr_time = std.Io.Timestamp.now(engine.io, .real).toMilliseconds();

    while (query.next()) |res| {
        var spawner = res.get(comp_spawner, Spawner);

        if (spawner.curr >= spawner.max) continue;

        if ((curr_time - spawner.last_spawn_time) > spawner.spawn_interval) {
            spawner.last_spawn_time = curr_time;
            spawner.curr += 1;

            try spawn_combustible(&engine.world, &engine.asset_manager);
        }
    }
}
