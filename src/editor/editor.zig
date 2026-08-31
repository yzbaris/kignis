const std = @import("std");
const rl = @import("raylib");

const kignis_engine = @import("engine");
const Engine = kignis_engine.Engine;
const Archetype = kignis_engine.Archetype;
const Query = kignis_engine.Query;
const Phase = kignis_engine.Phase;

const Gui = kignis_engine.Gui.Gui;

const Entity = kignis_engine.Entity;
const Transform = kignis_engine.Transform;
const Rectangle = kignis_engine.Rectangle;
const Vector3 = kignis_engine.Vector3;

pub fn Editor(comptime ComponentSet: type) type {
    return struct {
        allocator: std.mem.Allocator,
        views: std.ArrayList(ViewerInterface),
        entities: std.ArrayList(ComponentSet),
        selected: ?*ComponentSet,

        _setup_comp: bool,
        gui: Gui,

        const Self = @This();

        pub fn init(allocator: std.mem.Allocator) Editor(ComponentSet) {
            return .{
                .allocator = allocator,
                .views = .empty,
                .entities = .empty,
                .selected = null,
                ._setup_comp = false,
                .gui = .init(allocator),
            };
        }

        pub fn deinit(self: *Self) void {
            for (self.views.items) |view| {
                view.deinit();
            }

            self.views.deinit(self.allocator);
            self.entities.deinit(self.allocator);
        }

        pub fn editor_update_system(editor: *Editor(ComponentSet), _: *Engine) anyerror!void {
            for (editor.views.items) |view| {
                view.render_gui();
            }
        }

        pub fn editor_render_ui_system(editor: *Editor(ComponentSet), _: *Engine) anyerror!void {
            for (editor.views.items) |view| {
                view.update();
            }

            try editor.render_inspector_panel(10, 20);
        }

        pub fn create_scene_entity(self: *Self, val: ComponentSet) !void {
            try self.entities.append(self.allocator, val);

            if (self.selected == null) {
                self.selected = &self.entities.items[self.entities.items.len - 1];
            }
        }

        pub fn setup(self: *Self, engine: *Engine) !void {
            if (self._setup_comp) return;

            try engine.add_system(.update, .bind(Editor(ComponentSet), self, editor_update_system));
            try engine.add_system(.render_ui, .bind(Editor(ComponentSet), self, editor_render_ui_system));

            self._setup_comp = true;
        }

        pub fn register_view(self: *Self, view: ViewerInterface) !void {
            try self.views.append(self.allocator, view);
        }

        fn render_inspector_panel(self: *Self, x: f32, y: f32) !void {
            const width = 200;
            const height = 300;

            const text = "Inspector";

            const rect: Rectangle = .init(x, y, width, height);

            _ = self.gui.draw_groupbox(rect, text);

            if (self.selected) |selected| {
                self._draw_entity_inspector(selected, rect);
            }
        }

        fn _draw_entity_inspector(self: *Self, scene_entity: *ComponentSet, rect: Rectangle) void {
            const fields = @typeInfo(ComponentSet).@"struct".fields;

            var posx = rect.x;
            var posy = rect.y;

            inline for (fields) |field| {
                const ChildType = @typeInfo(field.type).optional.child;
                const field_ptr = &@field(scene_entity, field.name);

                if (field_ptr.* != null) {
                    const comp_ptr = &field_ptr.*.?;
                    const comp_rect = self._draw_component_inspector(ChildType, comp_ptr, posx, posy);

                    posx = comp_rect.x;
                    posy = comp_rect.y;
                }
            }
        }

        fn _draw_component_inspector(self: *Self, comptime T: type, comp: *T, start_x: f32, start_y: f32) Rectangle {
            var curr_x: f32 = start_x;
            var curr_y: f32 = start_y;
            const field_height: f32 = 15;

            curr_y += field_height / 2;

            const fields = @typeInfo(T).@"struct".fields;

            const field_title_w: f32 = 200;
            _ = self.gui.draw_label(.init(curr_x, curr_y, field_title_w, field_height), @typeName(T));
            curr_y += field_height;

            const field_label_width = field_title_w / 2;
            inline for (fields) |field| {
                const field_ptr = &@field(comp, field.name);
                if (@typeInfo(field.type) == .optional) {
                    if (field_ptr.* == null) continue;
                }

                if (field.type == Vector3) {
                    const vec: *Vector3 = @ptrCast(field_ptr);
                    _ = self.gui.draw_label(.init(curr_x, curr_y, field_label_width, field_height), field.name);
                    _ = self.gui.draw_float_box(.init(curr_x + field_label_width, curr_y, field_label_width, field_height), &vec.x);
                }

                curr_x += 0;
                curr_y += field_height;
            }

            return .init(start_x, start_y, curr_x - start_x, curr_y - start_y);
        }
    };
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
