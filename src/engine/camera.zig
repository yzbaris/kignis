const rl = @import("raylib");

const common = @import("common.zig");
const Vector3 = common.Vector3;
const Vector2 = common.Vector2;
const Ray = common.Ray;

pub const Camera = struct {
    _cam: RlCamera,
    target: Vector3,
    pos: Vector3,

    pub fn init(options: CameraOptions) Camera {
        return Camera{
            ._cam = .init(options),
            .pos = options.pos,
            .target = options.target,
        };
    }

    pub fn look_at(self: *Camera, target: Vector3) void {
        self.target = target;
        self._cam.look_at(target);
    }

    pub fn set_pos(self: *Camera, pos: Vector3) void {
        self.pos = pos;
        self._cam.update_pos(pos);
    }

    pub fn frame(self: *Camera, center: Vector3, dir: Vector3, size: f32, fill: f32) void {
        const distance = size * fill;
        self.set_pos(center.add(dir.normalized().mult(distance)));
        self.look_at(center);
    }

    /// Ray through a screen-space point (e.g. the mouse), in world space.
    pub fn screen_ray(self: *Camera, screen_pos: Vector2) Ray {
        return self._cam.screen_ray(screen_pos);
    }

    pub fn begin_capture(self: *Camera) void {
        self._cam.begin_3d_mode();
    }

    pub fn end_capture(self: *Camera) void {
        self._cam.end_3d_mode();
    }

    pub fn update_cam_mode(self: *Camera, mode: CameraMode) void {
        self._cam.update_cam_mode(mode);
    }

    pub fn update(self: *Camera) void {
        self._cam.update();
    }
};

const CameraOptions = struct {
    pos: Vector3,
    fovy: f32 = 45,
    up: Vector3 = .init(0, 1, 0),
    mode: CameraMode = .custom,
    target: Vector3 = .zero(),
};

pub const CameraMode = enum(i32) {
    custom = 0,
    free = 1,
    orbital = 2,
    first_person = 3,
    third_person = 4,
};

pub fn to_rl_cam_mode(self: CameraMode) rl.CameraMode {
    return @enumFromInt(@intFromEnum(self));
}

const RlCamera = struct {
    cam: rl.Camera,
    mode: rl.CameraMode,
    pub fn init(options: CameraOptions) RlCamera {
        var cam: rl.Camera = undefined;

        cam.position = common.to_rl_vec3(options.pos);
        cam.target = .init(0, 0, 0);
        cam.up = common.to_rl_vec3(options.up);
        cam.fovy = options.fovy;
        cam.projection = .perspective;
        return .{
            .cam = cam,
            .mode = to_rl_cam_mode(options.mode),
        };
    }

    pub fn update(self: *RlCamera) void {
        self.cam.update(self.mode);
    }

    pub fn update_cam_mode(self: *RlCamera, mode: CameraMode) void {
        self.mode = to_rl_cam_mode(mode);
    }

    pub fn look_at(self: *RlCamera, target: Vector3) void {
        self.cam.target = common.to_rl_vec3(target);
    }

    pub fn update_pos(self: *RlCamera, pos: Vector3) void {
        self.cam.position = common.to_rl_vec3(pos);
    }

    pub fn screen_ray(self: *RlCamera, screen_pos: Vector2) Ray {
        const ray = rl.getScreenToWorldRay(common.to_rl_vec2(screen_pos), self.cam);
        return .{
            .origin = .init(ray.position.x, ray.position.y, ray.position.z),
            .direction = .init(ray.direction.x, ray.direction.y, ray.direction.z),
        };
    }

    pub fn begin_3d_mode(self: *RlCamera) void {
        rl.beginMode3D(self.cam);
    }

    pub fn end_3d_mode(_: *RlCamera) void {
        rl.endMode3D();
    }
};
