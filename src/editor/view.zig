const std = @import("std");
const rl = @import("raylib");
const kignis_engine = @import("engine");

const Engine = kignis_engine.Engine;
const World = kignis_engine.World;
const Entity = kignis_engine.Entity;
const ComponentId = kignis_engine.ComponentId;
const Camera = kignis_engine.Camera;
const Archetype = kignis_engine.Archetype;
const Query = kignis_engine.Query;
const Transform = kignis_engine.Transform;
const StaticRenderable = kignis_engine.StaticRenderable;
const AnimatedRenderable = kignis_engine.AnimatedRenderable;
const Vector3 = kignis_engine.Vector3;

const deg_to_rad = std.math.pi / 180.0;

pub fn component_of(world: *World, entity: Entity, comp_id: ComponentId, comptime T: type) ?*T {
    const loc = world.entity_locations.get(entity) orelse return null;
    if (loc.archetype_idx >= world.archetypes.items.len) return null;

    const arch = &world.archetypes.items[loc.archetype_idx];
    const column = arch.columns.getPtr(comp_id) orelse return null;
    if (loc.row_id >= column.count) return null;

    return column.get(T, loc.row_id);
}

pub const OrbitCamera = struct {
    target: Vector3 = .zero(),
    yaw: f32 = 0.9,
    pitch: f32 = 0.6,
    distance: f32 = 20,

    const min_pitch = -1.5;
    const max_pitch = 1.5;
    const min_distance = 1.0;
    const max_distance = 500.0;

    pub fn handle_input(self: *OrbitCamera, active: bool) void {
        const wheel = rl.getMouseWheelMove();
        if (active and wheel != 0) {
            self.distance = std.math.clamp(self.distance * (1.0 - wheel * 0.1), min_distance, max_distance);
        }

        const delta = rl.getMouseDelta();

        if (active and rl.isMouseButtonDown(.right)) {
            self.yaw -= delta.x * 0.005;
            self.pitch = std.math.clamp(self.pitch + delta.y * 0.005, min_pitch, max_pitch);
        }

        if (active and rl.isMouseButtonDown(.middle)) {
            const pan_speed = self.distance * 0.001;
            const right = self.right_axis();
            const up = self.up_axis();

            self.target = self.target
                .add(right.mult(-delta.x * pan_speed))
                .add(up.mult(delta.y * pan_speed));
        }
    }

    pub fn focus(self: *OrbitCamera, center: Vector3, radius: f32) void {
        self.target = center;
        self.distance = std.math.clamp(radius * 3.0, min_distance, max_distance);
    }

    pub fn apply(self: *const OrbitCamera, camera: *Camera) void {
        camera.set_pos(self.position());
        camera.look_at(self.target);
    }

    pub fn position(self: *const OrbitCamera) Vector3 {
        const cos_pitch = @cos(self.pitch);

        return .init(
            self.target.x + self.distance * cos_pitch * @sin(self.yaw),
            self.target.y + self.distance * @sin(self.pitch),
            self.target.z + self.distance * cos_pitch * @cos(self.yaw),
        );
    }

    fn right_axis(self: *const OrbitCamera) Vector3 {
        return .init(@cos(self.yaw), 0, -@sin(self.yaw));
    }

    fn up_axis(self: *const OrbitCamera) Vector3 {
        const sin_pitch = @sin(self.pitch);

        return Vector3.init(
            -sin_pitch * @sin(self.yaw),
            @cos(self.pitch),
            -sin_pitch * @cos(self.yaw),
        ).normalized();
    }
};

pub fn model_matrix(transform: *const Transform) rl.Matrix {
    const rotation = rl.math.matrixRotateXYZ(.init(
        transform.rotation.x * deg_to_rad,
        transform.rotation.y * deg_to_rad,
        transform.rotation.z * deg_to_rad,
    ));
    const scale = rl.math.matrixScale(transform.scale.x, transform.scale.y, transform.scale.z);

    return rl.math.matrixMultiply(scale, rotation);
}

pub fn render_scene(engine: *Engine, selected: ?Entity) !void {
    try render_static(engine, selected);
    try render_animated(engine, selected);
}

fn render_static(engine: *Engine, selected: ?Entity) !void {
    const comp_tr = try engine.world.get_or_register_comp(Transform);
    const comp_renderable = try engine.world.get_or_register_comp(StaticRenderable);
    const mask = Archetype.mask_of(&.{ comp_tr, comp_renderable });

    var query: Query.QueryIterator = .init(&engine.world, mask);

    while (query.next()) |res| {
        const transform = res.get_const(comp_tr, Transform);
        const renderable = res.get_const(comp_renderable, StaticRenderable);

        if (!renderable.visible) continue;

        const asset = engine.asset_manager.get_model(renderable.model) catch continue;

        var model = asset.model;
        model.transform = model_matrix(transform);

        rl.drawModel(
            model,
            .init(transform.position.x, transform.position.y, transform.position.z),
            1.0,
            renderable.tint.to_rl(),
        );

        const entity = res.archetype.entities.items[res.row_idx];
        if (selected != null and selected.? == entity) {
            draw_selection_box(asset.model, transform);
        }
    }
}

fn render_animated(engine: *Engine, selected: ?Entity) !void {
    const comp_tr = try engine.world.get_or_register_comp(Transform);
    const comp_renderable = try engine.world.get_or_register_comp(AnimatedRenderable);
    const mask = Archetype.mask_of(&.{ comp_tr, comp_renderable });

    var query: Query.QueryIterator = .init(&engine.world, mask);
    const delta = engine.get_frame_time();

    while (query.next()) |res| {
        const transform = res.get_const(comp_tr, Transform);
        const renderable = res.get(comp_renderable, AnimatedRenderable);

        const asset = engine.asset_manager.get_model(renderable.model) catch continue;
        const animations = engine.asset_manager.get_animation(renderable.animation) catch continue;
        if (animations.len == 0) continue;

        if (renderable.anim_idx >= animations.len) renderable.anim_idx = 0;
        const animation = animations[renderable.anim_idx];

        renderable.anim_frame += renderable.anim_speed * delta;
        if (renderable.anim_frame > @as(f32, @floatFromInt(animation.keyframeCount))) {
            renderable.anim_frame = 0;
        }

        rl.updateModelAnimation(asset.model, animation, renderable.anim_frame);

        var model = asset.model;
        model.transform = model_matrix(transform);

        rl.drawModel(
            model,
            .init(transform.position.x, transform.position.y, transform.position.z),
            1.0,
            .white,
        );

        const entity = res.archetype.entities.items[res.row_idx];
        if (selected != null and selected.? == entity) {
            draw_selection_box(asset.model, transform);
        }
    }
}

pub fn draw_selection_box(model: rl.Model, transform: *const Transform) void {
    const local = rl.getModelBoundingBox(model);

    const box: rl.BoundingBox = .{
        .min = .init(
            transform.position.x + local.min.x * transform.scale.x,
            transform.position.y + local.min.y * transform.scale.y,
            transform.position.z + local.min.z * transform.scale.z,
        ),
        .max = .init(
            transform.position.x + local.max.x * transform.scale.x,
            transform.position.y + local.max.y * transform.scale.y,
            transform.position.z + local.max.z * transform.scale.z,
        ),
    };

    rl.drawBoundingBox(box, .green);
}
