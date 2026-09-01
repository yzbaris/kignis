const std = @import("std");
const rg = @import("raygui");
const rl = @import("raylib");
const kignis_engine = @import("engine");
const Input = kignis_engine.Input;

const document = @import("document.zig");
const inspector_mod = @import("inspector.zig");
const view = @import("view.zig");

const Allocator = std.mem.Allocator;
const Engine = kignis_engine.Engine;
const Entity = kignis_engine.Entity;
const Transform = kignis_engine.Transform;
const SceneStaticRenderable = kignis_engine.SceneStaticRenderable;
const Vector3 = kignis_engine.Vector3;

const Inspector = inspector_mod.Inspector;
const Layout = inspector_mod.Layout;
const NameBuffer = document.NameBuffer;

pub const Mode = enum { edit, play };

pub const PlayState = struct {
    running: bool = false,
};

const Dialog = enum { none, open, save_as, pick_asset, info };

const scenes_dir = "scenes";
const status_capacity = 127;
const asset_extensions = [_][]const u8{ ".glb", ".gltf", ".obj", ".iqm", ".m3d", ".vox" };

const Shortcut = struct { keys: [:0]const u8, action: [:0]const u8 };

const keyboard_shortcuts = [_]Shortcut{
    .{ .keys = "Ctrl + N", .action = "New scene" },
    .{ .keys = "Ctrl + O", .action = "Open scene" },
    .{ .keys = "Ctrl + S", .action = "Save scene" },
    .{ .keys = "F5", .action = "Play / stop the scene" },
    .{ .keys = "Delete", .action = "Delete selected object" },
    .{ .keys = "F", .action = "Frame selected object" },
    .{ .keys = "F1", .action = "Show this screen" },
    .{ .keys = "Esc", .action = "Close dialog, or stop playing" },
};

const mouse_shortcuts = [_]Shortcut{
    .{ .keys = "Right drag", .action = "Orbit the camera" },
    .{ .keys = "Middle drag", .action = "Pan the camera" },
    .{ .keys = "Wheel", .action = "Zoom in and out" },
};

const panel_x: f32 = 8;
const panel_width: f32 = 236;
const toolbar_height: f32 = 34;
const hierarchy_height: f32 = 260;
const status_height: f32 = 24;

pub fn Editor(comptime ComponentSet: type) type {
    return struct {
        const Self = @This();

        pub const Document = document.SceneDocument(ComponentSet);
        pub const Entry = Document.Entry;

        allocator: Allocator,
        frame_arena: std.heap.ArenaAllocator,
        doc: Document,
        inspector: Inspector,
        cam: view.OrbitCamera,
        selected: ?usize,
        mode: Mode,
        play_state: PlayState,
        status: [status_capacity:0]u8,

        list_scroll: i32,
        list_active: i32,
        entity_name_edit: bool,
        inspector_scroll: f32,
        add_comp_open: bool,
        add_comp_active: i32,

        dialog: Dialog,
        file_entries: std.ArrayList(NameBuffer),
        file_scroll: i32,
        file_active: i32,
        file_name: NameBuffer,

        asset_arena: std.heap.ArenaAllocator,
        asset_paths: std.ArrayList([]const u8),
        asset_scroll: i32,
        asset_active: i32,
        pick_slot: usize,

        _setup_done: bool,

        pub fn init(allocator: Allocator) Self {
            return .{
                .allocator = allocator,
                .frame_arena = .init(allocator),
                .doc = .init(allocator),
                .inspector = .init(allocator),
                .cam = .{},
                .selected = null,
                .mode = .edit,
                .play_state = .{},
                .status = @splat(0),
                .list_scroll = 0,
                .list_active = -1,
                .entity_name_edit = false,
                .inspector_scroll = 0,
                .add_comp_open = false,
                .add_comp_active = 0,
                .dialog = .none,
                .file_entries = .empty,
                .file_scroll = 0,
                .file_active = -1,
                .file_name = document.make_name("scenes/untitled.json"),
                .asset_arena = .init(allocator),
                .asset_paths = .empty,
                .asset_scroll = 0,
                .asset_active = -1,
                .pick_slot = 0,
                ._setup_done = false,
            };
        }

        pub fn deinit(self: *Self) void {
            self.asset_paths.deinit(self.allocator);
            self.asset_arena.deinit();
            self.file_entries.deinit(self.allocator);
            self.doc.deinit();
            self.frame_arena.deinit();
        }

        pub fn setup(self: *Self, engine: *Engine) !void {
            if (self._setup_done) return;

            try engine.add_system(.update, .bind(Self, self, update_system));
            try engine.add_system(.render_3d, .bind(Self, self, render_3d_system));
            try engine.add_system(.render_ui, .bind(Self, self, render_ui_system));

            self._setup_done = true;
        }

        pub fn new_scene(self: *Self, engine: *Engine) !void {
            self.doc.reset("untitled");

            var ground: ComponentSet = .{};
            set_component(&ground, Transform, .{});
            set_component(&ground, SceneStaticRenderable, .{
                .source = .{ .mesh = .{
                    .shape = .{ .plane = .{ .width = 20, .length = 20, .res_x = 1, .res_z = 1 } },
                    .texture = .{ .checked = .{
                        .width = 256,
                        .height = 256,
                        .check_x = 32,
                        .check_y = 32,
                        .a = .light_gray,
                        .b = .ray_white,
                    } },
                } },
            });

            var cube: ComponentSet = .{};
            set_component(&cube, Transform, .{ .position = .init(0, 0.5, 0) });
            set_component(&cube, SceneStaticRenderable, .{
                .source = .{ .mesh = .{ .shape = .{ .cube = .{ .width = 1, .height = 1, .length = 1 } } } },
            });

            _ = try self.doc.add("ground", ground);
            _ = try self.doc.add("cube", cube);

            self.rebuild_world(engine);

            self.select(1);
            self.cam.focus(.zero(), 10);
            self.set_status("new scene", .{});
        }

        pub fn open_scene(self: *Self, engine: *Engine, asset_path: []const u8) !void {
            self.doc.load(engine, asset_path) catch |err| {
                self.set_status("load failed: {t}", .{err});
                return;
            };

            self.rebuild_world(engine);

            self.select(if (self.doc.entities.items.len > 0) 0 else null);
            self.file_name = document.make_name(asset_path);
            self.set_status("loaded {s}", .{asset_path});
        }

        pub fn save_scene(self: *Self, engine: *Engine, asset_path: []const u8) void {
            self.doc.save(engine, asset_path) catch |err| {
                self.set_status("save failed: {t}", .{err});
                return;
            };

            self.file_name = document.make_name(asset_path);
            self.set_status("saved {s}", .{asset_path});
        }

        pub fn toggle_play(self: *Self, engine: *Engine) !void {
            switch (self.mode) {
                .edit => {
                    self.mode = .play;
                    self.play_state.running = true;
                    self.set_status("playing", .{});
                },
                .play => {
                    self.mode = .edit;
                    self.play_state.running = false;
                    self.rebuild_world(engine);
                    self.set_status("stopped", .{});
                },
            }
        }

        pub fn selected_entity(self: *const Self) ?Entity {
            const idx = self.selected orelse return null;
            if (idx >= self.doc.entities.items.len) return null;

            return self.doc.entities.items[idx].entity;
        }

        fn rebuild_world(self: *Self, engine: *Engine) void {
            self.doc.rebuild_world(engine) catch |err| {
                self.set_status("rebuild failed: {t}", .{err});
            };
        }

        fn respawn(self: *Self, engine: *Engine, idx: usize) void {
            self.doc.respawn_entry(engine, idx) catch |err| {
                self.set_status("spawn failed: {t}", .{err});
            };
        }

        fn select(self: *Self, idx: ?usize) void {
            self.selected = idx;
            self.list_active = if (idx) |value| @intCast(value) else -1;
            self.entity_name_edit = false;
            self.add_comp_open = false;
            self.inspector_scroll = 0;
        }

        fn set_status(self: *Self, comptime fmt: []const u8, args: anytype) void {
            self.status = @splat(0);
            _ = std.fmt.bufPrint(&self.status, fmt, args) catch {};
        }

        fn update_system(self: *Self, engine: *Engine) anyerror!void {
            _ = self.frame_arena.reset(.retain_capacity);
            self.inspector.begin(self.frame_arena.allocator());

            if (self.mode == .play) {
                if (Input.is_key_pressed(.escape)) try self.toggle_play(engine);
                return;
            }

            self.cam.handle_input(self.dialog == .none and !self.pointer_over_ui());
            self.cam.apply(&engine.camera);

            try self.handle_hotkeys(engine);
            self.sync_transforms(engine);
        }

        fn render_3d_system(self: *Self, engine: *Engine) anyerror!void {
            if (self.mode == .edit) rl.drawGrid(40, 1);

            try view.render_scene(engine, if (self.mode == .edit) self.selected_entity() else null);
        }

        fn render_ui_system(self: *Self, engine: *Engine) anyerror!void {
            if (self.mode == .play) {
                if (rg.button(.{ .x = panel_x, .y = 8, .width = 70, .height = 24 }, "Stop")) {
                    try self.toggle_play(engine);
                }
                return;
            }

            const modal = self.dialog != .none;
            if (modal) rg.lock();

            try self.draw_toolbar(engine);
            try self.draw_hierarchy(engine);
            try self.draw_inspector(engine);
            self.draw_status();

            if (modal) rg.unlock();

            try self.draw_dialog(engine);
        }

        fn pointer_over_ui(self: *const Self) bool {
            const screen_height: f32 = @floatFromInt(rl.getScreenHeight());
            const mouse = rl.getMousePosition();

            if (self.mode == .play) return false;

            const panels = [_]rl.Rectangle{
                .{ .x = 0, .y = 0, .width = @floatFromInt(rl.getScreenWidth()), .height = toolbar_height },
                .{ .x = 0, .y = 0, .width = panel_x + panel_width + panel_x, .height = screen_height },
                .{ .x = 0, .y = screen_height - status_height, .width = @floatFromInt(rl.getScreenWidth()), .height = status_height },
            };

            for (panels) |rect| {
                if (rl.checkCollisionPointRec(mouse, rect)) return true;
            }

            return false;
        }

        fn handle_hotkeys(self: *Self, engine: *Engine) !void {
            if (self.entity_name_edit) return;

            if (Input.is_key_pressed(.f1)) {
                self.dialog = if (self.dialog == .info) .none else .info;
                return;
            }

            if (self.dialog != .none) {
                if (Input.is_key_pressed(.escape)) self.close_dialog();
                return;
            }

            if (Input.is_key_pressed(.f5)) {
                try self.toggle_play(engine);
                return;
            }

            const ctrl = Input.is_key_down(.left_control) or Input.is_key_down(.right_control);

            if (ctrl and Input.is_key_pressed(.n)) {
                try self.new_scene(engine);
                return;
            }

            if (ctrl and Input.is_key_pressed(.o)) {
                try self.refresh_files(engine);
                self.dialog = .open;
                return;
            }

            if (ctrl and Input.is_key_pressed(.s)) {
                if (self.doc.path) |path| {
                    const owned = try self.frame_arena.allocator().dupe(u8, path);
                    self.save_scene(engine, owned);
                } else {
                    self.dialog = .save_as;
                }
                return;
            }

            if (Input.is_key_pressed(.delete)) try self.delete_selected(engine);

            if (Input.is_key_pressed(.f)) {
                if (self.selected) |idx| {
                    if (get_component_ptr(&self.doc.entities.items[idx].components, Transform)) |transform| {
                        self.cam.focus(transform.position, 5);
                    }
                }
            }
        }

        pub fn sync_transforms(self: *Self, engine: *Engine) void {
            const field_name = comptime component_field_name(Transform) orelse return;

            const comp_id = engine.world.get_or_register_comp(Transform) catch return;

            for (self.doc.entities.items) |*entry| {
                const entity = entry.entity orelse continue;
                const source = @field(entry.components, field_name) orelse continue;
                const target = view.component_of(&engine.world, entity, comp_id, Transform) orelse continue;

                target.* = source;
            }
        }

        pub fn add_entity(self: *Self, engine: *Engine) !void {
            var components: ComponentSet = .{};
            set_component(&components, Transform, .{});
            set_component(&components, SceneStaticRenderable, .{});

            const name = self.doc.unique_name("entity");
            const idx = try self.doc.add(document.name_of(&name), components);

            self.respawn(engine, idx);
            self.select(idx);
            self.set_status("added {s}", .{document.name_of(&name)});
        }

        pub fn delete_selected(self: *Self, engine: *Engine) !void {
            const idx = self.selected orelse return;
            if (idx >= self.doc.entities.items.len) return;

            self.doc.remove(&engine.world, idx);

            if (self.doc.entities.items.len == 0) {
                self.select(null);
            } else {
                self.select(@min(idx, self.doc.entities.items.len - 1));
            }
        }

        fn draw_toolbar(self: *Self, engine: *Engine) !void {
            const width: f32 = 62;
            const height: f32 = 24;
            var x: f32 = panel_x;

            if (rg.button(.{ .x = x, .y = 6, .width = width, .height = height }, "New")) {
                try self.new_scene(engine);
            }
            x += width + 4;

            if (rg.button(.{ .x = x, .y = 6, .width = width, .height = height }, "Open")) {
                try self.refresh_files(engine);
                self.dialog = .open;
            }
            x += width + 4;

            if (rg.button(.{ .x = x, .y = 6, .width = width, .height = height }, "Save")) {
                if (self.doc.path) |path| {
                    const owned = self.frame_arena.allocator().dupe(u8, path) catch return;
                    self.save_scene(engine, owned);
                } else {
                    self.dialog = .save_as;
                }
            }
            x += width + 4;

            if (rg.button(.{ .x = x, .y = 6, .width = width + 12, .height = height }, "Save As")) {
                self.dialog = .save_as;
            }
            x += width + 16;

            if (rg.button(.{ .x = x, .y = 6, .width = width, .height = height }, "Play")) {
                try self.toggle_play(engine);
            }

            const screen_width: f32 = @floatFromInt(rl.getScreenWidth());
            if (rg.button(.{ .x = screen_width - 38, .y = 6, .width = 30, .height = height }, "?")) {
                self.dialog = .info;
            }
        }

        fn draw_hierarchy(self: *Self, engine: *Engine) !void {
            const rect: rl.Rectangle = .{
                .x = panel_x,
                .y = toolbar_height,
                .width = panel_width,
                .height = hierarchy_height,
            };

            _ = rg.panel(rect, "Scene");

            const allocator = self.frame_arena.allocator();
            const names = allocator.alloc([]const u8, self.doc.entities.items.len) catch return;

            for (self.doc.entities.items, names) |*entry, *slot| {
                slot.* = document.name_of(&entry.name);
            }

            const list = std.mem.joinZ(allocator, ";", names) catch return;

            const list_rect: rl.Rectangle = .{
                .x = rect.x + 4,
                .y = rect.y + 26,
                .width = rect.width - 8,
                .height = rect.height - 62,
            };

            _ = rg.listView(list_rect, list, &self.list_scroll, &self.list_active);

            if (self.list_active >= 0 and self.list_active < self.doc.entities.items.len) {
                const idx: usize = @intCast(self.list_active);
                if (self.selected != idx) self.select(idx);
            }

            const button_y = rect.y + rect.height - 30;
            const button_width = (rect.width - 12) / 2;

            if (rg.button(.{ .x = rect.x + 4, .y = button_y, .width = button_width, .height = 24 }, "Add")) {
                try self.add_entity(engine);
            }

            if (rg.button(.{ .x = rect.x + 8 + button_width, .y = button_y, .width = button_width, .height = 24 }, "Delete")) {
                try self.delete_selected(engine);
            }
        }

        fn draw_inspector(self: *Self, engine: *Engine) !void {
            const screen_height: f32 = @floatFromInt(rl.getScreenHeight());

            const rect: rl.Rectangle = .{
                .x = panel_x,
                .y = toolbar_height + hierarchy_height + 8,
                .width = panel_width,
                .height = screen_height - (toolbar_height + hierarchy_height + 8) - status_height - 8,
            };

            _ = rg.panel(rect, "Inspector");

            const idx = self.selected orelse return;
            if (idx >= self.doc.entities.items.len) return;

            const content: rl.Rectangle = .{
                .x = rect.x + 4,
                .y = rect.y + 26,
                .width = rect.width - 8,
                .height = rect.height - 30,
            };

            if (rl.checkCollisionPointRec(rl.getMousePosition(), content)) {
                self.inspector_scroll += rl.getMouseWheelMove() * 20;
                if (self.inspector_scroll > 0) self.inspector_scroll = 0;
            }

            rl.beginScissorMode(
                @intFromFloat(content.x),
                @intFromFloat(content.y),
                @intFromFloat(content.width),
                @intFromFloat(content.height),
            );
            defer rl.endScissorMode();

            var layout: Layout = .{
                .x = content.x,
                .y = content.y + self.inspector_scroll,
                .width = content.width,
            };

            const entry = &self.doc.entities.items[idx];

            if (rg.textBox(layout.row(), &entry.name, self.entity_name_edit)) {
                self.entity_name_edit = !self.entity_name_edit;
                self.doc.dirty = true;
            }

            var needs_respawn = false;

            inline for (@typeInfo(ComponentSet).@"struct".fields) |field| {
                const Child = @typeInfo(field.type).optional.child;
                const slot = &@field(entry.components, field.name);

                if (slot.* != null) {
                    const header = layout.row();
                    _ = rg.label(header, field.name);

                    const remove_rect: rl.Rectangle = .{
                        .x = header.x + header.width - 20,
                        .y = header.y,
                        .width = 20,
                        .height = header.height,
                    };

                    if (rg.button(remove_rect, "x")) {
                        slot.* = null;
                        needs_respawn = true;
                        self.doc.dirty = true;
                    } else if (self.inspector.draw_component(Child, &slot.*.?, &layout)) {
                        self.doc.dirty = true;
                        if (Child != Transform) needs_respawn = true;
                    }
                }
            }

            if (try self.draw_add_component(entry, &layout)) needs_respawn = true;

            if (needs_respawn) self.respawn(engine, idx);

            if (self.inspector.pick_request) |slot| {
                self.inspector.pick_request = null;
                self.pick_slot = slot;

                try self.refresh_assets(engine);
                self.dialog = .pick_asset;
            }
        }

        fn draw_add_component(self: *Self, entry: *Entry, layout: *Layout) !bool {
            const fields = @typeInfo(ComponentSet).@"struct".fields;

            const allocator = self.frame_arena.allocator();
            var names: std.ArrayList([]const u8) = .empty;
            var indices: std.ArrayList(usize) = .empty;

            inline for (fields, 0..) |field, i| {
                const Child = @typeInfo(field.type).optional.child;

                if (@field(entry.components, field.name) == null and comptime inspector_mod.can_default_construct(Child)) {
                    try names.append(allocator, field.name);
                    try indices.append(allocator, i);
                }
            }

            layout.y += 6;

            if (names.items.len == 0) {
                _ = rg.label(layout.row(), "all components added");
                return false;
            }

            const rect = layout.row();
            const list = std.mem.joinZ(allocator, ";", names.items) catch return false;

            if (self.add_comp_active >= names.items.len) self.add_comp_active = 0;

            if (rg.dropdownBox(rect, list, &self.add_comp_active, self.add_comp_open) != 0) {
                self.add_comp_open = !self.add_comp_open;

                if (!self.add_comp_open) {
                    const chosen = indices.items[@intCast(self.add_comp_active)];

                    inline for (fields, 0..) |field, i| {
                        if (i == chosen) {
                            const Child = @typeInfo(field.type).optional.child;
                            if (comptime inspector_mod.can_default_construct(Child)) {
                                @field(entry.components, field.name) = Child{};
                            }
                        }
                    }

                    self.add_comp_active = 0;
                    self.doc.dirty = true;

                    return true;
                }
            }

            return false;
        }

        fn draw_status(self: *Self) void {
            const screen_width: f32 = @floatFromInt(rl.getScreenWidth());
            const screen_height: f32 = @floatFromInt(rl.getScreenHeight());

            const allocator = self.frame_arena.allocator();
            const scene_name = document.name_of(&self.doc.name);
            const dirty_mark: []const u8 = if (self.doc.dirty) "*" else "";

            const text = std.fmt.allocPrintSentinel(
                allocator,
                "{s}{s}  |  {d} objects  |  {s}",
                .{ scene_name, dirty_mark, self.doc.entities.items.len, std.mem.sliceTo(&self.status, 0) },
                0,
            ) catch return;

            _ = rg.statusBar(.{
                .x = 0,
                .y = screen_height - status_height,
                .width = screen_width,
                .height = status_height,
            }, text);
        }

        fn draw_dialog(self: *Self, engine: *Engine) !void {
            if (self.dialog == .none) return;

            const screen_width: f32 = @floatFromInt(rl.getScreenWidth());
            const screen_height: f32 = @floatFromInt(rl.getScreenHeight());

            const rect: rl.Rectangle = .{
                .x = (screen_width - 320) / 2,
                .y = (screen_height - 260) / 2,
                .width = 320,
                .height = 260,
            };

            switch (self.dialog) {
                .none => {},
                .save_as => {
                    const result = rg.textInputBox(
                        .{ .x = rect.x, .y = rect.y, .width = rect.width, .height = 140 },
                        "Save Scene",
                        "path under assets/",
                        "Cancel;Save",
                        &self.file_name,
                        document.name_capacity,
                        null,
                    );

                    if (result == 2) {
                        const path = self.frame_arena.allocator().dupe(u8, document.name_of(&self.file_name)) catch return;
                        self.save_scene(engine, path);
                        self.dialog = .none;
                    } else if (result == 0 or result == 1) {
                        self.dialog = .none;
                    }
                },
                .info => {
                    const info_width: f32 = 380;
                    const info_height: f32 = 372;
                    const info_rect: rl.Rectangle = .{
                        .x = (screen_width - info_width) / 2,
                        .y = (screen_height - info_height) / 2,
                        .width = info_width,
                        .height = info_height,
                    };

                    if (rg.windowBox(info_rect, "Controls") != 0) self.close_dialog();

                    var layout: Layout = .{
                        .x = info_rect.x + 12,
                        .y = info_rect.y + 34,
                        .width = info_rect.width - 24,
                    };

                    draw_shortcut_section("Keyboard", &keyboard_shortcuts, &layout);
                    layout.y += 8;
                    draw_shortcut_section("Mouse", &mouse_shortcuts, &layout);

                    if (rg.button(.{
                        .x = info_rect.x + info_rect.width - 88,
                        .y = info_rect.y + info_rect.height - 34,
                        .width = 76,
                        .height = 26,
                    }, "Close")) {
                        self.close_dialog();
                    }
                },
                .pick_asset => {
                    if (rg.windowBox(rect, "Select Model") != 0) self.close_dialog();

                    const allocator = self.frame_arena.allocator();
                    const list = std.mem.joinZ(allocator, ";", self.asset_paths.items) catch return;

                    _ = rg.listView(.{
                        .x = rect.x + 8,
                        .y = rect.y + 32,
                        .width = rect.width - 16,
                        .height = rect.height - 76,
                    }, list, &self.asset_scroll, &self.asset_active);

                    const button_y = rect.y + rect.height - 36;
                    const button_width = (rect.width - 24) / 2;

                    if (rg.button(.{ .x = rect.x + 8, .y = button_y, .width = button_width, .height = 26 }, "Cancel")) {
                        self.close_dialog();
                    }

                    if (rg.button(.{ .x = rect.x + 16 + button_width, .y = button_y, .width = button_width, .height = 26 }, "Select")) {
                        if (self.asset_active >= 0 and self.asset_active < self.asset_paths.items.len) {
                            const chosen = self.asset_paths.items[@intCast(self.asset_active)];
                            const owned = try self.doc.arena.allocator().dupe(u8, chosen);

                            self.inspector.pick_apply = .{ .slot = self.pick_slot, .value = owned };
                            self.doc.dirty = true;
                            self.set_status("model {s}", .{inspector_mod.tail_of(owned, 40)});
                        }

                        self.close_dialog();
                    }
                },
                .open => {
                    if (rg.windowBox(rect, "Open Scene") != 0) self.dialog = .none;

                    const allocator = self.frame_arena.allocator();
                    const names = allocator.alloc([]const u8, self.file_entries.items.len) catch return;

                    for (self.file_entries.items, names) |*name, *slot| {
                        slot.* = document.name_of(name);
                    }

                    const list = std.mem.joinZ(allocator, ";", names) catch return;

                    _ = rg.listView(.{
                        .x = rect.x + 8,
                        .y = rect.y + 32,
                        .width = rect.width - 16,
                        .height = rect.height - 76,
                    }, list, &self.file_scroll, &self.file_active);

                    const button_y = rect.y + rect.height - 36;
                    const button_width = (rect.width - 24) / 2;

                    if (rg.button(.{ .x = rect.x + 8, .y = button_y, .width = button_width, .height = 26 }, "Cancel")) {
                        self.dialog = .none;
                    }

                    if (rg.button(.{ .x = rect.x + 16 + button_width, .y = button_y, .width = button_width, .height = 26 }, "Open")) {
                        if (self.file_active >= 0 and self.file_active < self.file_entries.items.len) {
                            const name = &self.file_entries.items[@intCast(self.file_active)];
                            const path = std.fs.path.join(
                                allocator,
                                &.{ scenes_dir, document.name_of(name) },
                            ) catch return;

                            try self.open_scene(engine, path);
                        }

                        self.dialog = .none;
                    }
                },
            }
        }

        fn close_dialog(self: *Self) void {
            self.dialog = .none;
            self.asset_active = -1;
        }

        pub fn refresh_assets(self: *Self, engine: *Engine) !void {
            _ = self.asset_arena.reset(.retain_capacity);
            self.asset_paths.clearRetainingCapacity();
            self.asset_active = -1;
            self.asset_scroll = 0;

            const arena = self.asset_arena.allocator();

            var dir = std.Io.Dir.cwd().openDir(engine.io, engine.assets_root, .{ .iterate = true }) catch {
                self.set_status("no {s} directory", .{engine.assets_root});
                return;
            };
            defer dir.close(engine.io);

            var walker = try dir.walk(self.allocator);
            defer walker.deinit();

            while (try walker.next(engine.io)) |entry| {
                if (entry.kind != .file) continue;
                if (!is_asset_file(entry.basename)) continue;

                try self.asset_paths.append(self.allocator, try arena.dupe(u8, entry.path));
            }

            std.mem.sort([]const u8, self.asset_paths.items, {}, path_less_than);

            if (self.asset_paths.items.len == 0) {
                self.set_status("no model files under {s}", .{engine.assets_root});
            }
        }

        fn refresh_files(self: *Self, engine: *Engine) !void {
            self.file_entries.clearRetainingCapacity();
            self.file_active = -1;
            self.file_scroll = 0;

            const dir_path = try std.Io.Dir.path.join(self.allocator, &.{ engine.assets_root, scenes_dir });
            defer self.allocator.free(dir_path);

            var dir = std.Io.Dir.cwd().openDir(engine.io, dir_path, .{ .iterate = true }) catch {
                self.set_status("no {s} directory", .{dir_path});
                return;
            };
            defer dir.close(engine.io);

            var it = dir.iterate();
            while (try it.next(engine.io)) |entry| {
                if (entry.kind != .file) continue;
                if (!std.mem.endsWith(u8, entry.name, ".json")) continue;

                try self.file_entries.append(self.allocator, document.make_name(entry.name));
            }
        }

        fn component_field_name(comptime T: type) ?[]const u8 {
            inline for (@typeInfo(ComponentSet).@"struct".fields) |field| {
                if (@typeInfo(field.type).optional.child == T) return field.name;
            }

            return null;
        }

        fn set_component(components: *ComponentSet, comptime T: type, value: T) void {
            const field_name = comptime component_field_name(T) orelse return;

            @field(components, field_name) = value;
        }

        fn get_component_ptr(components: *ComponentSet, comptime T: type) ?*T {
            const field_name = comptime component_field_name(T) orelse return null;

            if (@field(components, field_name) == null) return null;

            return &@field(components, field_name).?;
        }
    };
}

fn draw_shortcut_section(title: [:0]const u8, shortcuts: []const Shortcut, layout: *Layout) void {
    _ = rg.line(layout.row(), title);

    for (shortcuts) |shortcut| {
        const keys_rect, const action_rect = Layout.split(layout.row(), 0.35);

        _ = rg.label(keys_rect, shortcut.keys);
        _ = rg.label(action_rect, shortcut.action);
    }
}

fn is_asset_file(name: []const u8) bool {
    for (asset_extensions) |extension| {
        if (std.ascii.endsWithIgnoreCase(name, extension)) return true;
    }

    return false;
}

fn path_less_than(_: void, a: []const u8, b: []const u8) bool {
    return std.mem.lessThan(u8, a, b);
}

pub const ViewerInterface = struct {
    ptr: *anyopaque,

    update_fn: *const fn (ptr: *anyopaque) void,
    render_fn: *const fn (ptr: *anyopaque) void,
    render_gui_fn: *const fn (ptr: *anyopaque) void,
    deinit_fn: *const fn (ptr: *anyopaque) void,

    pub fn update(self: ViewerInterface) void {
        self.update_fn(self.ptr);
    }
    pub fn render(self: ViewerInterface) void {
        self.render_fn(self.ptr);
    }
    pub fn render_gui(self: ViewerInterface) void {
        self.render_gui_fn(self.ptr);
    }
    pub fn deinit(self: ViewerInterface) void {
        self.deinit_fn(self.ptr);
    }
};
