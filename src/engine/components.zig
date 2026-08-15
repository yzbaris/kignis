const std = @import("std");
const rl = @import("raylib");
const handles = @import("handles.zig");

const AssetManager = @import("asset_manager.zig").AssetManager;
const ComponentId = @import("ecs/component.zig").ComponentId;
const Vector3 = @import("common.zig").Vector3;

pub const Transform = struct {
    position: Vector3 = .zero(),
    rotation: Vector3 = .zero(),
    scale: Vector3 = .init(1.0, 1.0, 1.0),
};

pub const StaticRenderable = struct {
    model: handles.ModelHandle,
    tint: rl.Color = .white,
};

pub const SceneStaticRenderable = struct {
    model_path: []const u8,

    pub fn resolve_asset(self: SceneStaticRenderable, asset_manager: *AssetManager) !StaticRenderable {
        return .{
            .model = try asset_manager.load_model(self.model_path),
        };
    }
};

pub const AnimatedRenderable = struct {
    model: handles.ModelHandle,
    animation: handles.AnimHandle,
    anim_idx: usize = 0,
    anim_frame: f32 = 0,
    anim_speed: f32 = 30,
};

pub const SceneAnimatedRenderable = struct {
    model_path: []const u8,
    animation_path: []const u8,

    pub fn resolve_asset(self: SceneAnimatedRenderable, asset_manager: *AssetManager) !AnimatedRenderable {
        return .{
            .model = try asset_manager.load_model(self.model_path),
            .animation = try asset_manager.load_animations(self.animation_path),
        };
    }
};

pub const DefaultSceneComponentSet = struct {
    transforms: ?Transform = null,
    static_renderables: ?SceneStaticRenderable = null,
    animated_renderables: ?SceneAnimatedRenderable = null,
};
