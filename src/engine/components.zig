const std = @import("std");
const rl = @import("raylib");
const handles = @import("handles.zig");
const common = @import("common.zig");
const kignis_asset_manager = @import("asset_manager.zig");

const AssetManager = kignis_asset_manager.AssetManager;
const ComponentId = @import("ecs/component.zig").ComponentId;
const Vector3 = common.Vector3;
const Color = common.Color;
const ShapeSpec = kignis_asset_manager.ShapeSpec;
const TextureSpec = kignis_asset_manager.TextureSpec;

pub const Transform = struct {
    position: Vector3 = .zero(),
    rotation: Vector3 = .zero(),
    scale: Vector3 = .init(1.0, 1.0, 1.0),

    pub fn format(
        self: Vector3,
        comptime fmt: []const u8,
        options: std.fmt.FormatOptions,
        writer: anytype,
    ) !void {
        _ = fmt;
        _ = options;
        try writer.print("Vec3({d:.2}, {d:.2}, {d:.2})", .{ self.x, self.y, self.z });
    }
};

pub const StaticRenderable = struct {
    visible: bool = true,
    model: handles.ModelHandle,
    tint: Color = .white,
};

pub const SceneStaticRenderable = struct {
    source: union(enum) {
        model_path: []const u8,
        mesh: MeshSpec,
    } = .{ .mesh = .{ .shape = .{ .cube = .{ .width = 1, .height = 1, .length = 1 } } } },
    tint: Color = .white,

    pub fn resolve_asset(self: SceneStaticRenderable, asset_manager: *AssetManager) !StaticRenderable {
        switch (self.source) {
            .model_path => |path| {
                return .{
                    .model = try asset_manager.load_model(path),
                    .tint = self.tint,
                };
            },
            .mesh => |m| {
                const model = try asset_manager.gen_mesh(m.shape);
                if (m.texture) |text| try asset_manager.set_texture(model, try asset_manager.gen_texture(text));

                return .{ .model = model, .tint = self.tint };
            },
        }
    }
};

pub const MeshSpec = struct {
    shape: ShapeSpec,
    texture: ?TextureSpec = null,
};

pub const AnimatedRenderable = struct {
    model: handles.ModelHandle,
    animation: handles.AnimHandle,
    anim_idx: usize = 0,
    anim_frame: f32 = 0,
    anim_speed: f32 = 30,
};

pub const SceneAnimatedRenderable = struct {
    model_path: []const u8 = "",
    animation_path: []const u8 = "",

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
