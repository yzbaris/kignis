const std = @import("std");
const rl = @import("raylib");
const ChracterAssets = @import("assets/assets.zig").CharacterAssets;
const Animations = @import("animations.zig");
const Animator = Animations.Animator;
const AnimationLibrary = Animations.AnimationLibrary;

const Camera = @import("camera.zig").Camera;

pub const Player = struct {
    pos: rl.Vector3,
    model: *rl.Model,
    animator: Animator,
    forward: rl.Vector3,
    yaw: f32 = 0.0,
    velocity: rl.Vector3 = rl.Vector3.zero(),
    camera: *Camera,
    speed: f32 = 8.0,
    _last_update: f32 = 0,

    pub fn init(pos: rl.Vector3, model: *rl.Model, animation_library: *AnimationLibrary, camera: *Camera) Player {
        return .{ .pos = pos, .model = model, .animator = .init(animation_library, model), .camera = camera, .forward = .{ .x = 1, .y = 0, .z = 0 } };
    }

    pub fn update(self: *Player, dt: f32) void {
        self.handle_movement(dt);

        self.animator.update(dt);

        // self._last_update += dt;

        // if (self._last_update > 1.0) {
        // self._last_update = 0;
        // self.move_dir(.{ .x = 1, .y = 0, .z = 1 });
        // }
    }

    pub fn draw(self: *Player) void {
        // rl.drawModel(self.assets.model, self.pos, 1.0, .white);
        rl.drawModelEx(
            self.model.*,
            self.pos,
            rl.Vector3{ .x = 0, .y = 1, .z = 0 },
            std.math.radiansToDegrees(self.yaw),
            rl.Vector3{ .x = 1, .y = 1, .z = 1 },
            .white,
        );
    }

    pub fn get_forward(self: *Player) rl.Vector3 {
        return rl.Vector3{
            .x = @sin(self.yaw),
            .y = 0,
            .z = @cos(self.yaw),
        };
    }

    pub fn handle_movement(self: *Player, dt: f32) void {
        const acceleration: f32 = 20.0;
        const friction: f32 = 25.0;
        const rotation_speed: f32 = 10.0;
        const cam = self.camera;

        var input = rl.Vector3.zero();

        if (rl.isKeyDown(.w)) input.z += 1;
        if (rl.isKeyDown(.s)) input.z -= 1;
        if (rl.isKeyDown(.a)) input.x += 1;
        if (rl.isKeyDown(.d)) input.x -= 1;

        if (input.x != 0 or input.z != 0) {
            input = input.normalize();

            const camera_forward = cam.forward_normalized();
            const camera_right = cam.right();

            var move_dir = camera_forward.scale(input.z).add(camera_right.scale(input.x));
            move_dir = move_dir.normalize();

            const target_velocity = move_dir.scale(self.speed);

            self.velocity.x = approach(self.velocity.x, target_velocity.x, acceleration * dt);
            self.velocity.z = approach(self.velocity.z, target_velocity.z, acceleration * dt);
        } else {
            self.velocity.x = approach(self.velocity.x, 0, friction * dt);
            self.velocity.z = approach(self.velocity.z, 0, friction * dt);
        }

        self.pos = self.pos.add(self.velocity.scale(dt));

        if (self.velocity.x != 0 or self.velocity.z != 0) {
            const target_yaw = std.math.atan2(self.velocity.x, self.velocity.z);
            self.yaw = rl.math.lerp(self.yaw, target_yaw, rotation_speed * dt);
        }

        const err = self.animator.state_machine.set_param("speed", .{ .float = self.speed });
        if (@TypeOf(err) != void) {
            std.debug.print("speed {}\n", .{self.speed});
        }
    }

    fn approach(current: f32, target: f32, amount: f32) f32 {
        if (current < target) {
            return @min(current + amount, target);
        } else {
            return @max(current - amount, target);
        }
    }
};
