const std = @import("std");
const rl = @import("raylib");
const handles = @import("handles.zig");
const StaticRenderable = @import("components.zig").StaticRenderable;
const Transform = @import("components.zig").Transform;
const AssetManager = @import("asset_manager.zig").AssetManager;

var asset_manager: *AssetManager = undefined;
var is_init: bool = false;

pub fn setup(manager: *AssetManager) void {
    asset_manager = manager;
    is_init = true;
}

pub fn deinit() void {
    is_init = false;
}

pub fn render(renderable: *const StaticRenderable, transform: *const Transform) !void {
    if (!renderable.visible) return;

    std.debug.assert(is_init);
    const model_asset = try asset_manager.get_model(renderable.model);

    rl.drawModel(
        model_asset.model,
        .init(transform.position.x, transform.position.y, transform.position.z),
        transform.scale.x, // TODO: fix
        renderable.tint.to_rl(),
    );
}
