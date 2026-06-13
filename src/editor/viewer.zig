// List animations
// Show character with animating
const std = @import("std");
const rl = @import("raylib");
const rg = @import("raygui");

pub const ModelViewer = struct {
    pos: rl.Rectangle,
    model: *rl.Model,
    animation_list: []rl.ModelAnimation,
    animation_list_joined_str: [:0]const u8,
    curr_anim_idx: i32 = 0,
    anim_frame_counter: f32 = 2,
    visible: bool = true,
    camera: rl.Camera,
    render_target: rl.RenderTexture,

    pub fn init(allocator: std.mem.Allocator, x: f32, y: f32, model: *rl.Model, animation_list: []rl.ModelAnimation) !ModelViewer {
        const height: f32 = @floatFromInt(10 * animation_list.len);
        const width: f32 = 100;

        var names_slice = try allocator.alloc([]const u8, animation_list.len);
        defer allocator.free(names_slice);

        for (animation_list, 0..) |*item, i| {
            const raw_name = item.name[0..];

            const len = std.mem.indexOfScalar(u8, raw_name, 0) orelse raw_name.len;

            names_slice[i] = raw_name[0..len];
        }

        const raygui_string = try std.mem.joinZ(allocator, ";", names_slice);

        const model_viewer_cam = rl.Camera3D{
            .position = rl.Vector3.init(0.0, 5.0, 10.0), // Adjust based on your target_size
            .target = rl.Vector3.init(0.0, 0.0, 0.0),
            .up = rl.Vector3.init(0.0, 1.0, 0.0),
            .fovy = 45.0,
            .projection = .perspective,
        };

        const render_target = try rl.loadRenderTexture(396, 374);

        return .{
            .model = model,
            .animation_list = animation_list,
            .animation_list_joined_str = raygui_string,
            .camera = model_viewer_cam,
            .render_target = render_target,
            .pos = .{ .x = x, .y = y, .width = width, .height = height },
        };
    }

    pub fn deinit(self: *ModelViewer, allocator: std.mem.Allocator) void {
        defer allocator.free(self.animation_list_joined_str);
    }

    pub fn update(self: *ModelViewer) void {
        if (!self.visible) return;

        self.anim_frame_counter += 1;

        const curr_anim = self.animation_list[@intCast(self.curr_anim_idx)];
        std.log.debug("Anim: {} {}", .{ self.anim_frame_counter, @as(f32, @floatFromInt(curr_anim.keyframeCount)) });
        if (self.anim_frame_counter > @as(f32, @floatFromInt(curr_anim.keyframeCount))) {
            self.anim_frame_counter = 0;
        }
    }

    pub fn render_gui(self: *ModelViewer) void {
        if (!self.visible) return;

        var xpos = self.pos.x;
        var ypos = self.pos.y;

        const panel_rect = rl.Rectangle{ .x = xpos, .y = ypos, .width = 400, .height = 400 };

        const bbox = rl.getModelBoundingBox(self.model.*);
        const size_x = bbox.max.x - bbox.min.x;
        const size_y = bbox.max.y - bbox.min.y;
        const size_z = bbox.max.z - bbox.min.z;

        const max_dim = @max(size_x, @max(size_y, size_z));
        const target_size = 5.0;
        const scale = target_size / max_dim;

        const center = rl.Vector3{
            .x = bbox.min.x + (size_x / 2.0),
            .y = bbox.min.y + (size_y / 2.0),
            .z = bbox.min.z + (size_z / 2.0),
        };

        self.camera.target = rl.Vector3{
            .x = 0.0,
            .y = (size_y * scale) / 2.0, // Look halfway up the model
            .z = 0.0,
        };
        const screen_view_rect = rl.Rectangle{
            .x = panel_rect.x + 2,
            .y = panel_rect.y + 24,
            .width = @as(f32, @floatFromInt(self.render_target.texture.width)),
            .height = @as(f32, @floatFromInt(self.render_target.texture.height)),
        };

        if (rl.checkCollisionPointRec(rl.getMousePosition(), screen_view_rect)) {
            const wheel = rl.getMouseWheelMove();

            if (wheel != 0.0) {
                rl.updateCameraPro(&self.camera, rl.Vector3{ .x = 0, .y = 0, .z = 0 }, // No panning
                    rl.Vector3{ .x = 0, .y = 0, .z = 0 }, // No rotation
                    wheel * 2.0 // Zoom amount
                );
            }
        }

        rl.beginTextureMode(self.render_target);
        rl.clearBackground(rl.Color.dark_gray);

        rl.beginMode3D(self.camera);
        const draw_pos = rl.Vector3{
            .x = -center.x * scale,
            .y = -bbox.min.y * scale,
            .z = -center.z * scale,
        };

        rl.drawModel(self.model.*, draw_pos, scale, rl.Color.white);

        const curr_anim = self.animation_list[@intCast(self.curr_anim_idx)];
        rl.updateModelAnimation(self.model.*, curr_anim, self.anim_frame_counter);

        rl.drawGrid(10, 1.0);
        rl.endMode3D();
        rl.endTextureMode();

        _ = rg.groupBox(panel_rect, "Model Viewer");

        const draw_pos_2d = rl.Vector2{
            .x = panel_rect.x + 2,
            .y = panel_rect.y + 24,
        };

        const source_rect = rl.Rectangle{
            .x = 0,
            .y = 0,
            .width = @as(f32, @floatFromInt(self.render_target.texture.width)),
            .height = -@as(f32, @floatFromInt(self.render_target.texture.height)),
        };

        rl.drawTextureRec(self.render_target.texture, source_rect, draw_pos_2d, rl.Color.white);

        xpos += 5;
        ypos += 10;
        _ = rg.label(.{ .x = xpos, .y = ypos, .height = 10, .width = 150 }, "Animation List");

        xpos += 0;
        ypos += 10;
        const cbx: rl.Rectangle = .{ .x = xpos, .y = ypos, .width = 200, .height = 50 };
        _ = rg.comboBox(cbx, self.animation_list_joined_str, &self.curr_anim_idx);
    }
};
