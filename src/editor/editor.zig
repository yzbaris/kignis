const std = @import("std");
const rl = @import("raylib");

pub const Editor = struct {
    allocator: std.mem.Allocator,
    views: std.ArrayList(ViewerInterface),
    camera: rl.Camera3D,
    background_color: rl.Color,

    pub fn init(allocator: std.mem.Allocator) Editor {
        return .{
            .allocator = allocator,
            .views = .empty,
            .background_color = .gray,
            .camera = .{
                .position = .{ .x = 4, .y = 3, .z = 4 },
                .target = .{ .x = 0, .y = 1, .z = 0 },
                .up = .{ .x = 0, .y = 1, .z = 0 },
                .fovy = 45,
                .projection = .perspective,
            },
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

    pub fn run(self: *Editor) void {
        rl.updateCamera(&self.camera, .orbital);

        for (self.views.items) |view| {
            view.update();
        }

        rl.beginDrawing();
        defer rl.endDrawing();

        rl.clearBackground(self.background_color);

        rl.beginMode3D(self.camera);
        for (self.views.items) |view| {
            view.render();
        }
        rl.endMode3D();

        for (self.views.items) |view| {
            view.render_gui();
        }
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
