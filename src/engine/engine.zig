const std = @import("std");
const rl = @import("raylib");
const platform = @import("platform.zig");
const renderer = @import("renderer.zig");

const App = @import("app.zig").App;

const AssetManager = @import("asset_manager.zig").AssetManager;
const World = @import("ecs/world.zig").World;
const Camera = @import("camera.zig").Camera;

const Allocator: type = std.mem.Allocator;

pub const System = struct {
    ctx: *anyopaque,
    func: *const fn (*anyopaque, *Engine) anyerror!void,

    pub fn bind(comptime T: type, ctx: *T, comptime method: *const fn (*T, *Engine) anyerror!void) System {
        const wrapper = struct {
            fn call(ptr: *anyopaque, engine: *Engine) anyerror!void {
                return method(@ptrCast(@alignCast(ptr)), engine);
            }
        };
        return .{ .ctx = ctx, .func = wrapper.call };
    }

    pub fn stateless(comptime method: *const fn (ctx: *anyopaque, *Engine) anyerror!void) System {
        const wrapper = struct {
            fn call(ptr: *anyopaque, engine: *Engine) anyerror!void {
                return method(@ptrCast(@alignCast(ptr)), engine);
            }
        };
        return .{ .ctx = undefined, .func = wrapper.call };
    }
};

pub const Phase = enum { update, render_3d, render_ui };

const Resource = struct {
    ptr: *anyopaque,
    destroy: *const fn (Allocator, *anyopaque) void,
};

pub const Engine = struct {
    io: std.Io,
    allocator: Allocator,
    asset_manager: AssetManager,
    world: World,
    systems: std.AutoHashMap(Phase, std.ArrayList(System)),
    resources: std.ArrayList(Resource),
    camera: Camera,
    assets_root: []const u8,

    pub fn create(options: EngineOptions) !*Engine {
        const asset_root = platform.default_assets_root;

        const self = try options.allocator.create(Engine);
        self.* = .{
            .allocator = options.allocator,
            .io = options.io,
            .assets_root = asset_root,
            .asset_manager = .init(.{
                .allocator = options.allocator,
                .assets_root = asset_root,
            }),
            .world = .init(options.allocator),
            .systems = .init(options.allocator),
            .resources = .empty,
            .camera = .init(.{ .pos = .init(10, 10, 10) }),
        };

        renderer.setup(&self.asset_manager);
        return self;
    }

    pub fn add_resource(self: *Engine, comptime T: type, value: T) !*T {
        const ptr = try self.allocator.create(T);
        errdefer self.allocator.destroy(ptr);

        ptr.* = value;
        errdefer if (has_deinit(T)) ptr.deinit();

        const wrapper = struct {
            fn destroy(allocator: Allocator, erased: *anyopaque) void {
                const typed: *T = @ptrCast(@alignCast(erased));
                if (has_deinit(T)) typed.deinit();
                allocator.destroy(typed);
            }
        };

        try self.resources.append(self.allocator, .{
            .ptr = ptr,
            .destroy = wrapper.destroy,
        });

        return ptr;
    }

    pub fn deinit(self: *Engine) void {
        for (self.resources.items) |resource| {
            resource.destroy(self.allocator, resource.ptr);
        }

        self.resources.deinit(self.allocator);

        self.asset_manager.deinit();
        renderer.deinit();
        self.world.deinit();

        var it = self.systems.valueIterator();

        while (it.next()) |system_list| {
            system_list.deinit(self.allocator);
        }

        self.systems.deinit();
    }

    pub fn destroy(self: *Engine) void {
        self.deinit();
        self.allocator.destroy(self);
    }

    pub fn run(self: *Engine) !void {
        try App.run(self, struct {
            fn frame(ctx: *anyopaque) anyerror!void {
                try _run_systems(@ptrCast(@alignCast(ctx)));
            }
        }.frame);
    }

    pub fn add_system(self: *Engine, phase: Phase, system: System) !void {
        var entry = try self.systems.getOrPut(phase);

        if (!entry.found_existing) {
            entry.value_ptr.* = .empty;
        }

        try entry.value_ptr.append(self.allocator, system);
    }

    pub fn _run_systems(self: *Engine) !void {
        self.camera.update();
        try self.run_phase(.update);

        rl.clearBackground(.white);
        rl.beginDrawing();
        defer rl.endDrawing();

        self.camera.begin_capture();
        try self.run_phase(.render_3d);
        self.camera.end_capture();

        try self.run_phase(.render_ui);
    }

    pub fn run_phase(self: *Engine, phase: Phase) !void {
        if (self.systems.get(phase)) |system_arr| {
            for (system_arr.items) |system| {
                try system.func(system.ctx, self);
            }
        }
    }

    pub fn get_frame_time(_: *Engine) f32 {
        return rl.getFrameTime();
    }
};

fn has_deinit(comptime T: type) bool {
    if (!@hasDecl(T, "deinit"))
        return false;

    return @TypeOf(T.deinit) == fn (*T) void;
}

const EngineOptions = struct {
    allocator: Allocator = platform.default_allocator,
    io: std.Io,
};
