const rl = @import("raylib");
const AssetId = @import("../assets/asset_manager.zig").AssetId;

pub const Transform = struct {
    position: rl.Vector3 = .zero(),
    rotation: rl.Vector3 = .zero(),
    scale: rl.Vector3 = .init(1.0, 1.0, 1.0),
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
