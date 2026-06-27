const std = @import("std");
const rl = @import("raylib");
const rg = @import("raygui");
const ViewInterface = @import("editor.zig").ViewInterface;

pub const Viewer = struct {
    allocator: std.mem.Allocator,
    pos: rl.Rectangle,
    title: [:0]const u8,
    visible: bool = true,
    camera: rl.Camera,
    render_target: rl.RenderTexture,
    attachments: std.ArrayList(Attachment),
    model: *rl.Model,
    context: RenderContext,

    pub fn create(allocator: std.mem.Allocator, x: f32, y: f32, model: *rl.Model, title: [:0]const u8) !ViewInterface {
        const self = try allocator.create(Viewer);
        const model_viewer_cam = rl.Camera3D{
            .position = rl.Vector3.init(0.0, 5.0, 10.0), // Adjust based on your target_size
            .target = rl.Vector3.init(0.0, 0.0, 0.0),
            .up = rl.Vector3.init(0.0, 1.0, 0.0),
            .fovy = 45.0,
            .projection = .perspective,
        };
        const render_target = try rl.loadRenderTexture(396, 374);

        self.* = .{
            .allocator = allocator,
            .model = model,
            .render_target = render_target,
            .camera = model_viewer_cam,
            .attachments = .empty,
            .title = title,
            .pos = .{
                .x = x,
                .y = y,
                .width = 100,
                .height = 100,
            },
            .context = .{ .model = model },
        };

        return .{
            .ptr = self,
            .deinit_fn = deinit,
            .update_fn = update,
            .render_fn = render,
            .render_gui_fn = render_gui,
        };
    }

    pub fn deinit(ptr: *anyopaque) void {
        const self: *Viewer = @ptrCast(@alignCast(ptr));

        for (self.attachments.items) |attachment| {
            attachment.deinit(attachment.ptr);
        }

        self.attachments.deinit(self.allocator);
    }

    pub fn add_attachment(self: *Viewer, attachment: Attachment) !void {
        try self.attachments.append(self.allocator, attachment);

        attachment.init(attachment.ptr, self.context);
    }

    pub fn update(ptr: *anyopaque) void {
        const self: *Viewer = @ptrCast(@alignCast(ptr));

        for (self.attachments.items) |attachment| {
            attachment.update(attachment.ptr);
        }
    }

    pub fn render(ptr: *anyopaque) void {
        const self: *Viewer = @ptrCast(@alignCast(ptr));

        const xpos = self.pos.x;
        const ypos = self.pos.y;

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
            .y = (size_y * scale) / 2.0,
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

        for (self.attachments.items) |attachment| {
            attachment.render(attachment.ptr, .{ .model = self.model }); // create context
        }

        rl.drawGrid(10, 1.0);
        rl.endMode3D();
        rl.endTextureMode();
    }

    pub fn render_gui(ptr: *anyopaque) void {
        const self: *Viewer = @ptrCast(@alignCast(ptr));

        // check code duplication
        const xpos = self.pos.x;
        const ypos = self.pos.y;

        const panel_rect = rl.Rectangle{ .x = xpos, .y = ypos, .width = 400, .height = 400 };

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

        _ = rg.groupBox(panel_rect, self.title);

        for (self.attachments.items) |attachment| {
            attachment.render_gui(attachment.ptr, .{ .posx = xpos, .posy = ypos });
        }
    }
};

const RenderContext = struct { model: *rl.Model };
const RenderGuiContext = struct {
    posx: f32,
    posy: f32,
};

const Attachment = struct {
    ptr: *anyopaque,
    pos: rl.Rectangle,
    update: *const fn (*anyopaque) void,
    render: *const fn (*anyopaque, RenderContext) void,
    render_gui: *const fn (*anyopaque, RenderGuiContext) void,
    init: *const fn (*anyopaque, RenderContext) void,
    deinit: *const fn (*anyopaque) void,
};

pub const AnimationAttachment = struct {
    allocator: std.mem.Allocator,
    pos: rl.Rectangle,
    animation_list: []rl.ModelAnimation,
    animation_list_joined_str: [:0]const u8,
    curr_anim_idx: i32 = 0,
    anim_frame_counter: f32 = 2,
    anim_speed: f32 = 60,

    pub fn create(allocator: std.mem.Allocator, x: f32, y: f32, animation_list: []rl.ModelAnimation) !Attachment {
        const self = try allocator.create(AnimationAttachment);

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

        self.* = .{
            .allocator = allocator,
            .animation_list = animation_list,
            .animation_list_joined_str = raygui_string,
            .pos = .{
                .x = x,
                .y = y,
                .width = width,
                .height = height,
            },
        };

        return .{
            .ptr = self,
            .pos = .{ .x = x, .y = y, .width = width, .height = height },
            .init = init_impl,
            .deinit = deinit_impl,
            .update = update_impl,
            .render = render_impl,
            .render_gui = render_gui_impl,
        };
    }

    pub fn init_impl(_: *anyopaque, _: RenderContext) void {}

    pub fn deinit_impl(ptr: *anyopaque) void {
        var self: *AnimationAttachment = @ptrCast(@alignCast(ptr));
        self.allocator.free(self.animation_list_joined_str);
    }

    pub fn update_impl(ptr: *anyopaque) void {
        var self: *AnimationAttachment = @ptrCast(@alignCast(ptr));

        self.anim_frame_counter += self.anim_speed * rl.getFrameTime();

        const curr_anim = self.animation_list[@intCast(self.curr_anim_idx)];

        if (self.anim_frame_counter > @as(f32, @floatFromInt(curr_anim.keyframeCount))) {
            self.anim_frame_counter = 0;
        }
    }

    pub fn render_impl(ptr: *anyopaque, context: RenderContext) void {
        const self: *AnimationAttachment = @ptrCast(@alignCast(ptr));

        const curr_anim = self.animation_list[@intCast(self.curr_anim_idx)];
        rl.updateModelAnimation(context.model.*, curr_anim, self.anim_frame_counter);
    }

    pub fn render_gui_impl(ptr: *anyopaque, context: RenderGuiContext) void {
        var self: *AnimationAttachment = @ptrCast(@alignCast(ptr));

        var xpos = context.posx;
        var ypos = context.posy;

        xpos += 5;
        ypos += 10;
        _ = rg.label(.{ .x = xpos, .y = ypos, .height = 10, .width = 150 }, "Animation List");

        xpos += 0;
        ypos += 10;
        const cbx: rl.Rectangle = .{ .x = xpos, .y = ypos, .width = 200, .height = 50 };
        _ = rg.comboBox(cbx, self.animation_list_joined_str, &self.curr_anim_idx);
    }
};

pub const ShaderAttachment = struct {
    shader: rl.Shader = undefined,
    color_loc: i32 = 0,
    color: rl.Color = .red,
    normalized_col: rl.Vector4 = .one(),

    pub fn create(allocator: std.mem.Allocator, shader: rl.Shader) !Attachment {
        const self = try allocator.create(ShaderAttachment);

        self.* = .{
            .shader = shader,
            .color_loc = rl.getShaderLocation(self.shader, "objectColor"),
        };

        return .{
            .ptr = self,
            .pos = .{ .height = 0, .width = 0, .x = 0, .y = 0 },
            .init = init_impl,
            .update = update_impl,
            .deinit = deinit_impl,
            .render = render_impl,
            .render_gui = render_gui_impl,
        };
    }

    pub fn init_impl(ptr: *anyopaque, context: RenderContext) void {
        const self: *ShaderAttachment = @ptrCast(@alignCast(ptr));
        context.model.materials[0].shader = self.shader;
    }

    pub fn deinit_impl(ptr: *anyopaque) void {
        const self: *ShaderAttachment = @ptrCast(@alignCast(ptr));
        rl.unloadShader(self.shader);
    }

    pub fn update_impl(ptr: *anyopaque) void {
        const self: *ShaderAttachment = @ptrCast(@alignCast(ptr));

        const time: f32 = @floatCast(rl.getTime());

        self.normalized_col = self.color.normalize();
        self.normalized_col.x = 0.5 + 0.5 * @sin(time);
    }

    pub fn render_impl(ptr: *anyopaque, _: RenderContext) void {
        const self: *ShaderAttachment = @ptrCast(@alignCast(ptr));

        rl.setShaderValue(
            self.shader,
            self.color_loc,
            &self.normalized_col,
            rl.ShaderUniformDataType.vec4,
        );
    }

    pub fn render_gui_impl(ptr: *anyopaque, context: RenderGuiContext) void {
        const self: *ShaderAttachment = @ptrCast(@alignCast(ptr));
        const xpos = context.posx;
        const ypos = context.posy;

        _ = rg.colorPicker(.{ .x = xpos, .y = ypos, .width = 100, .height = 40 }, "Shader Color", &self.color);
    }
};
