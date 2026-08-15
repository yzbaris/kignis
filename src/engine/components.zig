const std = @import("std");
const rl = @import("raylib");
const handles = @import("assets/handles.zig");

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

pub const AnimatedRenderable = struct {
    model: handles.ModelHandle,
    animation: handles.AnimHandle,
    anim_idx: usize = 0,
    anim_frame: f32 = 0,
    anim_speed: f32 = 30,
};

pub const DefaultComponentSet = struct {
    transforms: ?Transform,
    static_renderables: ?StaticRenderable,
    animated_renderables: ?AnimatedRenderable,
};
