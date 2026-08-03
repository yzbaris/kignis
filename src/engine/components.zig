const rl = @import("raylib");

const asset_manager = @import("assets/asset_manager.zig");

const Model = asset_manager.Model;
const Animation = asset_manager.Animation;
const AssetId = asset_manager.AssetId;
const Vector3 = @import("common.zig").Vector3;

pub const Transform = struct {
    position: Vector3 = .zero(),
    rotation: Vector3 = .zero(),
    scale: Vector3 = .init(1.0, 1.0, 1.0),
};

pub const StaticRenderable = struct {
    model: Model,
    tint: rl.Color = .white,
};

pub const AnimatedRenderable = struct {
    model: Model,
    animation: Animation,
    anim_idx: usize = 0,
    anim_frame: f32 = 0,
    anim_speed: f32 = 30,
};
