const std = @import("std");
const rl = @import("raylib");
const kignis_engine = @import("engine");
const Engine = kignis_engine.Engine;
const Archetype = kignis_engine.Archetype;
const Query = kignis_engine.Query;
const Phase = kignis_engine.Phase;

pub const Editor = struct {
    allocator: std.mem.Allocator,
    views: std.ArrayList(ViewerInterface),

    pub fn init(allocator: std.mem.Allocator) Editor {
        return .{
            .allocator = allocator,
            .views = .empty,
        };
    }

    pub fn deinit(self: *Editor) void {
        for (self.views.items) |view| {
            view.deinit();
        }

        self.views.deinit(self.allocator);
    }

    pub fn register_view(self: *Editor, view: ViewerInterface) !void {
        try self.views.append(self.allocator, view);
    }
};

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

pub fn init_editor(allocator: std.mem.Allocator, engine: *Engine) !Editor {
    try engine.add_system(editor_system);

    return .init(allocator);
}

pub fn editor_system(engine: *Engine, _: Phase) anyerror!void {
    const comp_editor = try engine.world.get_or_register_comp(Editor);
    const mask = Archetype.mask_of(&.{comp_editor});
    var query: Query.QueryIterator = .init(&engine.world, mask);

    engine.camera.begin_capture();
    defer engine.camera.end_capture();

    while (query.next()) |res| {
        const editor = res.get_const(comp_editor, Editor);

        for (editor.views.items) |view| {
            view.render_gui();
        }
    }
}
