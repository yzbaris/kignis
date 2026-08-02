const std = @import("std");

pub fn build(b: *std.Build) !void {
    const io = b.graph.io;
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const raylib_dep = b.dependency("raylib_zig", .{
        .target = target,
        .optimize = optimize,
    });
    const raylib = raylib_dep.module("raylib");
    const raygui = raylib_dep.module("raygui");
    const raylib_artifact = raylib_dep.artifact("raylib");

    const check_step = b.step("check", "Check app and editor compile");

    const engine = b.addModule("engine", .{
        .root_source_file = b.path("src/engine/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    engine.addImport("raylib", raylib);

    const examples_dir = std.Io.Dir.cwd().openDir(io, "examples", .{ .iterate = true }) catch |err| {
        std.debug.print("Failed to open directory: {}\n", .{err});
        return;
    };
    defer examples_dir.close(io);

    var it = examples_dir.iterate();
    while (try it.next(io)) |entry| {
        if (entry.kind != .directory) continue;

        const main_rel = try std.fs.path.join(b.allocator, &.{ entry.name, "main.zig" });
        examples_dir.access(io, main_rel, .{}) catch continue; // skip dirs without a main.zig

        const example = b.addExecutable(.{
            .name = entry.name,
            .root_module = b.createModule(.{
                .root_source_file = b.path(b.pathJoin(&.{ "examples", entry.name, "main.zig" })),
                .target = target,
                .optimize = optimize,
            }),
        });
        addRaylib(b, example, raylib_artifact);
        example.root_module.addImport("engine", engine);
        example.root_module.addImport("raylib", raylib);
        b.installArtifact(example);

        const run_example = b.addRunArtifact(example);
        run_example.step.dependOn(b.getInstallStep());
        if (b.args) |args| {
            run_example.addArgs(args);
        }

        const step_name = try std.fmt.allocPrint(b.allocator, "run-{s}", .{entry.name});
        const step_desc = try std.fmt.allocPrint(b.allocator, "Run the {s} example", .{entry.name});
        b.step(step_name, step_desc).dependOn(&run_example.step);

        check_step.dependOn(&example.step);
    }

    const editor = b.addExecutable(.{
        .name = "kignis-editor",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/editor/main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    addRaylib(b, editor, raylib_artifact);
    editor.root_module.addImport("engine", engine);
    editor.root_module.addImport("raylib", raylib);
    editor.root_module.addImport("raygui", raygui);
    b.installArtifact(editor);

    const run_editor = b.addRunArtifact(editor);
    run_editor.step.dependOn(b.getInstallStep());

    const editor_step = b.step("editor", "Run the editor");
    editor_step.dependOn(&run_editor.step);

    check_step.dependOn(&editor.step);

    const engine_test_module = b.createModule(.{
        .root_source_file = b.path("src/engine/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    engine_test_module.addImport("raylib", raylib);

    const engine_tests = b.addTest(.{
        .root_module = engine_test_module,
    });
    addRaylib(b, engine_tests, raylib_artifact);

    const run_engine_tests = b.addRunArtifact(engine_tests);

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_engine_tests.step);
}

fn addRaylib(b: *std.Build, compile: *std.Build.Step.Compile, raylib_artifact: *std.Build.Step.Compile) void {
    compile.root_module.linkLibrary(raylib_artifact);
    compile.root_module.addCSourceFile(.{
        .file = b.path("src/engine/rl_wrapper.c"),
        .flags = &.{},
    });
}
