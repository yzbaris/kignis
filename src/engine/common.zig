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

    pub fn sub(self: Vector3, other: Vector3) Vector3 {
        return .init(self.x - other.x, self.y - other.y, self.z - other.z);
    }

    pub fn dot(self: Vector3, other: Vector3) f32 {
        return self.x * other.x + self.y * other.y + self.z * other.z;
    }

    pub fn mult(self: Vector3, multipler: f32) Vector3 {
        return .init(self.x * multipler, self.y * multipler, self.z * multipler);
    }
};

pub fn to_rl_vec3(from: Vector3) rl.Vector3 {
    return .{ .x = from.x, .y = from.y, .z = from.z };
}

pub const Vector2 = struct {
    x: f32,
    y: f32,

    pub fn init(x: f32, y: f32) Vector2 {
        return .{ .x = x, .y = y };
    }

    pub fn zero() Vector2 {
        return .{ .x = 0, .y = 0 };
    }

    pub fn add(self: Vector2, other: Vector2) Vector2 {
        return .init(self.x + other.x, self.y + other.y);
    }

    pub fn sub(self: Vector2, other: Vector2) Vector2 {
        return .init(self.x - other.x, self.y - other.y);
    }

    pub fn mult(self: Vector2, multipler: f32) Vector2 {
        return .init(self.x * multipler, self.y * multipler);
    }

    pub fn length(self: Vector2) f32 {
        return @sqrt(self.x * self.x + self.y * self.y);
    }

    pub fn normalized(self: Vector2) Vector2 {
        const len = self.length();

        if (len == 0) return .zero();

        return .init(self.x / len, self.y / len);
    }

    pub fn to_vec3(self: Vector2, z: f32) Vector3 {
        return .init(self.x, self.y, z);
    }
};

pub fn to_rl_vec2(from: Vector2) rl.Vector2 {
    return .{ .x = from.x, .y = from.y };
}

/// A world-space ray, as produced by Camera.screen_ray.
pub const Ray = struct {
    origin: Vector3,
    direction: Vector3,
};

pub const Rectangle = struct {
    x: f32,
    y: f32,
    width: f32,
    height: f32,

    pub fn init(x: f32, y: f32, width: f32, height: f32) Rectangle {
        return .{ .x = x, .y = y, .width = width, .height = height };
    }

    pub fn to_rl(from: Rectangle) rl.Rectangle {
        return .{
            .x = from.x,
            .y = from.y,
            .width = from.width,
            .height = from.height,
        };
    }
};

pub const Color = extern struct {
    r: u8,
    g: u8,
    b: u8,
    a: u8,

    pub const light_gray = Color.init(200, 200, 200, 255);
    pub const gray = Color.init(130, 130, 130, 255);
    pub const dark_gray = Color.init(80, 80, 80, 255);
    pub const yellow = Color.init(253, 249, 0, 255);
    pub const gold = Color.init(255, 203, 0, 255);
    pub const orange = Color.init(255, 161, 0, 255);
    pub const pink = Color.init(255, 109, 194, 255);
    pub const red = Color.init(230, 41, 55, 255);
    pub const maroon = Color.init(190, 33, 55, 255);
    pub const green = Color.init(0, 228, 48, 255);
    pub const lime = Color.init(0, 158, 47, 255);
    pub const dark_green = Color.init(0, 117, 44, 255);
    pub const sky_blue = Color.init(102, 191, 255, 255);
    pub const blue = Color.init(0, 121, 241, 255);
    pub const dark_blue = Color.init(0, 82, 172, 255);
    pub const purple = Color.init(200, 122, 255, 255);
    pub const violet = Color.init(135, 60, 190, 255);
    pub const dark_purple = Color.init(112, 31, 126, 255);
    pub const beige = Color.init(211, 176, 131, 255);
    pub const brown = Color.init(127, 106, 79, 255);
    pub const dark_brown = Color.init(76, 63, 47, 255);

    pub const white = Color.init(255, 255, 255, 255);
    pub const black = Color.init(0, 0, 0, 255);
    pub const blank = Color.init(0, 0, 0, 0);
    pub const magenta = Color.init(255, 0, 255, 255);
    pub const ray_white = Color.init(245, 245, 245, 255);

    pub fn init(r: u8, g: u8, b: u8, a: u8) Color {
        return Color{ .r = r, .g = g, .b = b, .a = a };
    }

    pub fn to_rl(self: Color) rl.Color {
        return .init(self.r, self.g, self.b, self.a);
    }
};
