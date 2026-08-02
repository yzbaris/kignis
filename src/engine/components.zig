const rl = @import("raylib");
const AssetId = @import("assets/asset_manager.zig").AssetId;
const Vector3 = @import("common.zig").Vector3;

pub const Transform = struct {
    position: Vector3 = .zero(),
    rotation: Vector3 = .zero(),
    scale: Vector3 = .init(1.0, 1.0, 1.0),
};

pub const Model = struct {
    model_id: AssetId,
};

pub const AnimatedModel = struct {
    animation_id: AssetId,
    curr_anim_idx: usize,
    frame: u32 = 0,
    speed: f32 = 60,
    playing: bool,
};
