const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const lib = b.addModule("fractional_indexing", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    const tests = b.addTest(.{ .root_module = lib });
    b.step("test", "Check order, boundaries, batch limits and allocation failures").dependOn(&b.addRunArtifact(tests).step);

    const example = b.addExecutable(.{
        .name = "insert",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/insert.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "fractional_indexing", .module = lib }},
        }),
    });
    b.step("run", "Insert a key between two neighbors").dependOn(&b.addRunArtifact(example).step);
}
