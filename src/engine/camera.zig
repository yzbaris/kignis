const rl = @import("raylib");

pub const Camera = struct {
    cam: rl.Camera,
    mode: rl.CameraMode,
    distance: f32,
    height: f32 = 10,

    pub fn init_for_tps(options: CameraOptions) Camera {
        var cam: rl.Camera = undefined;

        cam.position = .init(options.x, options.y, options.z);
        cam.target = .init(0, 0, 0);
        cam.up = .init(0, 1, 0);
        cam.fovy = 45;
        cam.projection = .perspective;

        return Camera{ .cam = cam, .mode = .free, .distance = 500 };
    }

    pub fn set_target(self: *Camera, target: rl.Vector3, forward: rl.Vector3) void {
        if (self.mode != .first_person) return;
        //self.cam.position = target.add(.{ .x = 10, .y = 10, .z = 10 });
        self.cam.target = target;

        const desired_position = rl.Vector3{
            .x = target.x - forward.x * self.distance,
            .y = target.y + self.height,
            .z = target.z - forward.z * self.distance,
        };

        self.cam.position = self.cam.position.lerp(desired_position, 8.0 * rl.getFrameTime());
    }

    pub fn update(self: *Camera, _: f32) void {
        if (rl.isKeyPressed(.f)) {
            self.mode = .free;
        }

        self.cam.update(self.mode);
    }

    pub fn forward_normalized(self: *Camera) rl.Vector3 {
        return self.cam.target.normalize();
    }

    pub fn right(self: *Camera) rl.Vector3 {
        const forw = self.forward_normalized();
        return .{ .x = forw.z, .y = 0, .z = forw.x };
    }
};

const CameraOptions = struct {
    x: f32 = 10,
    y: f32 = 10,
    z: f32 = 10,
};
