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

        return .{ .model = model, .animation_list = animation_list, .pos = .{ .x = x, .y = y, .width = width, .height = height }, .animation_list_joined_str = raygui_string };
    }

    pub fn deinit(self: *ModelViewer, allocator: std.mem.Allocator) void {
        defer allocator.free(self.animation_list_joined_str);
    }

    pub fn render(self: *ModelViewer) void {
        rl.drawModelEx(self.model.*, .{ .x = 0, .y = 0, .z = 0 }, .zero(), 0, .one(), .white);

        const curr_anim = self.animation_list[@intCast(self.curr_anim_idx)];
        rl.updateModelAnimation(self.model.*, curr_anim, self.anim_frame_counter);
        self.anim_frame_counter += 1;

        if (@as(f32, @floatFromInt(curr_anim.keyframeCount)) > self.anim_frame_counter) {
            self.anim_frame_counter = 0;
        }
    }

    pub fn render_gui(self: *ModelViewer) void {
        var xpos = self.pos.x;
        var ypos = self.pos.y;

        xpos += 10;
        ypos += 20;

        const box = rl.getModelBoundingBox(self.model.*);
        const model_size = rl.Vector3{
            .x = box.max.x - box.min.x,
            .y = box.max.y - box.min.y,
            .z = box.max.z - box.min.z,
        };

        ypos += model_size.y + 10;

        rg.setStyle(.combobox, .{ .default = .text_size }, 30);
        rg.setStyle(.combobox, .{ .comboBox = .combo_button_spacing }, 10);
        rg.setStyle(.combobox, .{ .comboBox = .combo_button_width }, 40);
        rg.setStyle(.combobox, .{ .default = .text_wrap_mode }, 0);

        const cbx: rl.Rectangle = .{ .x = 10, .y = 10, .width = 300, .height = 300 };
        _ = rg.comboBox(cbx, self.animation_list_joined_str, &self.curr_anim_idx);
    }
};
