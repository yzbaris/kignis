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

    pub fn length(self: Vector3) f32 {
        return @sqrt(self.x * self.x + self.y * self.y + self.z * self.z);
    }

    pub fn normalized(self: Vector3) Vector3 {
        const len = self.length();

        if (len == 0) return .zero();

        return .init(self.x / len, self.y / len, self.z / len);
    }

    pub fn add(self: Vector3, other: Vector3) Vector3 {
        return .init(self.x + other.x, self.y + other.y, self.z + other.z);
    }

    pub fn mult(self: Vector3, multipler: f32) Vector3 {
        return .init(self.x * multipler, self.y * multipler, self.z * multipler);
    }
};

pub fn to_rl_vec3(from: Vector3) rl.Vector3 {
    return .{ .x = from.x, .y = from.y, .z = from.z };
}

pub const Rectangle = struct {
    x: f32,
    y: f32,
    width: f32,
    height: f32,

    pub fn init(x: f32, y: f32, width: f32, height: f32) Rectangle {
        return .{ .x = x, .y = y, .width = width, .height = height };
    }
};

pub fn to_rl_rect(from: Rectangle) rl.Rectangle {
    return .{
        .x = from.x,
        .y = from.y,
        .width = from.width,
        .height = from.height,
    };
}
