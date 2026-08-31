const std = @import("std");
const rlz = @import("raylib_zig");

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
    engine.addImport("raygui", raygui);

    const editor = b.addModule("editor", .{
        .root_source_file = b.path("src/editor/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    editor.addImport("engine", engine);
    editor.addImport("raylib", raylib);
    editor.addImport("raygui", raygui);

    const editor_exe = b.addExecutable(.{
        .name = "kignis-editor",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/editor/main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    addRaylib(b, editor_exe, raylib_artifact);
    editor_exe.root_module.addImport("engine", engine);
    editor_exe.root_module.addImport("editor", editor);
    editor_exe.root_module.addImport("raylib", raylib);
    editor_exe.root_module.addImport("raygui", raygui);
    b.installArtifact(editor_exe);

    const run_editor = b.addRunArtifact(editor_exe);
    run_editor.step.dependOn(b.getInstallStep());
    if (b.args) |args| {
        run_editor.addArgs(args);
    }
    b.step("editor", "Run the editor").dependOn(&run_editor.step);

    check_step.dependOn(&editor_exe.step);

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

        if (target.query.os_tag == .emscripten) {
            const emsdk = rlz.emsdk;
            const wasm = b.addLibrary(.{
                .name = entry.name,
                .root_module = b.createModule(.{
                    .root_source_file = b.path(b.pathJoin(&.{ "examples", entry.name, "main.zig" })),
                    .target = target,
                    .optimize = optimize,
                }),
            });
            addRaylib(b, wasm, raylib_artifact);

            wasm.root_module.addImport("engine", engine);
            wasm.root_module.addImport("editor", editor);
            wasm.root_module.addImport("raylib", raylib);

            const install_dir: std.Build.InstallDir = .{ .custom = "web" };
            const emcc_flags = emsdk.emccDefaultFlags(b.allocator, .{
                .optimize = optimize,
                .asyncify = false,
            });
            const emcc_settings = emsdk.emccDefaultSettings(b.allocator, .{
                .optimize = optimize,
                .memory_growth = true,
            });

            const assets_rel = b.pathJoin(&.{ entry.name, "assets" });
            var has_assets = true;
            examples_dir.access(io, assets_rel, .{}) catch {
                has_assets = false;
            };

            const emcc_step = emsdk.emccStep(b, raylib_artifact, wasm, .{
                .optimize = optimize,
                .flags = emcc_flags,
                .settings = emcc_settings,
                .install_dir = install_dir,
                .embed_paths = if (has_assets)
                    &.{.{
                        .src_path = b.pathJoin(&.{ "examples", entry.name, "assets" }),
                        .virtual_path = "assets",
                    }}
                else
                    null,
            });
            b.getInstallStep().dependOn(emcc_step);

            const html_filename = b.fmt("{s}.html", .{entry.name});
            const emrun_step = emsdk.emrunStep(b, b.getInstallPath(install_dir, html_filename), &.{});

            emrun_step.dependOn(emcc_step);
            b.step(b.fmt("run-{s}", .{entry.name}), "Run in browser").dependOn(emrun_step);
            continue;
        }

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
        example.root_module.addImport("editor", editor);
        example.root_module.addImport("raylib", raylib);
        b.installArtifact(example);

        const run_example = b.addRunArtifact(example);
        run_example.step.dependOn(b.getInstallStep());

        run_example.setCwd(b.path(b.pathJoin(&.{ "examples", entry.name })));
        if (b.args) |args| {
            run_example.addArgs(args);
        }

        const step_name = try std.fmt.allocPrint(b.allocator, "run-{s}", .{entry.name});
        const step_desc = try std.fmt.allocPrint(b.allocator, "Run the {s} example", .{entry.name});
        b.step(step_name, step_desc).dependOn(&run_example.step);

        check_step.dependOn(&example.step);
    }

    const engine_test_module = b.createModule(.{
        .root_source_file = b.path("src/test.zig"),
        .target = target,
        .optimize = optimize,
    });
    engine_test_module.addImport("raylib", raylib);
    engine_test_module.addImport("raygui", raygui);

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
