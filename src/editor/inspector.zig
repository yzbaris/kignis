const std = @import("std");
const rl = @import("raylib");
const rg = @import("raygui");
const kignis_engine = @import("engine");

const Allocator = std.mem.Allocator;
const Vector3 = kignis_engine.Vector3;
const Color = kignis_engine.Color;

pub const row_height: f32 = 18;
pub const row_spacing: f32 = 3;

pub const Layout = struct {
    x: f32,
    y: f32,
    width: f32,
    indent: f32 = 0,

    pub fn row(self: *Layout) rl.Rectangle {
        const rect: rl.Rectangle = .{
            .x = self.x + self.indent,
            .y = self.y,
            .width = self.width - self.indent,
            .height = row_height,
        };
        self.y += row_height + row_spacing;

        return rect;
    }

    pub fn split(rect: rl.Rectangle, ratio: f32) struct { rl.Rectangle, rl.Rectangle } {
        const left_width = rect.width * ratio;

        return .{
            .{ .x = rect.x, .y = rect.y, .width = left_width - 2, .height = rect.height },
            .{ .x = rect.x + left_width, .y = rect.y, .width = rect.width - left_width, .height = rect.height },
        };
    }
};

pub const PickApply = struct {
    slot: usize,
    value: []const u8,
};

pub const Inspector = struct {
    pub const max_slots = 192;
    pub const text_capacity = 23;

    allocator: Allocator,
    edit_flags: [max_slots]bool = @splat(false),
    text_bufs: [max_slots][text_capacity:0]u8 = @splat(@splat(0)),
    int_slots: [max_slots]i32 = @splat(0),
    slot: usize = 0,
    pick_request: ?usize = null,
    pick_apply: ?PickApply = null,

    pub fn init(allocator: Allocator) Inspector {
        return .{ .allocator = allocator };
    }

    pub fn begin(self: *Inspector, allocator: Allocator) void {
        self.allocator = allocator;
        self.slot = 0;
    }

    fn take_slot(self: *Inspector) usize {
        const current = self.slot;
        if (current + 1 < max_slots) self.slot += 1;

        return current;
    }

    pub fn draw_component(self: *Inspector, comptime T: type, value: *T, layout: *Layout) bool {
        const before = value.*;

        layout.indent += 8;
        self.draw_struct_fields(T, value, layout);
        layout.indent -= 8;

        return !std.meta.eql(before, value.*);
    }

    fn draw_struct_fields(self: *Inspector, comptime T: type, value: *T, layout: *Layout) void {
        inline for (@typeInfo(T).@"struct".fields) |field| {
            self.draw_value(field.type, &@field(value, field.name), field.name, layout);
        }
    }

    fn draw_value(
        self: *Inspector,
        comptime T: type,
        value: *T,
        label: [:0]const u8,
        layout: *Layout,
    ) void {
        if (T == Vector3) return self.draw_vector3(value, label, layout);
        if (T == Color) return self.draw_color(value, label, layout);

        switch (@typeInfo(T)) {
            .float => self.draw_float_row(value, label, layout),
            .int => self.draw_int_row(T, value, label, layout),
            .bool => self.draw_bool_row(value, label, layout),
            .@"enum" => self.draw_enum_row(T, value, label, layout),
            .optional => |info| {
                if (value.* != null) self.draw_value(info.child, &value.*.?, label, layout);
            },
            .@"union" => self.draw_union(T, value, label, layout),
            .@"struct" => {
                _ = rg.label(layout.row(), label);
                layout.indent += 8;
                self.draw_struct_fields(T, value, layout);
                layout.indent -= 8;
            },
            .pointer => |info| {
                if (info.size == .slice and info.child == u8) self.draw_path_row(value, label, layout);
            },
            else => {},
        }
    }

    fn draw_float_row(self: *Inspector, value: *f32, label: [:0]const u8, layout: *Layout) void {
        const left, const right = Layout.split(layout.row(), 0.45);

        _ = rg.label(left, label);
        self.draw_float(right, value);
    }

    fn draw_float(self: *Inspector, rect: rl.Rectangle, value: *f32) void {
        const slot = self.take_slot();

        if (!self.edit_flags[slot]) {
            _ = std.fmt.bufPrintZ(&self.text_bufs[slot], "{d:.3}", .{value.*}) catch {};
        }

        if (rg.valueBoxFloat(rect, "", &self.text_bufs[slot], value, self.edit_flags[slot]) != 0) {
            self.edit_flags[slot] = !self.edit_flags[slot];
        }
    }

    fn draw_int_row(self: *Inspector, comptime T: type, value: *T, label: [:0]const u8, layout: *Layout) void {
        const left, const right = Layout.split(layout.row(), 0.45);

        _ = rg.label(left, label);
        self.draw_int(T, right, value);
    }

    fn draw_int(self: *Inspector, comptime T: type, rect: rl.Rectangle, value: *T) void {
        const slot = self.take_slot();

        const current = std.math.cast(i32, value.*) orelse {
            const text = std.fmt.allocPrintSentinel(self.allocator, "{d}", .{value.*}, 0) catch "";
            _ = rg.label(rect, text);
            return;
        };

        const was_editing = self.edit_flags[slot];
        if (!was_editing) self.int_slots[slot] = current;

        if (rg.valueBox(
            rect,
            "",
            &self.int_slots[slot],
            int_bound(T, .min),
            int_bound(T, .max),
            was_editing,
        ) != 0) {
            self.edit_flags[slot] = !was_editing;
        }

        if (was_editing or self.edit_flags[slot]) {
            if (std.math.cast(T, self.int_slots[slot])) |converted| value.* = converted;
        }
    }

    fn draw_bool_row(self: *Inspector, value: *bool, label: [:0]const u8, layout: *Layout) void {
        _ = self;
        const left, const right = Layout.split(layout.row(), 0.45);

        _ = rg.label(left, label);
        _ = rg.checkBox(.{ .x = right.x, .y = right.y, .width = row_height, .height = row_height }, "", value);
    }

    fn draw_path_row(self: *Inspector, value: *[]const u8, label: [:0]const u8, layout: *Layout) void {
        const slot = self.take_slot();

        if (self.pick_apply) |apply| {
            if (apply.slot == slot) {
                value.* = apply.value;
                self.pick_apply = null;
            }
        }

        _ = rg.label(layout.row(), label);

        const rect = layout.row();
        const browse_width: f32 = 24;

        const text = std.fmt.allocPrintSentinel(
            self.allocator,
            "{s}",
            .{tail_of(value.*, 30)},
            0,
        ) catch "";

        _ = rg.label(.{
            .x = rect.x + 8,
            .y = rect.y,
            .width = rect.width - browse_width - 10,
            .height = rect.height,
        }, text);

        const browse: rl.Rectangle = .{
            .x = rect.x + rect.width - browse_width,
            .y = rect.y,
            .width = browse_width,
            .height = rect.height,
        };

        if (rg.button(browse, "...")) self.pick_request = slot;
    }

    fn draw_enum_row(self: *Inspector, comptime T: type, value: *T, label: [:0]const u8, layout: *Layout) void {
        const left, const right = Layout.split(layout.row(), 0.45);

        _ = rg.label(left, label);

        if (self.draw_tag_selector(T, @intFromEnum(value.*), right)) |chosen| {
            value.* = @enumFromInt(chosen);
        }
    }

    fn draw_union(self: *Inspector, comptime T: type, value: *T, label: [:0]const u8, layout: *Layout) void {
        const info = @typeInfo(T).@"union";
        if (info.tag_type == null) return;

        const Tag = info.tag_type.?;
        const left, const right = Layout.split(layout.row(), 0.45);

        _ = rg.label(left, label);

        const current = @intFromEnum(std.meta.activeTag(value.*));

        if (self.draw_tag_selector(Tag, current, right)) |chosen| {
            switch_union_tag(T, value, @enumFromInt(chosen));
        }

        layout.indent += 8;
        switch (value.*) {
            inline else => |_, tag| {
                const Field = @FieldType(T, @tagName(tag));
                if (Field != void) {
                    self.draw_value(Field, &@field(value, @tagName(tag)), @tagName(tag), layout);
                }
            },
        }
        layout.indent -= 8;
    }

    fn draw_tag_selector(
        self: *Inspector,
        comptime Tag: type,
        current: anytype,
        rect: rl.Rectangle,
    ) ?i32 {
        const slot = self.take_slot();
        const names = comptime tag_names(Tag);

        if (!self.edit_flags[slot]) {
            self.int_slots[slot] = index_of_tag(Tag, @intCast(current));
        }

        const list = std.mem.joinZ(self.allocator, ";", &names) catch return null;

        if (rg.dropdownBox(rect, list, &self.int_slots[slot], self.edit_flags[slot]) != 0) {
            self.edit_flags[slot] = !self.edit_flags[slot];

            if (!self.edit_flags[slot]) {
                const fields = @typeInfo(Tag).@"enum".fields;
                const idx: usize = @intCast(std.math.clamp(self.int_slots[slot], 0, @as(i32, fields.len - 1)));

                inline for (fields, 0..) |field, i| {
                    if (i == idx and field.value != current) return @intCast(field.value);
                }
            }
        }

        return null;
    }

    fn draw_vector3(self: *Inspector, value: *Vector3, label: [:0]const u8, layout: *Layout) void {
        _ = rg.label(layout.row(), label);

        const rect = layout.row();
        const cell_width = (rect.width - 4) / 3;

        layout.indent += 8;
        inline for (.{ &value.x, &value.y, &value.z }, 0..) |component, i| {
            const offset: f32 = @floatFromInt(i);
            self.draw_float(.{
                .x = rect.x + offset * (cell_width + 2),
                .y = rect.y,
                .width = cell_width,
                .height = rect.height,
            }, component);
        }
        layout.indent -= 8;
    }

    fn draw_color(self: *Inspector, value: *Color, label: [:0]const u8, layout: *Layout) void {
        _ = rg.label(layout.row(), label);

        const rect = layout.row();
        const cell_width = (rect.width - 6) / 4;

        inline for (.{ &value.r, &value.g, &value.b, &value.a }, 0..) |channel, i| {
            const offset: f32 = @floatFromInt(i);
            self.draw_int(u8, .{
                .x = rect.x + offset * (cell_width + 2),
                .y = rect.y,
                .width = cell_width,
                .height = rect.height,
            }, channel);
        }
    }
};

fn int_bound(comptime T: type, comptime which: enum { min, max }) i32 {
    return switch (which) {
        .min => if (std.math.minInt(T) < std.math.minInt(i32)) std.math.minInt(i32) else std.math.minInt(T),
        .max => if (std.math.maxInt(T) > std.math.maxInt(i32)) std.math.maxInt(i32) else std.math.maxInt(T),
    };
}

pub fn tail_of(text: []const u8, limit: usize) []const u8 {
    if (text.len <= limit) return text;

    return text[text.len - limit ..];
}

pub fn tag_names(comptime Tag: type) [@typeInfo(Tag).@"enum".fields.len][]const u8 {
    const fields = @typeInfo(Tag).@"enum".fields;

    var names: [fields.len][]const u8 = undefined;
    for (fields, 0..) |field, i| names[i] = field.name;

    return names;
}

fn index_of_tag(comptime Tag: type, value: i64) i32 {
    inline for (@typeInfo(Tag).@"enum".fields, 0..) |field, i| {
        if (field.value == value) return @intCast(i);
    }

    return 0;
}

fn switch_union_tag(comptime T: type, value: *T, tag: @typeInfo(T).@"union".tag_type.?) void {
    switch (tag) {
        inline else => |active| {
            const Field = @FieldType(T, @tagName(active));

            if (Field == void) {
                value.* = @unionInit(T, @tagName(active), {});
            } else if (comptime can_default_construct(Field)) {
                value.* = @unionInit(T, @tagName(active), .{});
            } else if (comptime is_byte_slice(Field)) {
                value.* = @unionInit(T, @tagName(active), "");
            }
        },
    }
}

pub fn can_default_construct(comptime T: type) bool {
    return switch (@typeInfo(T)) {
        .@"struct" => |info| blk: {
            inline for (info.fields) |field| {
                if (field.default_value_ptr == null) break :blk false;
            }
            break :blk true;
        },
        else => false,
    };
}

fn is_byte_slice(comptime T: type) bool {
    return switch (@typeInfo(T)) {
        .pointer => |info| info.size == .slice and info.child == u8,
        else => false,
    };
}
