const std = @import("std");
const rl = @import("raylib");
const rg = @import("raygui");
const kignis_engine = @import("engine");
const ViewerInterface = @import("editor.zig").ViewerInterface;
const AssetManager = kignis_engine.AssetManager;
const asset_handle = kignis_engine.Handles;

pub const ModelAnimationViewer = struct {
    allocator: std.mem.Allocator,
    screen_rect: rl.Rectangle,
    title: [:0]const u8,
    visible: bool = true,
    asset_manager: *AssetManager,
    model: asset_handle.ModelHandle,
    animation: asset_handle.AnimHandle,
    attachments: std.ArrayList(Attachment),

    pub fn create(props: ViewerProps, asset_manager: *AssetManager, model: asset_handle.ModelHandle, animation: asset_handle.AnimHandle) !ViewerInterface {
        const self = try props.allocator.create(ModelAnimationViewer);
        self.* = .{
            .allocator = props.allocator,
            .attachments = .empty,
            .title = props.title,
            .screen_rect = .{
                .x = props.x,
                .y = props.y,
                .width = props.width,
                .height = props.height,
            },
            .asset_manager = asset_manager,
            .model = model,
            .animation = animation,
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
        const self: *ModelAnimationViewer = @ptrCast(@alignCast(ptr));

        for (self.attachments.items) |attachment| {
            attachment.deinit(attachment.ptr);
        }

        self.attachments.deinit(self.allocator);
    }

    pub fn add_attachment(self: *ModelAnimationViewer, attachment: Attachment) !void {
        try self.attachments.append(self.allocator, attachment);

        attachment.init(attachment.ptr);
    }

    pub fn update(ptr: *anyopaque) void {
        const self: *ModelAnimationViewer = @ptrCast(@alignCast(ptr));

        for (self.attachments.items) |attachment| {
            attachment.update(attachment.ptr);
        }
    }

    pub fn render(ptr: *anyopaque) void {
        const self: *ModelAnimationViewer = @ptrCast(@alignCast(ptr));
        // TODO: check
        const model_asset = self.asset_manager.get_model(self.model) catch return;
        const animations = self.asset_manager.get_animation(self.animation) catch return;
        rl.updateModelAnimation(model_asset.model, animations[0], 1);

        rl.drawModel(
            model_asset.model,
            rl.Vector3.zero(),
            1.0,
            .white,
        );

        for (self.attachments.items) |attachment| {
            attachment.render(attachment.ptr);
        }
    }

    pub fn render_gui(ptr: *anyopaque) void {
        const self: *ModelAnimationViewer = @ptrCast(@alignCast(ptr));

        _ = rg.groupBox(self.screen_rect, self.title);

        for (self.attachments.items) |attachment| {
            attachment.render_gui(attachment.ptr, .{ .posx = self.screen_rect.x, .posy = self.screen_rect.y });
        }
    }
};

const ViewerProps = struct {
    allocator: std.mem.Allocator,
    x: f32 = 0,
    y: f32 = 0,
    width: f32 = 100,
    height: f32 = 100,
    title: [:0]const u8 = "Viewer",
};

const RenderGuiContext = struct {
    posx: f32,
    posy: f32,
};

const Attachment = struct {
    ptr: *anyopaque,
    pos: rl.Rectangle,
    update: *const fn (*anyopaque) void,
    render: *const fn (*anyopaque) void,
    render_gui: *const fn (*anyopaque, RenderGuiContext) void,
    init: *const fn (*anyopaque) void,
    deinit: *const fn (*anyopaque) void,
};

pub const AnimationAttachment = struct {
    allocator: std.mem.Allocator,
    pos: rl.Rectangle,
    animation: asset_handle.AnimHandle,
    asset_manager: *AssetManager,
    animation_list_joined_str: [:0]const u8,
    curr_anim_idx: i32 = 0,
    anim_frame_counter: f32 = 2,
    anim_speed: f32 = 60,

    pub fn create(allocator: std.mem.Allocator, x: f32, y: f32, animation: asset_handle.AnimHandle, asset_manager: *AssetManager) !Attachment {
        const self = try allocator.create(AnimationAttachment);

        const animations = try asset_manager.get_animation(animation);

        const height: f32 = @floatFromInt(10 * animations.len);
        const width: f32 = 100;

        var names_slice = try allocator.alloc([]const u8, animations.len);
        defer allocator.free(names_slice);

        for (animations, 0..) |*item, i| {
            const raw_name = item.name[0..];

            const len = std.mem.indexOfScalar(u8, raw_name, 0) orelse raw_name.len;

            names_slice[i] = raw_name[0..len];
        }

        const raygui_string = try std.mem.joinZ(allocator, ";", names_slice);

        self.* = .{
            .allocator = allocator,
            .animation = animation,
            .asset_manager = asset_manager,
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

    pub fn init_impl(_: *anyopaque) void {}

    pub fn deinit_impl(ptr: *anyopaque) void {
        var self: *AnimationAttachment = @ptrCast(@alignCast(ptr));
        self.allocator.free(self.animation_list_joined_str);
    }

    pub fn update_impl(ptr: *anyopaque) void {
        var self: *AnimationAttachment = @ptrCast(@alignCast(ptr));

        self.anim_frame_counter += self.anim_speed * rl.getFrameTime();

        const animations = self.asset_manager.get_animation(self.animation) catch return;
        const curr_anim = animations[@intCast(self.curr_anim_idx)];

        if (self.anim_frame_counter > @as(f32, @floatFromInt(curr_anim.keyframeCount))) {
            self.anim_frame_counter = 0;
        }
    }

    pub fn render_impl(_: *anyopaque) void {}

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

    pub fn init_impl(ptr: *anyopaque) void {
        const self: *ShaderAttachment = @ptrCast(@alignCast(ptr));
        self.model.materials[0].shader = self.shader;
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

    pub fn render_impl(ptr: *anyopaque) void {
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
