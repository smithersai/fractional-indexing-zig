const std = @import("std");
const f = @import("fractional_indexing");
const Case = struct { a: ?[]const u8, b: ?[]const u8 };

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    var buf: [4096]u8 = undefined;
    var input = std.Io.File.stdin().readerStreaming(init.io, &buf);
    const bytes = try input.interface.allocRemaining(arena, .limited(8 << 20));
    const cases = try std.json.parseFromSliceLeaky([]const Case, arena, bytes, .{});
    var out_buf: [8192]u8 = undefined;
    var output = std.Io.File.stdout().writer(init.io, &out_buf);
    const w = &output.interface;
    try w.writeByte('[');
    for (cases, 0..) |case, i| {
        const key = try f.standard.between(arena, case.a, case.b);
        if (i > 0) try w.writeByte(',');
        try std.json.Stringify.value(key, .{}, w);
    }
    try w.writeByte(']');
    try w.flush();
}
