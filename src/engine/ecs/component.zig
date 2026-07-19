const std = @import("std");

pub const ComponentId = u8;

pub const ComponentInfo = struct {
    id: ComponentId,
    name: []const u8,
    size: usize,
    alignment: std.mem.Alignment,
};

pub const ComponentRegistry = struct {
    allocator: std.mem.Allocator,
    components: std.ArrayList(ComponentInfo),

    pub fn init(allocator: std.mem.Allocator) ComponentRegistry {
        return .{
            .allocator = allocator,
            .components = .empty,
        };
    }

    pub fn deinit(self: *ComponentRegistry) void {
        self.components.deinit(self.allocator);
    }

    pub fn register(self: *ComponentRegistry, comptime T: type) !ComponentId {
        const name = @typeName(T);

        for (self.components.items) |component| {
            if (std.mem.eql(u8, component.name, name)) {
                return component.id;
            }
        }

        const id: ComponentId = @intCast(self.components.items.len);
        try self.components.append(.{
            .id = id,
            .name = name,
            .size = @sizeOf(T),
            .alignment = @alignOf(T),
        });

        return id;
    }
};
