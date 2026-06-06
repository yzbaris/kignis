const std = @import("std");
const rl = @import("raylib");
const Animations = @import("animations.zig").Animations;

fn loadModelZ(file_name: [:0]const u8) error{LoadModel}!rl.Model {
    const model = rl.cdef.LoadModel(@ptrCast(file_name));

    if (model.meshes == null or model.materials == null or model.meshMaterial == null or model.meshCount == 0 or model.materialCount == 0) {
        return error.LoadModel;
    }

    return model;
}

pub fn loadModel(file_path: []const u8, allocator: std.mem.Allocator) !rl.Model {
    const file_path_z = try allocator.dupeZ(u8, file_path);
    defer allocator.free(file_path_z);

    return try loadModelZ(file_path_z);
}

pub fn loadAnimations(file_path: []const u8, allocator: std.mem.Allocator) ![]rl.ModelAnimation {
    const anim_path_z = try allocator.dupeZ(u8, file_path);
    defer allocator.free(anim_path_z);

    return try rl.loadModelAnimations(anim_path_z);
}
