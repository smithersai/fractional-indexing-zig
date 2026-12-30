const std = @import("std");
const f = @import("fractional_indexing");
const t = std.testing;
const Text = []const u8;
const Case = struct {
    a: ?Text,
    b: ?Text,
    n: ?usize,
    digits: ?Text,
    heads: ?Text,
    result: ?[]const Text,
};

fn compare(row: Case) !void {
    const alphabet: f.Alphabet = .{
        .digits = row.digits orelse f.standard.digits,
        .heads = row.heads orelse f.standard.heads,
    };
    if (row.n) |n| {
        var keys = alphabet.batch(t.allocator, row.a, row.b, n, 1 << 20) catch |err| switch (err) {
            error.InvalidKey, error.EqualBounds => return t.expect(row.result == null),
            else => return err,
        };
        defer keys.deinit();
        const expected = row.result orelse return error.UnexpectedBatch;
        try t.expectEqual(expected.len, keys.items.len);
        for (expected, keys.items) |want, got| try t.expectEqualStrings(want, got);
    } else {
        const value = alphabet.between(t.allocator, row.a, row.b) catch |err| switch (err) {
            error.InvalidKey, error.EqualBounds => return t.expect(row.result == null),
            else => return err,
        };
        defer t.allocator.free(value);
        const expected = row.result orelse return error.UnexpectedKey;
        try t.expectEqual(1, expected.len);
        try t.expectEqualStrings(expected[0], value);
    }
}

test "exact fractional-indexing 3.4.0 outputs and rejections" {
    const cases = try std.json.parseFromSlice([]Case, t.allocator, @embedFile("rows.json"), .{});
    defer cases.deinit();
    try t.expectEqual(15016, cases.value.len);
    for (cases.value, 0..) |row, index| {
        compare(row) catch |err| {
            std.debug.print("case {d}: {any}\n", .{ index, row });
            return err;
        };
    }
}
