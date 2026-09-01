const std = @import("std");
const rl = @import("raylib");
const handles = @import("handles.zig");
const common = @import("common.zig");

const Allocator: type = std.mem.Allocator;
const Color = common.Color;

const AssetManagerProps = struct {
    allocator: Allocator,
    assets_root: []const u8,
};

const ModelAsset = struct {
    model: rl.Model,
    mesh: ?rl.Mesh = null,
    texture: ?rl.Texture = null,
};

const ModelTexture = struct { texture: rl.Texture };

pub const AssetManager = struct {
    allocator: Allocator,
    assets_root: []const u8,
    model_registry: std.AutoHashMap(handles.ModelHandle, ModelAsset),
    model_path_map: std.StringHashMap(handles.ModelHandle),
    animation_registry: std.AutoHashMap(handles.AnimHandle, []rl.ModelAnimation),
    anim_path_map: std.StringHashMap(handles.AnimHandle),
    shader_registry: std.AutoHashMap(handles.ShaderHandle, rl.Shader),
    shader_path_map: std.StringHashMap(handles.ShaderHandle),
    _model_next_id: usize,
    _anim_next_id: usize,
    _shader_next_id: usize,

    pub fn init(props: AssetManagerProps) AssetManager {
        return .{
            .allocator = props.allocator,
            .assets_root = props.assets_root,
            .model_registry = .init(props.allocator),
            .model_path_map = .init(props.allocator),
            .animation_registry = .init(props.allocator),
            .anim_path_map = .init(props.allocator),
            .shader_registry = .init(props.allocator),
            .shader_path_map = .init(props.allocator),
            ._model_next_id = 0,
            ._anim_next_id = 0,
            ._shader_next_id = 0,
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

        var shader_iter = self.shader_registry.keyIterator();
        while (shader_iter.next()) |anim_id| {
            self.unload_shader(anim_id.*);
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

    pub fn asset_path_to_file_path(self: *AssetManager, asset_path: []const u8) ![]const u8 {
        return try std.Io.Dir.path.join(self.allocator, &.{ self.assets_root, asset_path });
    }

    pub fn register_model(self: *AssetManager, model: rl.Model, texture: ?rl.Texture) !handles.ModelHandle {
        const id = self._gen_next_model_id();

        try self.model_registry.put(id, .{ .model = model, .texture = texture });

        return id;
    }

    pub fn load_model(self: *AssetManager, asset_path: []const u8) !handles.ModelHandle {
        if (self.model_path_map.get(asset_path)) |val| {
            return val;
        }

        const id = self._gen_next_model_id();
        try self.model_path_map.put(try self.allocator.dupe(u8, asset_path), id);

        const model_file_path = try self.asset_path_to_file_path(asset_path);
        defer self.allocator.free(model_file_path);

        const model = try self.load_rl_model(model_file_path);
        try self.model_registry.put(id, .{ .model = model });

        return id;
    }

    pub fn load_model_instance(self: *AssetManager, asset_path: []const u8) !handles.ModelHandle {
        const id = self._gen_next_model_id();

        const model_file_path = try self.asset_path_to_file_path(asset_path);
        defer self.allocator.free(model_file_path);

        const model = try self.load_rl_model(model_file_path);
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

            var it = self.model_path_map.iterator();
            while (it.next()) |entry| {
                if (entry.value_ptr.* == id) {
                    _ = self.model_path_map.remove(entry.key_ptr.*);
                    break;
                }
            }
        }
    }

    pub fn gen_mesh(self: *AssetManager, spec: ShapeSpec) !handles.ModelHandle {
        const id = self._gen_next_model_id();
        const mesh: rl.Mesh = switch (spec) {
            .plane => |p| rl.genMeshPlane(p.width, p.length, p.res_x, p.res_z),
            .cube => |c| rl.genMeshCube(c.width, c.height, c.length),
            .sphere => |s| rl.genMeshSphere(s.radius, s.rings, s.slices),
            .cylinder => |c| rl.genMeshCylinder(c.radius, c.height, c.slices),
        };

        const model = try rl.loadModelFromMesh(mesh);
        try self.model_registry.put(id, .{ .model = model, .mesh = mesh });

        return id;
    }

    pub fn gen_texture(_: *AssetManager, spec: TextureSpec) !ModelTexture {
        const img = switch (spec) {
            .checked => |c| rl.genImageChecked(c.width, c.height, c.check_x, c.check_y, c.a.to_rl(), c.b.to_rl()),
            .gradient_radial => |r| rl.genImageGradientRadial(r.width, r.height, r.density, r.inner.to_rl(), r.outer.to_rl()),
            .gradient_square => |s| rl.genImageGradientSquare(s.width, s.height, s.density, s.inner.to_rl(), s.outer.to_rl()),
        };
        defer rl.unloadImage(img);

        return .{ .texture = try rl.loadTextureFromImage(img) };
    }

    pub fn set_texture(self: *AssetManager, id: handles.ModelHandle, model_texture: ModelTexture) !void {
        const model_asset = self.model_registry.getPtr(id) orelse return error.ModelNotFound;
        model_asset.texture = model_texture.texture;
        model_asset.model.materials[0].maps[@intFromEnum(rl.MaterialMapIndex.albedo)].texture = model_texture.texture;
    }

    pub fn load_animations(self: *AssetManager, asset_path: []const u8) !handles.AnimHandle {
        if (self.anim_path_map.get(asset_path)) |val| {
            return val;
        }

        const id = self._gen_next_anim_id();
        try self.anim_path_map.put(try self.allocator.dupe(u8, asset_path), id);

        const anim_file_path = try self.asset_path_to_file_path(asset_path);
        defer self.allocator.free(anim_file_path);

        const animations = try self.load_rl_animations(anim_file_path);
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

    fn load_rl_model(self: *AssetManager, file_path: []const u8) !rl.Model {
        const file_path_z = try self.allocator.dupeZ(u8, file_path);
        defer self.allocator.free(file_path_z);

        const model = rl.cdef.LoadModel(@ptrCast(file_path_z));

        if (model.meshes == null or model.materials == null or model.meshMaterial == null or model.meshCount == 0 or model.materialCount == 0) {
            return error.LoadModel;
        }

        return model;
    }

    fn load_rl_animations(self: *AssetManager, file_path: []const u8) ![]rl.ModelAnimation {
        const anim_path_z = try self.allocator.dupeZ(u8, file_path);
        defer self.allocator.free(anim_path_z);

        return try rl.loadModelAnimations(anim_path_z);
    }

    pub fn get_shader(self: *AssetManager, id: handles.ShaderHandle) ![]rl.Shader {
        return self.shader_registry.get(id) orelse return error.ShaerNotFound;
    }

    pub fn load_shader(self: *AssetManager, vs_path: ?[]const u8, fs_path: ?[]const u8) !handles.ShaderHandle {
        const vs_path_z = if (vs_path) |vs| try self.allocator.dupeZ(u8, vs) else null;
        defer if (vs_path_z) |vs_z| self.allocator.free(vs_z);

        const fs_path_z = if (fs_path) |fs| try self.allocator.dupeZ(u8, fs) else null;
        defer if (fs_path_z) |fs_z| self.allocator.free(fs_z);

        return try rl.loadShader(vs_path_z, fs_path_z);
    }

    pub fn unload_shader(self: *AssetManager, id: handles.ShaderHandle) void {
        if (self.shader_registry.get(id)) |shader| {
            rl.unloadShader(shader);

            _ = self.shader_registry.remove(id);
        }
    }
};

pub const ShapeSpec = union(enum) {
    plane: struct { width: f32, length: f32, res_x: i32 = 1, res_z: i32 = 1 },
    cube: struct { width: f32, height: f32, length: f32 },
    sphere: struct { radius: f32, rings: i32 = 16, slices: i32 = 16 },
    cylinder: struct { radius: f32, height: f32, slices: i32 = 16 },
};

pub const TextureSpec = union(enum) {
    checked: struct { width: i32, height: i32, check_x: i32, check_y: i32, a: Color, b: Color },
    gradient_radial: struct { width: i32, height: i32, density: f32, inner: Color, outer: Color },
    gradient_square: struct { width: i32, height: i32, density: f32, inner: Color, outer: Color },
};
