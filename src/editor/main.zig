const std = @import("std");
const kignis_engine = @import("engine");
const kignis_editor = @import("editor");

const App = kignis_engine.App;
const Engine = kignis_engine.Engine;
const DefaultSceneComponentSet = kignis_engine.DefaultSceneComponentSet;
const Editor = kignis_editor.Editor(DefaultSceneComponentSet);

pub fn main(init: std.process.Init) !void {
    var arg_scene: ?[]const u8 = null;

    const argv = try init.minimal.args.toSlice(init.arena.allocator());
    for (argv[1..], 1..) |arg, idx| {
        if (std.mem.eql(u8, arg, "--scene") and (idx + 1) < argv.len) {
            arg_scene = argv[idx + 1];
        }
    }

    try App.init(.{
        .title = "Kignis Editor",
        .window_width = 1280,
        .window_height = 800,
    });
    defer App.close();

    var engine: *Engine = try .create(.{ .io = init.io });
    defer engine.destroy();

    var editor: Editor = .init(engine.allocator);
    defer editor.deinit();

    try editor.setup(engine);

    if (arg_scene) |path| {
        try editor.open_scene(engine, path);
    } else {
        try editor.new_scene(engine);
    }

    try engine.run();
}
