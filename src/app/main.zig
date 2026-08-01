const std = @import("std");
const rl = @import("raylib");
const engine = @import("engine");

const Config = engine.Config;
const AssetBank = engine.AssetBank;
const Scene = engine.Scene;
const App = engine.App;
const Engine = engine.Engine;
const ComponentId = engine.ComponentId;

pub fn main(init: std.process.Init) !void {
    _ = init;
    const gpa = std.heap.page_allocator;

    try App.init(.{
        .allocator = gpa,
        .title = "Kignis",
        .window_width = 800,
        .window_height = 1500,
    });
    defer App.close();

    var kignis: Engine = .init(gpa);
    defer kignis.deinit();

    var world = kignis.world;

    const Position = struct { x: f32, y: f32 };

    const comp_pos = try world.get_or_register_comp(Position);

    const player = world.create_entity();
    const player_comp_ids: [1]ComponentId = .{comp_pos};
    const player_comp_data_list = [_]*const anyopaque{&Position{ .x = 4.2, .y = 1.7 }};

    try world.spawn(player, &player_comp_ids, &player_comp_data_list);

    while (!App.is_running()) {}
}
