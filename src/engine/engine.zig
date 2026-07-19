const std = @import("std");
const AssetManager = @import("assets/asset_manager.zig").AssetManager;
const World = @import("ecs/world.zig").World;

const Allocator: type = std.mem.Allocator;

pub const Engine = struct {
    asset_manager: AssetManager,
    world: World,
    pub fn init(allocator: Allocator) Engine {
        return .{
            .asset_manager = .init(.{
                .allocator = allocator,
            }),
            .world = .init(allocator),
        };
    }

    pub fn deinit(self: *Engine) void {
        self.asset_manager.deinit();
        self.world.deinit();
    }
};
