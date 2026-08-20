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
const Vector3 = ecs_engine.Vector3;
const Entity = ecs_engine.Entity;
const ComponentId = ecs_engine.ComponentId;
const AssetManager = ecs_engine.AssetManager;
const Handles = ecs_engine.Handles;
const Phase = ecs_engine.Phase;

pub const Vector2 = struct {
    x: f32,
    y: f32,

    pub fn init(x: f32, y: f32) Vector2 {
        return .{ .x = x, .y = y };
    }

    pub fn to_vec3(self: *Vector2) Vector3 {
        return .{ .x = self.x, .y = 0, .z = self.y };
    }

    pub fn sum(self: *Vector2, other: Vector2) Vector2 {
        return .init(self.x + other.x, self.y + other.y);
    }

    pub fn eq(self: *Vector2, other: Vector2) bool {
        return self.x == other.x and self.y == other.y;
    }
};

const PieceId: type = usize;
pub const BoardPieceComp = struct { board: *SokobanBoard, id: PieceId };
pub const MoveIntentComp = struct { board: *SokobanBoard, id: PieceId, move_to: ?Vector2 };

pub const PlayerController = struct {
    pub fn control(_: *const PlayerController, board_piece: *const BoardPieceComp, move_intent: *MoveIntentComp) !void {
        if (move_intent.move_to != null) return;

        var grid_pos = try board_piece.board.get_grid_pos(board_piece.id);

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

pub fn main(init: std.process.Init) !void {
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

    const world: *World = &engine.world;
    var main_cam = &engine.camera;

    try engine.add_system(board_update_system);
    try engine.add_system(render_static_system);
    try engine.add_system(player_control_system);
    try engine.add_system(move_system);

    const board_pixel_unit: f32 = 10;
    const board_size: Vector2 = .init(8, 8);
    var sokoban: SokobanBoard = .init(gpa, .init(board_pixel_unit));
    try sokoban.load(world, &engine.asset_manager, try .gen_rand(gpa, init.io, board_size));

    const unit_size = @as(f32, @floatFromInt(sokoban.grid_options.grid_unit));
    const diagonal = @sqrt((unit_size * sokoban.grid_size.x) * (unit_size * sokoban.grid_size.x) + (unit_size * sokoban.grid_size.y) * (unit_size * sokoban.grid_size.y));

    main_cam.frame(sokoban.get_center_world_pos(), .init(0, 1, 0.9), diagonal, 0.95);

    while (!App.is_running()) {
        if (rl.isKeyPressed(.n) or sokoban.is_board_completed()) {
            try sokoban.load(&engine.world, &engine.asset_manager, try .gen_rand(gpa, init.io, board_size));
        }

        try engine.run_systems();
    }
}

pub const SokobanBoard = struct {
    allocator: std.mem.Allocator,
    grid_options: GridOptions,
    map: std.AutoHashMap(PieceId, BoardPieceInfo),
    grid_size: Vector2,
    level: ?SokobanLevel,
    _next_id: PieceId,
    _model_list: std.ArrayList(Handles.ModelHandle),

    pub fn init(allocator: std.mem.Allocator, grid_options: GridOptions) SokobanBoard {
        return .{
            .allocator = allocator,
            .map = .init(allocator),
            .grid_options = grid_options,
            .grid_size = .init(1, 1),
            .level = null,
            ._next_id = 0,
            ._model_list = .empty,
        };
    }

    pub fn deinit(self: *SokobanBoard, asset_manager: *AssetManager) void {
        self.map.deinit();
        for (self._model_list.items) |model_id| {
            asset_manager.unload_model(model_id);
        }
        self._model_list.deinit(self.allocator);
    }

    pub fn load(self: *SokobanBoard, world: *World, asset_manager: *AssetManager, level: SokobanLevel) !void {
        self.deinit(asset_manager);
        world.clear();
        if (self.level != null) self.level.?.deinit();

        self.level = level;
        self.map = .init(self.allocator);
        self._model_list = .empty;

        self.grid_size = level.size;

        try self.create_grid(world, asset_manager, level.size);

        try self.create_pl(world, asset_manager, level.pl_pos);

        for (level.stone_list) |stone_pos| try self.create_stone(world, asset_manager, stone_pos);
        for (level.placement_list) |placement_pos| try self.create_placement(world, asset_manager, placement_pos);
        for (level.wall_list) |wall_pos| try self.create_wall(world, asset_manager, wall_pos);
    }

    pub fn add_piece(self: *SokobanBoard, grid_pos: Vector2, kind: BoardPieceType, world_offset: Vector3) !PieceId {
        const id = self.gen_id();

        try self.map.put(id, .init(id, grid_pos, kind, world_offset));

        return id;
    }

    fn spawn(self: *SokobanBoard, world: *World, pos: Vector3, model_idx: usize, options: BoardPieceSpawnOptions) !void {
        var comp_ids: [5]ComponentId = undefined;
        var comp_data: [5]*const anyopaque = undefined;
        var n: usize = 0;

        const tr: Transform = .{ .position = pos };
        comp_ids[n] = try world.get_or_register_comp(Transform);
        comp_data[n] = &tr;
        n += 1;

        const renderable: StaticRenderable = .{
            .model = self._model_list.items[model_idx],
            .tint = .white,
        };
        comp_ids[n] = try world.get_or_register_comp(StaticRenderable);
        comp_data[n] = &renderable;
        n += 1;

        if (options.piece_id != null) {
            const board_piece_comp: BoardPieceComp = .{
                .board = self,
                .id = options.piece_id.?,
            };

            comp_ids[n] = try world.get_or_register_comp(BoardPieceComp);
            comp_data[n] = &board_piece_comp;
            n += 1;

            if (options.is_movable) {
                comp_ids[n] = try world.get_or_register_comp(MoveIntentComp);
                comp_data[n] = &MoveIntentComp{
                    .board = self,
                    .id = options.piece_id.?,
                    .move_to = null,
                };
                n += 1;
            }
        }

        if (options.is_player) {
            comp_ids[n] = try world.get_or_register_comp(PlayerController);
            comp_data[n] = &PlayerController{};
            n += 1;
        }

        const ent = world.create_entity();
        try world.spawn(ent, comp_ids[0..n], comp_data[0..n]);
    }

    fn create_grid(self: *SokobanBoard, world: *World, asset_manager: *AssetManager, grid_size: Vector2) !void {
        const unit_size: f32 = @as(f32, @floatFromInt(self.grid_options.grid_unit));
        const width = grid_size.x * unit_size;
        const height = grid_size.y * unit_size;
        const mesh = rl.genMeshPlane(width, height, 10, 10);
        const model = try rl.loadModelFromMesh(mesh);

        const img = rl.genImageChecked(@intFromFloat(width), @intFromFloat(height), @intFromFloat(unit_size), @intFromFloat(unit_size), .black, .white);
        const texture = try rl.loadTextureFromImage(img);
        defer rl.unloadImage(img);
        model.materials[0].maps[@intFromEnum(rl.MaterialMapIndex.albedo)].texture = texture;

        const asset_id = try asset_manager.register_model(model, texture);
        try self._model_list.append(self.allocator, asset_id);

        const grid_world_pos = self._get_world_pos(.init(0, 0), self.get_center_world_pos());

        try self.spawn(world, grid_world_pos, self._model_list.items.len - 1, .{});
    }

    fn create_pl(self: *SokobanBoard, world: *World, asset_manager: *AssetManager, grid_pos: Vector2) !void {
        const width: f32 = 10;
        const height: f32 = 10;
        const offset = width / 2;
        const piece_id = try self.add_piece(grid_pos, .player, .init(offset, offset, offset));
        const pos: Vector3 = try self.get_world_pos(piece_id);

        const mesh = rl.genMeshCylinder(width / 2, height, 120);
        const model = try rl.loadModelFromMesh(mesh);

        const img = rl.genImageGradientSquare(width * width, height * height, 0.9, .dark_purple, .red);
        defer rl.unloadImage(img);

        const texture = try rl.loadTextureFromImage(img);
        model.materials[0].maps[@intFromEnum(rl.MaterialMapIndex.albedo)].texture = texture;

        const asset_id = try asset_manager.register_model(model, texture);
        try self._model_list.append(self.allocator, asset_id);

        try self.spawn(world, pos, self._model_list.items.len - 1, .{
            .piece_id = piece_id,
            .is_player = true,
            .is_movable = true,
        });
    }

    fn create_stone(self: *SokobanBoard, world: *World, asset_manager: *AssetManager, grid_pos: Vector2) !void {
        const width: f32 = 10;
        const height: f32 = 10;
        const offset: f32 = width / 2;

        const piece_id = try self.add_piece(grid_pos, .stone, .init(offset, offset, offset));

        const pos: Vector3 = try self.get_world_pos(piece_id);
        const img = rl.genImageGradientRadial(width * width, height * height, 0.4, .gray, .dark_gray);
        const texture = try rl.loadTextureFromImage(img);
        defer rl.unloadImage(img);

        const mesh = rl.genMeshSphere(width / 2, height, 7);
        const model = try rl.loadModelFromMesh(mesh);
        model.materials[0].maps[@intFromEnum(rl.MaterialMapIndex.albedo)].texture = texture;

        const asset_id = try asset_manager.register_model(model, texture);
        try self._model_list.append(self.allocator, asset_id);

        try self.spawn(world, pos, self._model_list.items.len - 1, .{
            .piece_id = piece_id,
            .is_movable = true,
        });
    }

    fn create_wall(self: *SokobanBoard, world: *World, asset_manager: *AssetManager, grid_pos: Vector2) !void {
        const width: f32 = 10;
        const height: f32 = 10;
        const offset: f32 = 5;

        const piece_id = try self.add_piece(grid_pos, .wall, .init(offset, offset, offset));
        const pos: Vector3 = try self.get_world_pos(piece_id);
        const img = rl.genImageGradientRadial(width * width, height * height, 0.4, .gray, .dark_gray);
        const texture = try rl.loadTextureFromImage(img);
        defer rl.unloadImage(img);

        const mesh = rl.genMeshCube(width, height, width);
        const model = try rl.loadModelFromMesh(mesh);
        model.materials[0].maps[@intFromEnum(rl.MaterialMapIndex.albedo)].texture = texture;

        const asset_id = try asset_manager.register_model(model, texture);
        try self._model_list.append(self.allocator, asset_id);

        try self.spawn(world, pos, self._model_list.items.len - 1, .{ .piece_id = piece_id });
    }

    fn create_placement(self: *SokobanBoard, world: *World, asset_manager: *AssetManager, grid_pos: Vector2) !void {
        const width: f32 = 10;
        const height: f32 = 1;
        const offset: f32 = 5;

        const piece_id = try self.add_piece(grid_pos, .placement, .init(offset, 0.1, offset));
        const pos: Vector3 = try self.get_world_pos(piece_id);
        const img = rl.genImageGradientRadial(width * width, height * height, 0.4, .yellow, .sky_blue);
        const texture = try rl.loadTextureFromImage(img);
        defer rl.unloadImage(img);

        const mesh = rl.genMeshCube(width, height, width);
        const model = try rl.loadModelFromMesh(mesh);
        model.materials[0].maps[@intFromEnum(rl.MaterialMapIndex.albedo)].texture = texture;

        const asset_id = try asset_manager.register_model(model, texture);
        try self._model_list.append(self.allocator, asset_id);

        try self.spawn(world, pos, self._model_list.items.len - 1, .{ .piece_id = piece_id });
    }

    fn get_piece(self: *SokobanBoard, grid_pos: Vector2) ?*BoardPieceInfo {
        var it = self.map.valueIterator();
        while (it.next()) |piece| {
            if (piece.pos.eq(grid_pos)) return piece;
        }

        return null;
    }

    pub fn move_piece(self: *SokobanBoard, id: PieceId, to_pos: Vector2) !bool {
        var piece = self.map.getPtr(id) orelse return error.PieceNotFound;
        var curr_grid_pos = piece.pos;

        if (curr_grid_pos.eq(to_pos)) return false;

        const to_move_piece = self.get_piece(to_pos);
        if (to_move_piece != null and to_move_piece.?.kind != .placement) return false;

        piece.pos = to_pos;
        return true;
    }

    pub fn push_piece(self: *SokobanBoard, id: PieceId, to_pos: Vector2) !bool {
        var curr_piece = self.map.getPtr(id) orelse return error.PieceNotFound;
        var curr_grid_pos = curr_piece.pos;

        const push_dir: Vector2 = .init(to_pos.x - curr_grid_pos.x, to_pos.y - curr_grid_pos.y);

        const pushed_pos: Vector2 = .init(to_pos.x + push_dir.x, to_pos.y + push_dir.y);

        if (curr_piece.kind != .player) return false;
        if (curr_grid_pos.eq(to_pos) or curr_grid_pos.eq(pushed_pos)) return false;

        var to_push_piece = self.get_piece(to_pos);
        if (to_push_piece == null or to_push_piece.?.kind != .stone) return false;

        const piece_on_pushed = self.get_piece(pushed_pos);
        if (piece_on_pushed == null or (piece_on_pushed != null and piece_on_pushed.?.kind == .placement)) {
            to_push_piece.?.pos = pushed_pos;
            curr_piece.pos = to_pos;

            return true;
        }

        return false;
    }

    pub fn is_board_completed(self: *SokobanBoard) bool {
        var stone_total_pos: Vector2 = .init(0, 0);
        var placement_total_pos: Vector2 = .init(0, 0);
        var it = self.map.valueIterator();
        while (it.next()) |piece| {
            if (piece.kind == .stone) stone_total_pos = stone_total_pos.sum(piece.pos);
            if (piece.kind == .placement) placement_total_pos = placement_total_pos.sum(piece.pos);
        }
        return stone_total_pos.eq(placement_total_pos);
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

    pub fn grid_pos_to_world(self: *SokobanBoard, grid_pos: Vector2) Vector3 {
        const offset = Vector3.zero();
        const grid_unit: f32 = self.grid_options.grid_unit;
        return Vector3.init(grid_pos.x * grid_unit, 0, grid_pos.y * grid_unit).add(offset);
    }

    pub fn gen_id(self: *SokobanBoard) PieceId {
        self._next_id += 1;
        return self._next_id - 1;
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

const SokobanLevel = struct {
    allocator: std.mem.Allocator,
    size: Vector2,
    pl_pos: Vector2,
    stone_list: []const Vector2,
    placement_list: []const Vector2,
    wall_list: []const Vector2,

    pub fn init(allocator: std.mem.Allocator, size: Vector2, pl_pos: Vector2, stone_list: []const Vector2, placement_list: []const Vector2, wall_list: []const Vector2) SokobanLevel {
        return .{
            .allocator = allocator,
            .size = size,
            .pl_pos = pl_pos,
            .stone_list = stone_list,
            .placement_list = placement_list,
            .wall_list = wall_list,
        };
    }

    pub fn deinit(self: *SokobanLevel) void {
        self.allocator.free(self.stone_list);
        self.allocator.free(self.placement_list);
        self.allocator.free(self.wall_list);
    }

    pub fn gen_rand(allocator: std.mem.Allocator, io: std.Io, size: Vector2) !SokobanLevel {
        const width: usize = @intFromFloat(size.x);
        const height: usize = @intFromFloat(size.y);

        const rng_impl: std.Random.IoSource = .{ .io = io };
        const rand = rng_impl.interface();

        var max_stone_count: usize = ((width + height) / 6);
        if (max_stone_count <= 1) {
            max_stone_count = 2;
        }
        const stone_count = rand.intRangeAtMost(usize, 1, max_stone_count);

        const stone_list = try allocator.alloc(Vector2, stone_count);
        for (0..stone_count) |i| {
            const x_pos: f32 = @floatFromInt(rand.intRangeAtMost(usize, 2, width - 2));
            const y_pos: f32 = @floatFromInt(rand.intRangeAtMost(usize, 2, height - 2));
            stone_list[i] = .init(x_pos, y_pos);
        }

        const placement_list = try allocator.alloc(Vector2, stone_count);
        for (0..stone_count) |i| {
            const x_pos: f32 = @floatFromInt(rand.intRangeAtMost(usize, 1, width - 2));
            const y_pos: f32 = @floatFromInt(rand.intRangeAtMost(usize, 1, height - 2));
            placement_list[i] = .init(x_pos, y_pos);
        }

        const wall_count: usize = width * height;
        const wall_list = try allocator.alloc(Vector2, wall_count);
        var wall_idx: usize = 0;

        for (0..width) |x_pos| {
            const x: f32 = @floatFromInt(x_pos);
            wall_list[wall_idx] = .init(x, 0);
            wall_idx += 1;

            wall_list[wall_idx] = .init(x, size.y - 1);
            wall_idx += 1;
        }

        for (1..height - 1) |y_pos| {
            const y: f32 = @floatFromInt(y_pos);
            wall_list[wall_idx] = .init(0, y);
            wall_idx += 1;

            wall_list[wall_idx] = .init(size.x - 1, y);
            wall_idx += 1;
        }

        const pl_x_pos: f32 = @floatFromInt(rand.intRangeAtMost(usize, 1, width - 2));
        const pl_y_pos: f32 = @floatFromInt(rand.intRangeAtMost(usize, 1, height - 2));

        const pl_pos: Vector2 = .init(pl_x_pos, pl_y_pos);

        return .init(allocator, size, pl_pos, stone_list, placement_list, wall_list);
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

const BoardPieceSpawnOptions = struct {
    piece_id: ?PieceId = null,
    is_player: bool = false,
    is_movable: bool = false,
};

pub fn render_static_system(engine: *Engine, phase: Phase) anyerror!void {
    if (phase != .render_3d) return;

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

pub fn board_update_system(engine: *Engine, phase: Phase) anyerror!void {
    if (phase != .update) return;

    const comp_tr = try engine.world.get_or_register_comp(Transform);
    const comp_board_piece = try engine.world.get_or_register_comp(BoardPieceComp);

    const mask = Archetype.mask_of(&.{ comp_tr, comp_board_piece });
    var query: Query.QueryIterator = .init(&engine.world, mask);

    while (query.next()) |res| {
        var tr = res.get(comp_tr, Transform);
        const board_piece = res.get_const(comp_board_piece, BoardPieceComp);

        tr.position = try board_piece.board.get_world_pos(board_piece.id);
    }
}

pub fn move_system(engine: *Engine, phase: Phase) anyerror!void {
    if (phase != .update) return;

    const comp_move_intent = try engine.world.get_or_register_comp(MoveIntentComp);

    const mask = Archetype.mask_of(&.{comp_move_intent});
    var query: Query.QueryIterator = .init(&engine.world, mask);

    while (query.next()) |res| {
        var move_intent = res.get(comp_move_intent, MoveIntentComp);

        if (move_intent.move_to != null) {
            var board = move_intent.board;

            if (!try board.move_piece(move_intent.id, move_intent.move_to.?)) {
                _ = try board.push_piece(move_intent.id, move_intent.move_to.?);
            }
            move_intent.move_to = null;
        }
    }
}

pub fn player_control_system(engine: *Engine, phase: Phase) anyerror!void {
    if (phase != .update) return;

    const comp_board_piece = try engine.world.get_or_register_comp(BoardPieceComp);
    const comp_move_intent = try engine.world.get_or_register_comp(MoveIntentComp);
    const comp_player_cnt = try engine.world.get_or_register_comp(PlayerController);

    const mask = Archetype.mask_of(&.{ comp_board_piece, comp_move_intent, comp_player_cnt });
    var query: Query.QueryIterator = .init(&engine.world, mask);

    while (query.next()) |res| {
        const board_piece = res.get_const(comp_board_piece, BoardPieceComp);
        const move_intent = res.get(comp_move_intent, MoveIntentComp);
        const controller = res.get(comp_player_cnt, PlayerController);

        if (board_piece.board.is_board_completed()) return;

        try controller.control(board_piece, move_intent);
    }
}
