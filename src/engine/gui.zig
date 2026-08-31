const std = @import("std");
const rl = @import("raylib");
const rg = @import("raygui");
const common = @import("common.zig");
const Rectangle = common.Rectangle;

pub const Gui = struct {
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator) Gui {
        return .{ .allocator = allocator };
    }

    pub fn draw_label(self: *Gui, rect: Rectangle, text: []const u8) i32 {
        const label_text = self.allocator.dupeZ(u8, text) catch "ERR";
        return rg.label(rect.to_rl(), label_text);
    }

    pub fn draw_groupbox(self: *Gui, rect: Rectangle, text: []const u8) i32 {
        const label_text = self.allocator.dupeZ(u8, text) catch "ERR";
        return rg.groupBox(rect.to_rl(), label_text);
    }

    pub fn draw_float_box(self: *Gui, rect: Rectangle, value: *f32) i32 {
        const value_text = std.fmt.allocPrintSentinel(
            self.allocator,
            "{d:.2}",
            .{value.*},
            0,
        ) catch return 0;
        return rg.valueBoxFloat(rect.to_rl(), &.{}, value_text, value, true);
    }

    fn to_c_str(buf: []u8, text: []const u8) [:0]const u8 {
        return std.fmt.bufPrintZ(buf, "{s}", .{text}) catch "ERR";
    }
};

pub fn draw_text(text: [:0]const u8, x: f32, y: f32) void {
    _ = rg.label(.init(x, y, 150, 10), text);
}
