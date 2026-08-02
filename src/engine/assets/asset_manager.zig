const std = @import("std");
const rl = @import("raylib");
const assets = @import("assets.zig");

const Allocator: type = std.mem.Allocator;

const AssetId: type = u32;

pub const AssetManager = struct {
    allocator: Allocator,
    model_registry: std.AutoHashMap(AssetId, Model),
    animation_registry: std.AutoHashMap(AssetId, Animation),
    path_to_id_map: std.StringHashMap(AssetId),
    _id: u32 = 0,

    pub fn init(props: AssetManagerProps) AssetManager {
        return .{
            .allocator = props.allocator,
            .model_registry = .init(props.allocator),
            .animation_registry = .init(props.allocator),
            .path_to_id_map = .init(props.allocator),
        };
    }

    pub fn deinit(self: *AssetManager) void {
        var model_iter = self.model_registry.keyIterator();

        while (model_iter.next()) |model_id| {
            self.unload_model(model_id.*);
        }

        var animation_iter = self.animation_registry.keyIterator();
        while (animation_iter.next()) |anim_id| {
            self.unload_animations(anim_id.*);
        }

        self.model_registry.deinit();
        self.animation_registry.deinit();
        self.path_to_id_map.deinit();
    }

    pub fn load_model(self: *AssetManager, file_path: []const u8) !AssetId {
        if (self.path_to_id_map.get(file_path)) |val| {
            return val;
        }

        self._id += 1;
        try self.path_to_id_map.put(file_path, self._id);

        const model = try assets.load_model(file_path, self.allocator);
        try self.model_registry.put(self._id, .{ .model = model });

        return self._id;
    }

    pub fn load_model_instance(self: *AssetManager, file_path: []const u8) !AssetId {
        self._id += 1;
        const model = try assets.load_model(file_path, self.allocator);
        try self.model_registry.put(self._id, .{ .model = model });

        return self._id;
    }

    pub fn get_model(self: *AssetManager, id: AssetId) !Model {
        return self.model_registry.get(id) orelse return error.ModelNotFound;
    }

    pub fn get_model_ptr(self: *AssetManager, id: AssetId) !*Model {
        return self.model_registry.getPtr(id) orelse return error.ModelNotFound;
    }

    pub fn unload_model(self: *AssetManager, id: AssetId) void {
        if (self.model_registry.get(id)) |model| {
            rl.unloadModel(model.model);

            _ = self.model_registry.remove(id);
        }
    }

    pub fn load_animations(self: *AssetManager, file_path: []const u8) !AssetId {
        if (self.path_to_id_map.get(file_path)) |val| {
            return val;
        }

        self._id += 1;
        try self.path_to_id_map.put(file_path, self._id);

        const animations = try assets.load_animations(file_path, self.allocator);
        try self.animation_registry.put(self._id, .{ .animations = animations });

        return self._id;
    }

    pub fn get_animation(self: *AssetManager, id: AssetId) !Animation {
        return self.animation_registry.get(id) orelse return error.AnimationNotFound;
    }

    pub fn unload_animations(self: *AssetManager, id: AssetId) void {
        if (self.animation_registry.get(id)) |animation| {
            rl.unloadModelAnimations(animation.animations);

            _ = self.animation_registry.remove(id);
        }
    }
};

const AssetManagerProps = struct {
    allocator: Allocator,
};

pub const Model = struct {
    model: rl.Model,
};

pub const Animation = struct {
    animations: []rl.ModelAnimation,
};
