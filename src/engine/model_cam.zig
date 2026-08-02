const rl = @import("raylib");

pub const ModelCam = struct {
    camera: rl.Camera,
    render_target: rl.RenderTexture,
    model: *rl.Model,
    center: rl.Vector3,
    draw_pos: rl.Vector3,
    scale: f32,

    pub fn create(props: ModelCamProps) ModelCam {
        //rl.Vector3.init(0.0, 5.0, 10.0), // Adjust based on your target_size
        const model_viewer_cam = rl.Camera3D{
            .position = props.position,
            .target = props.target,
            .up = props.up,
            .fovy = 45.0,
            .projection = .perspective,
        };
        const render_target = try rl.loadRenderTexture(props.texture_width, props.texture_height);

        return .{
            .camera = model_viewer_cam,
            .render_target = render_target,
            .model = props.model,
        };
    }

    pub fn update(ptr: *anyopaque) void {
        const self: *ModelCam = @ptrCast(@alignCast(ptr));

        const bbox = rl.getModelBoundingBox(self.model.*);
        const size_x = bbox.max.x - bbox.min.x;
        const size_y = bbox.max.y - bbox.min.y;
        const size_z = bbox.max.z - bbox.min.z;

        const max_dim = @max(size_x, @max(size_y, size_z));
        const target_size = 5.0;

        self.scale = target_size / max_dim;

        self.camera.target = rl.Vector3{
            .x = 0.0,
            .y = (size_y * self.scale) / 2.0,
            .z = 0.0,
        };

        self.draw_pos = rl.Vector3{
            .x = -self.center.x * self.scale,
            .y = -bbox.min.y * self.scale,
            .z = -self.center.z * self.scale,
        };

        self.center = rl.Vector3{
            .x = bbox.min.x + (size_x / 2.0),
            .y = bbox.min.y + (size_y / 2.0),
            .z = bbox.min.z + (size_z / 2.0),
        };
    }

    pub fn render(ptr: *anyopaque) void {
        const self: *ModelCam = @ptrCast(@alignCast(ptr));

        rl.beginTextureMode(self.render_target);
        rl.clearBackground(rl.Color.dark_gray);

        rl.beginMode3D(self.camera);

        rl.drawModel(self.model.*, self.draw_pos, self.scale, rl.Color.white);

        for (self.attachments.items) |attachment| {
            attachment.render(attachment.ptr, .{ .model = self.model }); // create context
        }

        rl.drawGrid(10, 1.0);
        rl.endMode3D();
        rl.endTextureMode();

        // const screen_view_rect = rl.Rectangle{
        //     .x = panel_rect.x + 2,
        //     .y = panel_rect.y + 24,
        //     .width = @as(f32, @floatFromInt(self.render_target.texture.width)),
        //     .height = @as(f32, @floatFromInt(self.render_target.texture.height)),
        // };
        //
        // if (rl.checkCollisionPointRec(rl.getMousePosition(), screen_view_rect)) {
        //     const wheel = rl.getMouseWheelMove();
        //
        //     if (wheel != 0.0) {
        //         rl.updateCameraPro(&self.camera, rl.Vector3{ .x = 0, .y = 0, .z = 0 }, // No panning
        //             rl.Vector3{ .x = 0, .y = 0, .z = 0 }, // No rotation
        //             wheel * 2.0 // Zoom amount
        //         );
        //     }
        // }
    }
};

pub const ModelCamProps = struct {
    position: rl.Vector3 = .zero(),
    target: rl.Vector3 = .zero(),
    up: rl.Vector3 = .init(0.0, 1.0, 0.0),
    fovy: f32 = 45.0,
    texture_width: i32,
    texture_height: i32,
    model: *rl.Model,
};
