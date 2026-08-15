const std = @import("std");

pub const ComponentId = u8;
pub const ComponentDataPtr = *const anyopaque;

pub const ComponentMeta = struct {
    id: ComponentId,
    name: []const u8,
    size: usize,
    alignment: std.mem.Alignment,

    pub fn init(id: ComponentId, comptime T: type) ComponentMeta {
        return .{
            .id = id,
            .name = @typeName(T),
            .size = @sizeOf(T),
            .alignment = std.mem.Alignment.of(T),
        };
    }
};
