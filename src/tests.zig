const std = @import("std");
const t = std.testing;
const f = @import("root.zig");
const abc = f.standard;
const Text = []const u8;

fn expectKey(a: ?Text, b: ?Text, want: Text) !void {
    const value = try abc.between(t.allocator, a, b);
    defer t.allocator.free(value);
    try t.expectEqualStrings(want, value);
}

test "open ends and transitions between integer widths" {
    try expectKey(null, null, "a0");
    try expectKey("Zz", null, "a0");
    try expectKey(null, "a0", "Zz");
    try expectKey(null, "a0V", "a0");
    try expectKey("az", null, "b00");
    try expectKey(null, "b00", "az");
    try expectKey("Yzz", null, "Z0");
    try expectKey(null, "Z0", "Yzz");
    try expectKey(null, "b10", "b0z");
    try expectKey("b0z", null, "b10");
}

test "midpoints retain the relevant prefix" {
    try expectKey("Zz", "a1", "a0");
    try expectKey("a0", "a1", "a0V");
    try expectKey("a0V", "a0", "a0G");
    try expectKey("a0", "a01", "a00V");
    try expectKey("a0V", "a0X", "a0W");
    try expectKey("a0V", "a0W1", "a0W");
    try expectKey("a0Vz", "a0W", "a0VzV");
    const zeros: [2048]u8 = @splat('0');
    try expectKey("a0", "a0" ++ zeros ++ "V", "a0" ++ zeros ++ "G");
}

test "batch preserves the input direction" {
    var result = try abc.batch(t.allocator, "a1", "a0", 5, 15);
    defer result.deinit();
    try t.expectEqual(5, result.items.len);
    for (result.items, [_]Text{ "a0t", "a0l", "a0V", "a0O", "a0G" }) |got, want| try t.expectEqualStrings(want, got);
}

test "a repeated maximum digit extends without recursion" {
    const max: [27]u8 = @splat('z');
    const long: [2048]u8 = @splat('z');
    try expectKey(&max, null, max ++ "V");
    try expectKey(&long, null, long ++ "V");
    try expectKey("a0", "a0z", "a0V");
}

test "the lowest integer is a reserved boundary" {
    const zeros: [26]u8 = @splat('0');
    const minimum = "A" ++ zeros;
    const first = minimum[0..26] ++ "1";
    try t.expectError(error.InvalidKey, abc.validate(minimum));
    try abc.validate(minimum ++ "V");
    try expectKey(null, minimum ++ "V", minimum ++ "G");
    // Match npm's last decrement exactly. Its sentinel cannot be reused.
    try expectKey(null, first, minimum);
    try t.expectError(error.InvalidKey, abc.batch(t.allocator, null, first, 2, 128));
}

test "invalid keys and tied endpoints" {
    for ([_]Text{ "", "a", "Z", "b0", "09", "X9", "a00", "Zz0", "a0Z0", "a-", "a0!", "a0é" }) |bad| {
        try t.expectError(error.InvalidKey, abc.validate(bad));
        try t.expectError(error.InvalidKey, abc.between(t.allocator, bad, null));
        try t.expectError(error.InvalidKey, abc.between(t.allocator, null, bad));
    }
    try t.expectError(error.EqualBounds, abc.between(t.allocator, "a0", "a0"));
    try t.expectError(error.EqualBounds, abc.between(t.allocator, "a1V", "a1V"));
}

test "custom digits and custom heads use independent widths" {
    const binary: f.Alphabet = .{ .digits = "01", .heads = "AB" };
    const key = try binary.between(t.allocator, null, null);
    defer t.allocator.free(key);
    try t.expectEqualStrings("B0", key);
    const before = try binary.between(t.allocator, null, key);
    defer t.allocator.free(before);
    try t.expectEqualStrings("A1", before);
    var earliest = try binary.batch(t.allocator, null, key, 2, 4);
    defer earliest.deinit();
    try t.expectEqualStrings("A0", earliest.items[0]);
    try t.expectEqualStrings("A1", earliest.items[1]);
    try t.expectError(error.InvalidKey, binary.validate(earliest.items[0]));
    const next = try binary.between(t.allocator, "B1", null);
    defer t.allocator.free(next);
    try t.expectEqualStrings("B11", next);
    const middle = try binary.between(t.allocator, "B0", "B01");
    defer t.allocator.free(middle);
    try t.expectEqualStrings("B001", middle);
}

test "a byte alphabet may include zero and 255" {
    var bytes: [256]u8 = undefined;
    for (&bytes, 0..) |*value, i| value.* = @intCast(i);
    const full: f.Alphabet = .{ .digits = &bytes, .heads = &bytes };
    const last: [129]u8 = @splat(255);
    const extended = try full.between(t.allocator, &last, null);
    defer t.allocator.free(extended);
    try t.expectEqualSlices(u8, &(last ++ [_]u8{128}), extended);
    const across = try full.between(t.allocator, &.{ 127, 255 }, null);
    defer t.allocator.free(across);
    try t.expectEqualSlices(u8, &.{ 128, 0 }, across);
    const high = try full.between(t.allocator, &.{ 128, 0, 254 }, &.{ 128, 1 });
    defer t.allocator.free(high);
    try t.expectEqualSlices(u8, &.{ 128, 0, 255 }, high);
}

test "alphabet validation precedes even zero length batches" {
    const extra: [257]u8 = @splat('A');
    for ([_]Text{ "", "1", "10", "00", "001", &extra }) |invalid| {
        const bad: f.Alphabet = .{ .digits = invalid };
        try t.expectError(error.InvalidAlphabet, bad.batch(t.allocator, null, null, 0, 0));
        try t.expectError(error.InvalidAlphabet, bad.between(t.allocator, null, null));
    }
    const odd: f.Alphabet = .{ .heads = "abc" };
    try t.expectError(error.InvalidAlphabet, odd.validate("b0"));
    const out_of_order: f.Alphabet = .{ .heads = "BA" };
    try t.expectError(error.InvalidAlphabet, out_of_order.validate("A0"));
}

test "batch limits apply before allocation and during a partial fill" {
    var empty = try abc.batch(t.allocator, "", "", 0, 0);
    defer empty.deinit();
    try t.expectEqual(0, empty.items.len);
    try t.expectError(error.ByteLimit, abc.batch(t.allocator, null, null, 3, 5));
    try t.expectError(error.ByteLimit, abc.batch(t.allocator, null, null, std.math.maxInt(usize) / 3, std.math.maxInt(usize)));
    try t.expectError(error.ByteLimit, abc.batch(t.allocator, "a0", "a1", 5, 14));
    try t.expectError(error.ByteLimit, abc.batch(t.allocator, "az", null, 3, 8));
    try t.expectError(error.ByteLimit, abc.batch(t.allocator, null, "a0V", 64, 128));
}

test "large open intervals advance without growing the stack" {
    var keys = try abc.batch(t.allocator, null, null, 4096, 18000);
    defer keys.deinit();
    try t.expectEqualStrings("a0", keys.items[0]);
    for (keys.items[1..], 0..) |key, i| {
        try abc.validate(key);
        try t.expect(std.mem.order(u8, keys.items[i], key) == .lt);
    }
    var descending = try abc.batch(t.allocator, null, "a0", 3, 6);
    defer descending.deinit();
    try t.expectEqualStrings("Zx", descending.items[0]);
    try t.expectEqualStrings("Zz", descending.items[2]);
}

fn exercise(allocator: std.mem.Allocator) !void {
    const key = try abc.between(allocator, "a0", "a1");
    defer allocator.free(key);
    var keys = try abc.batch(allocator, key, "a1", 7, 128);
    defer keys.deinit();
    var earlier = try abc.batch(allocator, null, keys.items[0], 4, 128);
    defer earlier.deinit();
}

test "partial batches release every owned key on allocation failure" {
    try t.checkAllAllocationFailures(t.allocator, exercise, .{});
}
