const rl = @import("raylib");

pub fn is_key_pressed(key: rl.KeyboardKey) bool {
    return rl.isKeyPressed(key);
}

pub fn is_key_down(key: rl.KeyboardKey) bool {
    return rl.isKeyDown(key);
}
