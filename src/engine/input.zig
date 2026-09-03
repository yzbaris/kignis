const rl = @import("raylib");
const common = @import("common.zig");

const Vector2 = common.Vector2;

pub fn is_key_pressed(key: rl.KeyboardKey) bool {
    return rl.isKeyPressed(key);
}

pub fn is_key_down(key: rl.KeyboardKey) bool {
    return rl.isKeyDown(key);
}

pub fn is_mouse_button_pressed(button: rl.MouseButton) bool {
    return rl.isMouseButtonPressed(button);
}

pub fn is_mouse_button_down(button: rl.MouseButton) bool {
    return rl.isMouseButtonDown(button);
}

pub fn get_mouse_position() Vector2 {
    const pos = rl.getMousePosition();
    return .init(pos.x, pos.y);
}

/// Positive when scrolling up / away from the user.
pub fn get_mouse_wheel_move() f32 {
    return rl.getMouseWheelMove();
}
