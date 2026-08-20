const std = @import("std");
const rl = @import("raylib");
const AssetManager = @import("asset_manager.zig").AssetManager;
const World = @import("ecs/world.zig").World;
const Camera = @import("camera.zig").Camera;

const Allocator: type = std.mem.Allocator;

pub const System = *const fn (*Engine, Phase) anyerror!void;

pub const Phase = enum { update, render_3d, render_ui };

pub const Engine = struct {
    allocator: Allocator,
    asset_manager: AssetManager,
    world: World,
    systems: std.ArrayList(System),
    camera: Camera,

    pub fn init(allocator: Allocator) Engine {
        return .{
            .allocator = allocator,
            .asset_manager = .init(.{
                .allocator = allocator,
            }),
            .world = .init(allocator),
            .systems = .empty,
            .camera = .init(.{ .pos = .init(10, 10, 10) }),
        };
    }

    pub fn deinit(self: *Engine) void {
        self.asset_manager.deinit();
        self.world.deinit();
    }

    pub fn add_system(self: *Engine, system: System) !void {
        try self.systems.append(self.allocator, system);
    }

    pub fn run_systems(self: *Engine) !void {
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
        for (self.systems.items) |system| {
            try system(self, phase);
        }
    }

    pub fn get_frame_time(_: *Engine) f32 {
        return rl.getFrameTime();
    }
};
