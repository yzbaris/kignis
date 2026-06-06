const rl = @import("raylib");

pub fn main() !void {
    rl.setTraceLogLevel(.debug);
    rl.initWindow(1280, 720, "kignis editor");
    defer rl.closeWindow();

    rl.setTargetFPS(60);

    while (!rl.windowShouldClose()) {
        rl.beginDrawing();
        defer rl.endDrawing();

        rl.clearBackground(.dark_gray);
        rl.drawText("Kignis Editor", 20, 20, 24, rl.Color.white);
        rl.drawText("Editor UI will live here. Engine code is imported through the build.", 20, 56, 18, rl.Color.light_gray);
    }
}
