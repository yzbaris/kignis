const std = @import("std");
const rl = @import("raylib");
const util = @import("../util.zig");
const Animation = @import("../animations.zig").Animation;

pub const Vec3 = [3]f32;

pub const SceneFile = struct {
    version: []const u8,
    name: []const u8,
    sky: ?Sky = null,
    assets: []SceneAsset,
    entities: []SceneEntity,

    pub fn asset_count(self: *const SceneFile) usize {
        var count: usize = 0;

        for (self.entities) |entity| {
            if (entity.model != null) {
                count += 1;
            }
        }

        return count;
    }
};

const EntityType = enum {
    camera,
    actor,
    static,
    terrain,
    light,
};

const SceneAssetKind = enum { model, animation };

pub const SceneAsset = struct {
    id: []const u8,
    kind: SceneAssetKind,
    path: []const u8,
};

const Sky = struct {
    color: []const u8,
};

const SceneEntity = struct {
    id: []const u8,
    type: EntityType,
    transform: ?Transform = null,

    model: ?SceneModelData = null,
    animations: ?[]SceneAnimationData = null,
    animation_state_id: ?[]const u8 = null,
    terrain: ?TerrainComponent = null,
    light: ?SceneLightData = null,
};

const Transform = struct {
    position: Vec3 = .{ 0, 0, 0 },
    rotation: Vec3 = .{ 0, 0, 0 },
    scale: Vec3 = .{ 1, 1, 1 },
};

const SceneModelData = struct {
    id: []const u8,
};

const SceneAnimationData = struct {
    id: []const u8,
};

const TerrainComponent = struct {
    size: Vec3,
    heightmap_path: []const u8,
    texture_path: []const u8,
};

const LightType = enum {
    point,
    sun,
    spot,
};

const SceneLightData = struct {
    light_type: LightType,
    color: [3]u8 = .{ 255, 255, 255 },
    intensity: f32 = 1.0,
    range: ?f32 = null,
    spot_angle: ?f32 = null,
};

pub const AssetBank = struct {
    model_data_map: std.StringHashMap(ModelAssetData.ModelItem),
    animation_data_map: std.StringHashMap(AnimationAssetData.AnimationItem),
    animation_state_map: std.StringHashMap(AnimationAssetData.AnimationStateItem),
    model_asset_path: []const u8 = "assets/data/models.json",
    animation_asset_path: []const u8 = "assets/data/animations.json",
    curr_scene_file: SceneFile = undefined,

    pub fn init(allocator: std.mem.Allocator) !AssetBank {
        const model_map = std.StringHashMap(ModelAssetData.ModelItem).init(allocator);
        const anim_map = std.StringHashMap(AnimationAssetData.AnimationItem).init(allocator);
        const anim_state_map = std.StringHashMap(AnimationAssetData.AnimationStateItem).init(allocator);

        return .{
            .model_data_map = model_map,
            .animation_data_map = anim_map,
            .animation_state_map = anim_state_map,
            .curr_scene_file = undefined,
        };
    }

    pub fn deinit(self: *AssetBank) void {
        self.model_data_map.deinit();
        self.animation_data_map.deinit();
        self.animation_state_map.deinit();
    }

    pub fn load(self: *AssetBank, io: std.Io, allocator: std.mem.Allocator) !void {
        const animation_asset_data = (try util.load_json_file(AnimationAssetData, io, allocator, self.animation_asset_path)).value;

        for (animation_asset_data.items) |anim_item| {
            try self.animation_data_map.put(anim_item.id, anim_item);
        }

        for (animation_asset_data.states) |anim_state| {
            try self.animation_state_map.put(anim_state.id, anim_state);
        }

        const model_asset_data = (try util.load_json_file(ModelAssetData, io, allocator, self.model_asset_path)).value;

        for (model_asset_data.items) |model_data| {
            try self.model_data_map.put(model_data.id, model_data);
        }
    }

    pub fn load_scene(self: *AssetBank, path: []const u8, io: std.Io, allocator: std.mem.Allocator) !void {
        self.curr_scene_file = (try util.load_json_file(SceneFile, io, allocator, path)).value;
    }

    pub fn get_animation(self: *AssetBank, id: []const u8) ?*AnimationAssetData.AnimationItem {
        return self.animation_data_map.getPtr(id);
    }

    pub fn get_models(self: *AssetBank, id: []const u8) ?*ModelAssetData.ModelItem {
        return self.model_data_map.getPtr(id);
    }
};

pub const AnimationAssetData = struct {
    const AnimationItem = struct { id: []const u8, path: []const u8 };

    const AnimationStateParameter = struct { key: []const u8, type: []const u8 };
    const AnimationStateState = struct { key: []const u8, clip: []const u8, loop: bool };
    const AnimationTransitionCondition = struct { param: []const u8, op: []const u8, value: []const u8 };
    const AnimationTransition = struct { from: []const u8, to: []const u8, conditions: []AnimationTransitionCondition };
    pub const AnimationStateItem = struct { id: []const u8, default_state: []const u8, parameters: []AnimationStateParameter, states: []AnimationStateState, transitions: []AnimationTransition };

    items: []AnimationItem,
    states: []AnimationStateItem,
};

const ModelAssetData = struct {
    const ModelItem = struct { id: []const u8, path: []const u8 };
    items: []ModelItem,
};
