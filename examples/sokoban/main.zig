const std = @import("std");
const rl = @import("raylib");

const ecs_engine = @import("engine");

const App = ecs_engine.App;

const Archetype = ecs_engine.Archetype;
const Query = ecs_engine.Query;

const Engine = ecs_engine.Engine;
const World = ecs_engine.World;
const Scene = ecs_engine.Scene;
const StaticRenderable = ecs_engine.StaticRenderable;
const SceneStaticRenderable = ecs_engine.SceneStaticRenderable;
const Transform = ecs_engine.Transform;
const Vector3 = ecs_engine.Vector3;
const Entity = ecs_engine.Entity;
const ComponentId = ecs_engine.ComponentId;
const AssetManager = ecs_engine.AssetManager;
const Phase = ecs_engine.Phase;
const Platform = ecs_engine.Platform;

const level_paths = [_][]const u8{
    "levels/level_01.json",
    "levels/level_02.json",
    "levels/level_03.json",
    "levels/level_04.json",
    "levels/level_05.json",
};
var level_idx: usize = 0;

pub const Vector2 = struct {
    x: f32,
    y: f32,

    pub fn init(x: f32, y: f32) Vector2 {
        return .{ .x = x, .y = y };
    }

    pub fn to_vec3(self: Vector2) Vector3 {
        return .{ .x = self.x, .y = 0, .z = self.y };
    }

    pub fn sum(self: Vector2, other: Vector2) Vector2 {
        return .init(self.x + other.x, self.y + other.y);
    }

    pub fn eq(self: Vector2, other: Vector2) bool {
        return self.x == other.x and self.y == other.y;
    }
};

const PieceId: type = usize;
pub const BoardPieceComp = struct { id: PieceId, kind: BoardPieceType, grid_pos: Vector2, world_offset: Vector3 };
pub const MoveIntentComp = struct { id: PieceId, move_to: ?Vector2 = null };

pub const PlayerController = struct {
    pub fn control(_: *const PlayerController, board: *SokobanBoard, piece_id: PieceId, move_intent: *MoveIntentComp) !void {
        if (move_intent.move_to != null) return;

        const grid_pos = try board.get_grid_pos(piece_id);

        if (rl.isKeyPressed(.w)) {
            move_intent.move_to = grid_pos.sum(.init(0, -1));
        }

        if (rl.isKeyPressed(.s)) {
            move_intent.move_to = grid_pos.sum(.init(0, 1));
        }

        if (rl.isKeyPressed(.d)) {
            move_intent.move_to = grid_pos.sum(.init(1, 0));
        }

        if (rl.isKeyPressed(.a)) {
            move_intent.move_to = grid_pos.sum(.init(-1, 0));
        }
    }
};

pub const SokobanComponentSet = struct {
    transforms: ?Transform = null,
    static_renderables: ?SceneStaticRenderable = null,
    board_pieces: ?BoardPieceComp = null,
    move_intents: ?MoveIntentComp = null,
    player_controllers: ?PlayerController = null,
};

var game_engine: Engine = undefined;
var sokoban: SokobanBoard = undefined;

pub fn main(init: std.process.Init) !void {
    try App.init(.{
        .title = "Sokoban",
        .window_width = 1200,
        .window_height = 800,
    });
    defer App.close();

    game_engine = .init(.{
        .io = init.io,
        .assets_root = if (Platform.is_web) "/examples/sokoban/assets" else "examples/sokoban/assets",
    });
    defer game_engine.deinit();

    const board_pixel_unit: f32 = 10;
    sokoban = .init(game_engine.allocator, .init(board_pixel_unit));
    defer sokoban.deinit();

    try game_engine.add_system(.update, .bind(SokobanBoard, &sokoban, sokoban_system));
    try game_engine.add_system(.update, .bind(SokobanBoard, &sokoban, board_update_system));
    try game_engine.add_system(.update, .bind(SokobanBoard, &sokoban, player_control_system));
    try game_engine.add_system(.update, .bind(SokobanBoard, &sokoban, move_system));
    try game_engine.add_system(.render_3d, .stateless(render_static_system));

    try sokoban.load(&game_engine, level_paths[level_idx]);
    frame_camera(&game_engine, &sokoban);

    game_engine.run() catch |err| {
        std.debug.print("Engine crashed: {t}", .{err});
        return err;
    };
}

fn frame_camera(engine: *Engine, board: *SokobanBoard) void {
    const unit_size = @as(f32, @floatFromInt(board.grid_options.grid_unit));
    const width = unit_size * board.grid_size.x;
    const height = unit_size * board.grid_size.y;
    const diagonal = @sqrt(width * width + height * height);

    engine.camera.frame(board.get_center_world_pos(), .init(0, 1, 0.9), diagonal, 0.95);
}

pub const SokobanBoard = struct {
    allocator: std.mem.Allocator,
    grid_options: GridOptions,
    map: std.AutoHashMap(PieceId, BoardPieceInfo),
    grid_size: Vector2,

    pub fn init(allocator: std.mem.Allocator, grid_options: GridOptions) SokobanBoard {
        return .{
            .allocator = allocator,
            .map = .init(allocator),
            .grid_options = grid_options,
            .grid_size = .init(1, 1),
        };
    }

    pub fn deinit(self: *SokobanBoard) void {
        self.map.deinit();
    }

    pub fn load(self: *SokobanBoard, engine: *Engine, path: []const u8) !void {
        try self.unload(engine);

        var scene: Scene(SokobanComponentSet) = .{};
        defer scene.deinit();

        try scene.load_scene_from_json(engine, path);

        try self.index_pieces(&engine.world);
    }

    fn unload(self: *SokobanBoard, engine: *Engine) !void {
        const comp_static_renderable = try engine.world.get_or_register_comp(StaticRenderable);
        const mask = Archetype.mask_of(&.{comp_static_renderable});
        var query: Query.QueryIterator = .init(&engine.world, mask);

        while (query.next()) |res| {
            const renderable = res.get_const(comp_static_renderable, StaticRenderable);
            engine.asset_manager.unload_model(renderable.model);
        }

        engine.world.clear();
        self.map.clearRetainingCapacity();
    }

    fn index_pieces(self: *SokobanBoard, world: *World) !void {
        const comp_board_piece = try world.get_or_register_comp(BoardPieceComp);
        const mask = Archetype.mask_of(&.{comp_board_piece});
        var query: Query.QueryIterator = .init(world, mask);

        var max_x: f32 = 0;
        var max_y: f32 = 0;

        while (query.next()) |res| {
            const piece = res.get_const(comp_board_piece, BoardPieceComp);

            try self.map.put(piece.id, .init(piece.id, piece.grid_pos, piece.kind, piece.world_offset));

            max_x = @max(max_x, piece.grid_pos.x);
            max_y = @max(max_y, piece.grid_pos.y);
        }

        self.grid_size = .init(max_x + 1, max_y + 1);
    }

    fn get_piece(self: *SokobanBoard, grid_pos: Vector2) ?*BoardPieceInfo {
        var it = self.map.valueIterator();
        while (it.next()) |piece| {
            if (piece.pos.eq(grid_pos)) return piece;
        }

        return null;
    }

    fn get_piece_of_kind(self: *SokobanBoard, grid_pos: Vector2, kind: BoardPieceType) ?*BoardPieceInfo {
        var it = self.map.valueIterator();
        while (it.next()) |piece| {
            if (piece.kind == kind and piece.pos.eq(grid_pos)) return piece;
        }

        return null;
    }

    pub fn move_piece(self: *SokobanBoard, id: PieceId, to_pos: Vector2) !bool {
        var piece = self.map.getPtr(id) orelse return error.PieceNotFound;
        const curr_grid_pos = piece.pos;

        if (curr_grid_pos.eq(to_pos)) return false;

        const to_move_piece = self.get_piece(to_pos);
        if (to_move_piece != null and to_move_piece.?.kind != .placement) return false;

        piece.pos = to_pos;
        return true;
    }

    pub fn push_piece(self: *SokobanBoard, id: PieceId, to_pos: Vector2) !bool {
        var curr_piece = self.map.getPtr(id) orelse return error.PieceNotFound;
        const curr_grid_pos = curr_piece.pos;

        const push_dir: Vector2 = .init(to_pos.x - curr_grid_pos.x, to_pos.y - curr_grid_pos.y);

        const pushed_pos: Vector2 = .init(to_pos.x + push_dir.x, to_pos.y + push_dir.y);

        if (curr_piece.kind != .player) return false;
        if (curr_grid_pos.eq(to_pos) or curr_grid_pos.eq(pushed_pos)) return false;

        var to_push_piece = self.get_piece_of_kind(to_pos, .stone);
        if (to_push_piece == null) return false;

        const piece_on_pushed = self.get_piece(pushed_pos);
        if (piece_on_pushed == null or piece_on_pushed.?.kind == .placement) {
            to_push_piece.?.pos = pushed_pos;
            curr_piece.pos = to_pos;

            return true;
        }

        return false;
    }

    pub fn is_board_completed(self: *SokobanBoard) bool {
        var it = self.map.valueIterator();
        while (it.next()) |piece| {
            if (piece.kind != .placement) continue;
            if (self.get_piece_of_kind(piece.pos, .stone) == null) return false;
        }

        return true;
    }

    pub fn get_center_world_pos(self: *SokobanBoard) Vector3 {
        const grid_unit: f32 = @as(f32, @floatFromInt(self.grid_options.grid_unit));
        return .init(self.grid_size.x * grid_unit / 2, 0, self.grid_size.y * grid_unit / 2);
    }

    pub fn get_world_pos(self: *SokobanBoard, id: PieceId) !Vector3 {
        const piece = self.map.get(id) orelse return error.PieceNotFound;

        return self._get_world_pos(piece.pos, piece.world_offset);
    }

    pub fn _get_world_pos(self: *SokobanBoard, grid_pos: Vector2, world_offset: Vector3) Vector3 {
        const grid_unit: f32 = @as(f32, @floatFromInt(self.grid_options.grid_unit));

        const new_pos = Vector3.init(grid_pos.x * grid_unit, 0, grid_pos.y * grid_unit).add(world_offset);
        return new_pos;
    }

    pub fn get_grid_pos(self: *SokobanBoard, id: PieceId) !Vector2 {
        const piece = self.map.get(id) orelse return error.PieceNotFound;
        return piece.pos;
    }
};

const GridOptions = struct {
    grid_unit: usize,
    starting_pos: Vector3,
    pub fn init(grid_unit: usize) GridOptions {
        const half_unit: f32 = @as(f32, @floatFromInt(grid_unit)) / 2;
        return .{ .grid_unit = grid_unit, .starting_pos = .init(half_unit, 0, half_unit) };
    }
};

const BoardPieceType = enum { player, wall, stone, placement };
const BoardPieceInfo = struct {
    id: PieceId,
    pos: Vector2,
    kind: BoardPieceType,
    world_offset: Vector3,
    pub fn init(id: PieceId, pos: Vector2, kind: BoardPieceType, world_offset: Vector3) BoardPieceInfo {
        return .{ .id = id, .pos = pos, .kind = kind, .world_offset = world_offset };
    }
};

pub fn sokoban_system(board: *SokobanBoard, engine: *Engine) anyerror!void {
    if (rl.isKeyPressed(.n) or board.is_board_completed()) {
        level_idx = (level_idx + 1) % level_paths.len;
        try board.load(engine, level_paths[level_idx]);
        frame_camera(engine, board);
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

pub fn board_update_system(board: *SokobanBoard, engine: *Engine) anyerror!void {
    const comp_tr = try engine.world.get_or_register_comp(Transform);
    const comp_board_piece = try engine.world.get_or_register_comp(BoardPieceComp);

    const mask = Archetype.mask_of(&.{ comp_tr, comp_board_piece });
    var query: Query.QueryIterator = .init(&engine.world, mask);

    while (query.next()) |res| {
        var tr = res.get(comp_tr, Transform);
        const board_piece = res.get_const(comp_board_piece, BoardPieceComp);

        tr.position = try board.get_world_pos(board_piece.id);
    }
}

pub fn move_system(board: *SokobanBoard, engine: *Engine) anyerror!void {
    const comp_move_intent = try engine.world.get_or_register_comp(MoveIntentComp);

    const mask = Archetype.mask_of(&.{comp_move_intent});
    var query: Query.QueryIterator = .init(&engine.world, mask);

    while (query.next()) |res| {
        var move_intent = res.get(comp_move_intent, MoveIntentComp);

        if (move_intent.move_to != null) {
            if (!try board.move_piece(move_intent.id, move_intent.move_to.?)) {
                _ = try board.push_piece(move_intent.id, move_intent.move_to.?);
            }
            move_intent.move_to = null;
        }
    }
}

pub fn player_control_system(board: *SokobanBoard, engine: *Engine) anyerror!void {
    const comp_board_piece = try engine.world.get_or_register_comp(BoardPieceComp);
    const comp_move_intent = try engine.world.get_or_register_comp(MoveIntentComp);
    const comp_player_cnt = try engine.world.get_or_register_comp(PlayerController);

    const mask = Archetype.mask_of(&.{ comp_board_piece, comp_move_intent, comp_player_cnt });
    var query: Query.QueryIterator = .init(&engine.world, mask);

    while (query.next()) |res| {
        const board_piece = res.get_const(comp_board_piece, BoardPieceComp);
        const move_intent = res.get(comp_move_intent, MoveIntentComp);
        const controller = res.get(comp_player_cnt, PlayerController);

        if (board.is_board_completed()) return;

        try controller.control(board, board_piece.id, move_intent);
    }
}
