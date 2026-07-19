const std = @import("std");
const rl = @import("raylib");
const Assets = @import("assets/assets.zig");

const AssetLoader = @import("assets/asset_loader.zig");
const SceneFile = AssetLoader.SceneFile;
const AssetBank = AssetLoader.AssetBank;
const Camera = @import("camera.zig").Camera;
const Player = @import("player.zig").Player;
const Terrain = @import("terrain.zig").Terrain;
const AnimationLibrary = @import("animations.zig").AnimationLibrary;
const AnimationStateMachine = @import("animations.zig").AnimationStateMachine;

pub const Scene = struct {
    camera: Camera,
    player: Player,
    terrain: Terrain,
    models_map: std.StringHashMap(rl.Model),
    animations_map: std.StringHashMap([]rl.ModelAnimation),
    animation_library_map: std.StringHashMap(*AnimationLibrary),
    clip_list: std.ArrayList(std.StringHashMap(*rl.ModelAnimation)),

    pub fn build(scene_file: *SceneFile, asset_bank: *AssetBank, allocator: std.mem.Allocator) !Scene {
        var models_map = std.StringHashMap(rl.Model).init(allocator);
        var animations_map = std.StringHashMap([]rl.ModelAnimation).init(allocator);
        var animation_library_map = std.StringHashMap(*AnimationLibrary).init(allocator);
        var clip_list: std.ArrayList(std.StringHashMap(*rl.ModelAnimation)) = .empty;

        var camera: Camera = undefined;
        var player: Player = undefined;
        var terrain: Terrain = undefined;

        for (scene_file.entities) |entity| {
            switch (entity.type) {
                .actor => {
                    if (cmp(entity.id, "player")) {
                        const model_scene_data = entity.model orelse return error.MissingSceneModelData;
                        const anim_scene_data_list = entity.animations orelse return error.MissingSceneAnimationData;
                        const transform = entity.transform orelse return error.MissingTransformComponent;

                        const model: *rl.Model = try get_or_load_model(&models_map, allocator, asset_bank, model_scene_data.id);

                        const animation_library = try allocator.create(AnimationLibrary);
                        animation_library.* = AnimationLibrary.init(allocator);

                        var default_animation_set_id: []const u8 = "";
                        for (anim_scene_data_list) |anim_scene_data| {
                            const anims = try get_or_load_animation(&animations_map, allocator, asset_bank, anim_scene_data.id);
                            var clip_map = std.StringHashMap(*rl.ModelAnimation).init(allocator);

                            for (anims) |*anim| {
                                try clip_map.put(&anim.name, anim);
                            }

                            try animation_library.add_animation_set(anim_scene_data.id, clip_map);

                            try clip_list.append(allocator, clip_map);
                            if (cmp(default_animation_set_id, "")) {
                                default_animation_set_id = anim_scene_data.id;
                            }
                        }
                        try animation_library_map.put(entity.id, animation_library);

                        player = Player.init(convert_vec(transform.position), model, animation_library, undefined);
                        try player.animator.set_animation_set(default_animation_set_id);

                        if (entity.animation_state_id) |state_id| {
                            const animation_state_asset = asset_bank.animation_state_map.getPtr(state_id) orelse return error.MissingAnimationState;
                            player.animator.state_machine = try AnimationStateMachine.init(animation_state_asset, allocator);
                        }
                    }
                },
                .camera => {
                    const transform = entity.transform orelse return error.MissingTransformComponent;
                    camera = Camera.init_for_tps(convert_vec(transform.position));
                },
                .terrain => {
                    const terrain_comp = entity.terrain orelse return error.MissingTerrainComponent;
                    const transform = entity.transform orelse return error.MissingTransformComponent;
                    terrain = try Terrain.init(terrain_comp.heightmap_path, terrain_comp.texture_path, convert_vec(transform.position), convert_vec(terrain_comp.size), allocator);
                },
            }
        }

        player.camera = &camera;

        return .{ .camera = camera, .player = player, .terrain = terrain, .models_map = models_map, .animations_map = animations_map, .clip_list = clip_list, .animation_library_map = animation_library_map };
    }

    pub fn deinit(self: *Scene, allocator: std.mem.Allocator) void {
        self.clip_list.deinit(allocator);
        self.terrain.deinit();

        var model_it = self.models_map.valueIterator();
        while (model_it.next()) |model| {
            rl.unloadModel(model.*);
        }
        self.models_map.deinit();

        var animation_it = self.animations_map.valueIterator();
        while (animation_it.next()) |animations| {
            rl.unloadModelAnimations(animations.*);
        }
        self.animations_map.deinit();

        var animation_lib_it = self.animation_library_map.valueIterator();
        while (animation_lib_it.next()) |animation_lib| {
            animation_lib.*.deinit();
            allocator.destroy(animation_lib.*);
        }
        self.animation_library_map.deinit();
    }

    pub fn update(self: *Scene, dt: f32) void {
        self.player.update(dt);
        self.camera.set_target(self.player.pos.add(.{ .x = 0, .y = 2, .z = 0 }), self.player.get_forward());
        self.camera.update(dt);
    }

    pub fn draw(self: *Scene) void {
        rl.clearBackground(.ray_white);

        self.camera.cam.begin();
        defer self.camera.cam.end();

        self.terrain.draw();
        self.player.draw();
    }
};

fn get_or_load_model(
    map: *std.StringHashMap(rl.Model),
    allocator: std.mem.Allocator,
    asset_bank: *AssetBank,
    id: []const u8,
) !*rl.Model {
    if (map.getPtr(id)) |model| {
        return model;
    }

    const model_asset_data = asset_bank.get_models(id) orelse return error.AssetModelNotFound;

    const model = try Assets.load_model(model_asset_data.path, allocator);

    try map.put(id, model);

    return map.getPtr(id).?;
}

fn get_or_load_animation(
    map: *std.StringHashMap([]rl.ModelAnimation),
    allocator: std.mem.Allocator,
    asset_bank: *AssetBank,
    id: []const u8,
) ![]rl.ModelAnimation {
    if (map.get(id)) |animation| {
        return animation;
    }

    const animation_asset_data = asset_bank.get_animation(id) orelse return error.AssetModelNotFound;

    const animations = try Assets.load_animations(animation_asset_data.path, allocator);

    try map.put(id, animations);

    return animations;
}

fn convert_vec(v3: AssetLoader.Vec3) rl.Vector3 {
    return .{ .x = v3[0], .y = v3[1], .z = v3[2] };
}

fn cmp(first: []const u8, second: []const u8) bool {
    return std.mem.eql(u8, first, second);
}
