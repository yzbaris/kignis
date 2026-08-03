const rl = @import("raylib");

pub const Vector3 = struct {
    x: f32,
    y: f32,
    z: f32,

    pub fn init(x: f32, y: f32, z: f32) Vector3 {
        return .{ .x = x, .y = y, .z = z };
    }

    pub fn zero() Vector3 {
        return .{ .x = 0, .y = 0, .z = 0 };
    }
};

pub fn to_rl_vec3(from: Vector3) rl.Vector3 {
    return .{ .x = from.x, .y = from.y, .z = from.z };
}
