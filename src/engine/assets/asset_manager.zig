const std = @import("std");
const rl = @import("raylib");
const assets = @import("assets.zig");
const handles = @import("handles.zig");

const Allocator: type = std.mem.Allocator;

pub const AssetManager = struct {
    allocator: Allocator,
    model_registry: std.AutoHashMap(handles.ModelHandle, ModelAsset),
    model_path_map: std.StringHashMap(handles.ModelHandle),
    animation_registry: std.AutoHashMap(handles.AnimHandle, []rl.ModelAnimation),
    anim_path_map: std.StringHashMap(handles.AnimHandle),
    _model_next_id: usize,
    _anim_next_id: usize,

    pub fn init(props: AssetManagerProps) AssetManager {
        return .{
            .allocator = props.allocator,
            .model_registry = .init(props.allocator),
            .model_path_map = .init(props.allocator),
            .animation_registry = .init(props.allocator),
            .anim_path_map = .init(props.allocator),
            ._model_next_id = 0,
            ._anim_next_id = 0,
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
        self.model_path_map.deinit();
        self.animation_registry.deinit();
        self.anim_path_map.deinit();
    }

    pub fn _gen_next_model_id(self: *AssetManager) handles.ModelHandle {
        self._model_next_id += 1;
        return @enumFromInt(self._model_next_id);
    }

    pub fn _gen_next_anim_id(self: *AssetManager) handles.AnimHandle {
        self._anim_next_id += 1;
        return @enumFromInt(self._anim_next_id);
    }

    pub fn register_model(self: *AssetManager, model: rl.Model, texture: ?rl.Texture) !handles.ModelHandle {
        const id = self._gen_next_model_id();

        try self.model_registry.put(id, .{ .model = model, .texture = texture });

        return id;
    }

    pub fn load_model(self: *AssetManager, file_path: []const u8) !handles.ModelHandle {
        if (self.model_path_map.get(file_path)) |val| {
            return val;
        }

        const id = self._gen_next_model_id();
        try self.model_path_map.put(file_path, id);

        const model = try assets.load_model(file_path, self.allocator);
        try self.model_registry.put(id, .{ .model = model });

        return id;
    }

    pub fn load_model_instance(self: *AssetManager, file_path: []const u8) !handles.ModelHandle {
        const id = self._gen_next_model_id();

        const model = try assets.load_model(file_path, self.allocator);
        try self.model_registry.put(id, .{ .model = model });

        return id;
    }

    pub fn get_model(self: *AssetManager, id: handles.ModelHandle) !ModelAsset {
        return self.model_registry.get(id) orelse return error.ModelNotFound;
    }

    pub fn get_model_ptr(self: *AssetManager, id: handles.ModelHandle) !*rl.Model {
        return self.model_registry.getPtr(id) orelse return error.ModelNotFound;
    }

    pub fn unload_model(self: *AssetManager, id: handles.ModelHandle) void {
        if (self.model_registry.get(id)) |model| {
            rl.unloadModel(model.model);
            if (model.texture) |texture| rl.unloadTexture(texture);

            _ = self.model_registry.remove(id);
        }
    }

    pub fn load_animations(self: *AssetManager, file_path: []const u8) !handles.AnimHandle {
        if (self.anim_path_map.get(file_path)) |val| {
            return val;
        }

        const id = self._gen_next_anim_id();
        try self.anim_path_map.put(file_path, id);

        const animations = try assets.load_animations(file_path, self.allocator);
        try self.animation_registry.put(id, animations);

        return id;
    }

    pub fn get_animation(self: *AssetManager, id: handles.AnimHandle) ![]rl.ModelAnimation {
        return self.animation_registry.get(id) orelse return error.AnimationNotFound;
    }

    pub fn unload_animations(self: *AssetManager, id: handles.AnimHandle) void {
        if (self.animation_registry.get(id)) |animations| {
            rl.unloadModelAnimations(animations);

            _ = self.animation_registry.remove(id);
        }
    }
};

const AssetManagerProps = struct {
    allocator: Allocator,
};

const ModelAsset = struct {
    model: rl.Model,
    texture: ?rl.Texture = null,
};
