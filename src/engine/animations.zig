const rl = @import("raylib");
const std = @import("std");

const AnimationStateItem = @import("assets/asset_loader.zig").AnimationAssetData.AnimationStateItem;

pub const AnimationLibrary = struct {
    animations: std.StringHashMap(std.StringHashMap(*rl.ModelAnimation)),

    pub fn init(allocator: std.mem.Allocator) AnimationLibrary {
        const animations = std.StringHashMap(std.StringHashMap(*rl.ModelAnimation)).init(allocator);

        return .{ .animations = animations };
    }

    pub fn add_animation_set(self: *AnimationLibrary, id: []const u8, clip_map: std.StringHashMap(*rl.ModelAnimation)) !void {
        try self.animations.put(id, clip_map);
    }

    pub fn get_set(self: *AnimationLibrary, id: []const u8) !*std.StringHashMap(*rl.ModelAnimation) {
        return self.animations.getPtr(id) orelse return error.AnimationClipNotFound;
    }

    pub fn deinit(self: *AnimationLibrary) void {
        var it = self.animations.iterator();
        while (it.next()) |ani| {
            ani.value_ptr.deinit();
        }
        self.animations.deinit();
    }
};

pub const Animator = struct {
    animation_library: *AnimationLibrary,
    model: *rl.Model,

    current_frame: i32 = 0,
    max_frame: i32 = 1,

    curr_anim_set_id: []const u8,
    curr_clip_id: []const u8,
    curr_clip: *rl.ModelAnimation,

    state_machine: AnimationStateMachine,

    pub fn init(animation_library: *AnimationLibrary, model: *rl.Model) Animator {
        return .{ .animation_library = animation_library, .model = model, .current_frame = 0, .max_frame = 1, .curr_anim_set_id = undefined, .curr_clip_id = undefined, .curr_clip = undefined, .state_machine = undefined };
    }

    pub fn set_animation_set(self: *Animator, id: []const u8) !void {
        var active_anim_set = try self.animation_library.get_set(id);

        self.curr_anim_set_id = id;

        var key_it = active_anim_set.keyIterator();

        if (key_it.next()) |clip_id_ptr| {
            const clip_id = clip_id_ptr.*;
            try self.set_animation_clip(clip_id);
            return;
        }
    }

    pub fn set_animation_clip(self: *Animator, id: []const u8) !void {
        const active_anim_set = self.animation_library.animations.get(self.curr_anim_set_id) orelse return error.AnimationClipNotFound;
        const anim_clip = active_anim_set.get(id) orelse return error.AnimationClipNotFound;

        self.curr_clip_id = id;
        self.curr_clip = anim_clip;
        self.max_frame = self.curr_clip.keyframeCount;
        self.current_frame = 0;
    }

    pub fn update(self: *Animator, _: f32) void {
        if (rl.isKeyPressed(.n)) {
            const set = self.animation_library.get_set(self.curr_anim_set_id) catch return;
            var key_it = set.keyIterator();
            var found = false;
            while (key_it.next()) |key| {
                if (found) {
                    self.set_animation_clip(key.*) catch return;
                    return;
                }
                if (std.mem.eql(u8, key.*, self.curr_clip_id)) {
                    found = true;
                }
            }
        }

        var is_anim_changed: bool = false;
        const err = self.state_machine.update(&is_anim_changed);
        if (@TypeOf(err) != void) {
            // TODO: Fix error hadling
        }

        if (is_anim_changed) {
            const er = self.set_animation_clip(self.state_machine.current_state_key);
            if (@TypeOf(er) != void) {
                // TODO: Fix error hadling
            }
        }

        self.current_frame += 1;

        if (self.current_frame >= self.max_frame) {
            self.current_frame = 0;
        }

        rl.updateModelAnimation(self.model.*, self.curr_clip.*, @floatFromInt(self.current_frame));
    }

    pub fn debugText(self: *const Animator, buffer: []u8) ![:0]u8 {
        return try std.fmt.bufPrintZ(
            buffer,
            "Animator\nframe: {}/{}\nanim_set: {s}\nclip: {s}\n",
            .{
                self.current_frame,
                self.max_frame,
                self.curr_anim_set_id,
                self.curr_clip_id,
            },
        );
    }
};

pub const AnimationStateMachine = struct {
    const ParamValue = union(enum) { bool: bool, float: f32, integer: i32 };
    const State = struct { key: []const u8, clip: []const u8, loop: bool = false };
    const Transition = struct { from: []const u8, to: []const u8, conditions: []TransitionCondition };
    const Parameter = struct { key: []const u8, value: ParamValue };
    const TransitionOpType = enum { eq, greater, greater_eq, lesser, lesser_eq };

    const TransitionCondition = struct {
        value: ParamValue,
        op: TransitionOpType,
        param: *Parameter,

        pub fn check(self: *TransitionCondition) !bool {
            const curr = self.value;
            const target = self.param.value;

            const tag = std.meta.activeTag(curr);
            if (tag != std.meta.activeTag(target)) return error.TypeMismatch;

            switch (tag) {
                inline else => |active_tag| {
                    const c_val = @field(curr, @tagName(active_tag));
                    const t_val = @field(target, @tagName(active_tag));

                    const T = @TypeOf(c_val);

                    return switch (self.op) {
                        .eq => c_val == t_val,
                        .greater => if (T == bool) error.InvalidOperation else c_val > t_val,
                        .greater_eq => if (T == bool) error.InvalidOperation else c_val >= t_val,
                        .lesser => if (T == bool) error.InvalidOperation else c_val < t_val,
                        .lesser_eq => if (T == bool) error.InvalidOperation else c_val <= t_val,
                    };
                },
            }

            return error.UnknownComparasion;
        }
    };

    fn init_param_value(typ: []const u8) !ParamValue {
        if (std.mem.eql(u8, typ, "float")) {
            return .{ .float = 0.0 };
        } else if (std.mem.eql(u8, typ, "integer")) {
            return .{ .integer = 0.0 };
        } else if (std.mem.eql(u8, typ, "bool")) {
            return .{ .bool = false };
        } else {
            return error.Unknown;
        }
    }

    fn cp_from_param_val(source: ParamValue, val: []const u8) !ParamValue {
        switch (source) {
            .bool => return .{ .bool = std.mem.eql(u8, val, "true") },
            .integer => return .{ .integer = try std.fmt.parseInt(i32, val, 10) },
            .float => return .{ .float = try std.fmt.parseFloat(f32, val) },
        }

        return error.Unknown;
    }

    id: []const u8,
    default_state_key: []const u8,
    parameters: std.StringHashMap(Parameter),
    states: std.StringHashMap(State),
    current_state_key: []const u8,
    transitions: std.StringHashMap(Transition),

    pub fn init(state_item: *AnimationStateItem, allocator: std.mem.Allocator) !AnimationStateMachine {
        var parameters = std.StringHashMap(Parameter).init(allocator);
        var states = std.StringHashMap(State).init(allocator);
        var transitions = std.StringHashMap(Transition).init(allocator);

        for (state_item.parameters) |param| {
            try parameters.put(param.key, .{ .key = param.key, .value = try init_param_value(param.type) });
        }

        for (state_item.states) |state| {
            try states.put(state.key, .{ .key = state.key, .clip = state.clip, .loop = state.loop });
        }

        for (state_item.transitions) |transition| {
            var condition_items: std.ArrayList(TransitionCondition) = .empty;
            errdefer condition_items.deinit(allocator);

            try condition_items.ensureTotalCapacity(allocator, transition.conditions.len);

            for (transition.conditions) |cond| {
                const param: *Parameter = parameters.getPtr(cond.param) orelse return error.ParameterNotFound;
                const cond_val = try cp_from_param_val(param.value, cond.value);

                try condition_items.append(allocator, .{ .value = cond_val, .op = std.meta.stringToEnum(TransitionOpType, cond.op) orelse return error.InvalidOpType, .param = param });
            }

            const conditions_slice = try condition_items.toOwnedSlice(allocator);

            try transitions.put(transition.from, .{
                .conditions = conditions_slice, // Your map struct should expect a `[]TransitionCondition` slice
                .from = transition.from,
                .to = transition.to,
            });
        }

        return .{ .id = state_item.id, .default_state_key = state_item.default_state, .current_state_key = state_item.default_state, .parameters = parameters, .states = states, .transitions = transitions };
    }

    pub fn deinit(self: *AnimationStateMachine) void {
        self.parameters.deinit();
        self.states.deinit();
        // TODO: delete transition array list
        self.transitions.deinit();
    }

    pub fn update(self: *AnimationStateMachine, is_anim_changed: *bool) !void {
        const transition = self.transitions.get(self.current_state_key) orelse return error.TransitionConditionNotFound;

        for (transition.conditions) |*cond| {
            if (try cond.check() and !std.mem.eql(u8, cond.param.key, self.current_state_key)) {
                self.set_state(transition.to);
                is_anim_changed.* = true;
                break;
            }
        }
    }

    fn set_state(self: *AnimationStateMachine, state_key: []const u8) void {
        self.current_state_key = state_key;
    }

    pub fn set_param(self: *AnimationStateMachine, param_key: []const u8, param_value: ParamValue) !void {
        const animation_param: ?*Parameter = self.parameters.getPtr(param_key);

        var it = self.parameters.iterator();
        while (it.next()) |k| {
            std.debug.print("Animation key {s} {} \n", .{ k.key_ptr.*, k.value_ptr.* });
        }

        if (animation_param == null) {
            return error.NotFound;
        }
        // TODO: Investigate this
        animation_param.?.value = param_value;
    }
};
