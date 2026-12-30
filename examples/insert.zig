const std = @import("std");
const order = @import("fractional_indexing");

pub fn main(init: std.process.Init) !void {
    const left = "a0";
    const right = "a1";
    const key = try order.standard.between(init.gpa, left, right);
    defer init.gpa.free(key);
    try order.standard.validate(key);

    const stdout = std.Io.File.stdout();
    try stdout.writeStreamingAll(init.io, key);
    try stdout.writeStreamingAll(init.io, "\n");
}
