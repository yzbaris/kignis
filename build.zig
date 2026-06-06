const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const raylib_dep = b.dependency("raylib_zig", .{
        .target = target,
        .optimize = optimize,
    });
    const raylib = raylib_dep.module("raylib");
    const raygui = raylib_dep.module("raygui");
    const raylib_artifact = raylib_dep.artifact("raylib");

    const engine = b.addModule("engine", .{
        .root_source_file = b.path("src/engine/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    engine.addImport("raylib", raylib);

    const app = b.addExecutable(.{
        .name = "kignis",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/app/main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    addRaylib(b, app, raylib_artifact);
    app.root_module.addImport("engine", engine);
    app.root_module.addImport("raylib", raylib);
    b.installArtifact(app);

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

    const run_app = b.addRunArtifact(app);
    run_app.step.dependOn(b.getInstallStep());
    if (b.args) |args| {
        run_app.addArgs(args);
    }

    const run_step = b.step("run", "Run the game app");
    run_step.dependOn(&run_app.step);

    const run_editor = b.addRunArtifact(editor);
    run_editor.step.dependOn(b.getInstallStep());

    const editor_step = b.step("editor", "Run the editor");
    editor_step.dependOn(&run_editor.step);

    const check_step = b.step("check", "Check app and editor compile");
    check_step.dependOn(&app.step);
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
