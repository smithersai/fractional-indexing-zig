//! Lexicographically ordered byte strings for inserting rows without renumbering.
const std = @import("std");
const Allocator = std.mem.Allocator;
const Text = []const u8;

pub const base62 = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
pub const standard: Alphabet = .{};
pub const Error = error{ InvalidAlphabet, InvalidKey, EqualBounds, ByteLimit, OutOfMemory };

/// Both alphabets must be strictly increasing byte sequences. The head
/// alphabet has two equally sized halves for decreasing and increasing widths.
pub const Alphabet = struct {
    digits: Text = base62,
    heads: Text = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz",

    fn check(self: Alphabet) Error!void {
        if (!ordered(self.digits) or !ordered(self.heads) or self.heads.len % 2 != 0) return error.InvalidAlphabet;
    }

    fn width(self: Alphabet, head: usize) usize {
        const half = self.heads.len / 2;
        return if (head < half) half - head + 1 else head - half + 2;
    }

    fn minimum(self: Alphabet, integer: Text) bool {
        if (integer[0] != self.heads[0]) return false;
        for (integer[1..]) |c| if (c != self.digits[0]) return false;
        return true;
    }

    fn split(self: Alphabet, key: Text) Error!Parts {
        if (key.len < 2) return error.InvalidKey;
        const head = std.mem.findScalar(u8, self.heads, key[0]) orelse return error.InvalidKey;
        const size = self.width(head);
        if (key.len < size or self.minimum(key)) return error.InvalidKey;
        for (key[1..]) |c| {
            if (std.mem.findScalar(u8, self.digits, c) == null) return error.InvalidKey;
        }
        if (size < key.len and key[key.len - 1] == self.digits[0]) return error.InvalidKey;
        return .{ .integer = key[0..size], .fraction = key[size..], .head = head };
    }

    /// Reject non-canonical keys before importing an existing row.
    pub fn validate(self: Alphabet, key: Text) Error!void {
        try self.check();
        _ = try self.split(key);
    }

    /// Return an owned key. Free it with allocator.free. Null is an open
    /// end, and supplying the same non-null key twice is an error.
    /// With an open left end, the last decrement can return the reserved
    /// minimum, as in npm 3.4.0. Call validate before storing the result.
    pub fn between(self: Alphabet, allocator: Allocator, a: ?Text, b: ?Text) Error![]u8 {
        try self.check();
        return self.make(allocator, a, b, std.math.maxInt(usize));
    }

    /// Generate count keys in traversal order, including descending ranges.
    /// max_bytes bounds total key data, excluding the table of slices.
    /// An open left end can leave the reserved minimum at items[0].
    /// Validate before saving. A further decrement fails with InvalidKey.
    pub fn batch(self: Alphabet, allocator: Allocator, a: ?Text, b: ?Text, count: usize, max_bytes: usize) Error!Batch {
        try self.check();
        if (count > max_bytes / 2 or count > std.math.maxInt(usize) / @sizeOf(Text)) return error.ByteLimit;
        const items = try allocator.alloc(Text, count);
        @memset(items, "");
        var result: Batch = .{ .allocator = allocator, .items = items };
        errdefer result.deinit();
        var remaining = max_bytes;
        try self.fill(allocator, a, b, items, &remaining);
        return result;
    }

    fn fill(self: Alphabet, allocator: Allocator, a: ?Text, b: ?Text, items: []Text, remaining: *usize) Error!void {
        if (items.len == 0) return;
        if (a == null or b == null) {
            // Only closed intervals recurse. An open interval advances by
            // one integer at a time, even for very large batches.
            var edge = a orelse b;
            for (0..items.len) |i| {
                const key = if (b == null)
                    try self.make(allocator, edge, null, remaining.*)
                else
                    try self.make(allocator, null, edge, remaining.*);
                items[if (b == null) i else items.len - 1 - i] = key;
                remaining.* -= key.len;
                edge = key;
            }
            return;
        }
        const mid = items.len / 2;
        const key = try self.make(allocator, a, b, remaining.*);
        items[mid] = key;
        remaining.* -= key.len;
        try self.fill(allocator, a, key, items[0..mid], remaining);
        try self.fill(allocator, key, b, items[mid + 1 ..], remaining);
    }

    fn make(self: Alphabet, allocator: Allocator, a: ?Text, b: ?Text, limit: usize) Error![]u8 {
        const reverse = a != null and b != null and std.mem.order(u8, a.?, b.?) == .gt;
        const left = if (reverse) b else a;
        const right = if (reverse) a else b;
        const low = if (left) |k| try self.split(k) else null;
        const high = if (right) |k| try self.split(k) else null;
        var temp: [129]u8 = undefined;
        if (low == null) {
            const top = high orelse return compose(allocator, limit, &.{&.{ self.heads[self.heads.len / 2], self.digits[0] }});
            if (self.minimum(top.integer)) return self.midpoint(allocator, limit, top.integer, "", top.fraction);
            if (top.fraction.len > 0) return compose(allocator, limit, &.{top.integer});
            const prev = self.step(top, false, &temp).?;
            return compose(allocator, limit, &.{prev});
        }
        const bottom = low.?;
        if (high) |top| {
            if (std.mem.eql(u8, bottom.integer, top.integer)) {
                if (std.mem.eql(u8, bottom.fraction, top.fraction)) return error.EqualBounds;
                return self.midpoint(allocator, limit, bottom.integer, bottom.fraction, top.fraction);
            }
        }
        if (self.step(bottom, true, &temp)) |next| {
            if (right == null or std.mem.order(u8, next, right.?) == .lt) return compose(allocator, limit, &.{next});
        }
        return self.midpoint(allocator, limit, bottom.integer, bottom.fraction, "");
    }

    fn rank(self: Alphabet, digit: u8) usize {
        // Only digits already checked by split reach arithmetic.
        return std.mem.findScalar(u8, self.digits, digit).?;
    }

    fn step(self: Alphabet, value: Parts, up: bool, buf: *[129]u8) ?Text {
        const wrap = if (up) self.digits[0] else self.digits[self.digits.len - 1];
        var i = value.integer.len;
        while (i > 1) {
            i -= 1;
            const d = self.rank(value.integer[i]);
            if (if (up) d + 1 < self.digits.len else d > 0) {
                @memcpy(buf[0..i], value.integer[0..i]);
                buf[i] = self.digits[if (up) d + 1 else d - 1];
                return buf[0..value.integer.len];
            }
            buf[i] = wrap;
        }
        if (if (up) value.head + 1 == self.heads.len else value.head == 0) return null;
        const head = if (up) value.head + 1 else value.head - 1;
        const n = self.width(head);
        buf[0] = self.heads[head];
        @memset(buf[1..n], wrap);
        return buf[0..n];
    }

    // Empty upper fraction means an open upper end. Skip the common
    // prefix with implicit zero padding, then find a gap without recursion.
    fn midpoint(self: Alphabet, allocator: Allocator, limit: usize, integer: Text, lower: Text, upper: Text) Error![]u8 {
        const zero = self.digits[0];
        var shared: usize = 0;
        while (shared < upper.len and (if (shared < lower.len) lower[shared] else zero) == upper[shared]) shared += 1;
        const prefix = upper[0..shared];
        const a = lower[@min(shared, lower.len)..];
        const b = upper[shared..];
        const lo = if (a.len > 0) self.rank(a[0]) else 0;
        const hi = if (b.len > 0) self.rank(b[0]) else self.digits.len;
        if (hi > lo + 1) {
            return compose(allocator, limit, &.{ integer, prefix, &.{self.digits[(lo + hi + 1) / 2]} });
        }
        if (b.len > 1) return compose(allocator, limit, &.{ integer, prefix, b[0..1] });

        // Adjacent digits. Extend the lower one, retaining any maximal
        // digits until a midpoint can be taken against an open upper end.
        var i: usize = @min(1, a.len);
        while (i < a.len and a[i] == self.digits[self.digits.len - 1]) i += 1;
        const tail = if (i < a.len) self.rank(a[i]) else 0;
        const middle = self.digits[(tail + self.digits.len + 1) / 2];
        const retained: Text = if (a.len == 0) &.{zero} else a[0..i];
        return compose(allocator, limit, &.{ integer, prefix, retained, &.{middle} });
    }
};

const Parts = struct { integer: Text, fraction: Text, head: usize };

fn ordered(bytes: Text) bool {
    if (bytes.len < 2 or bytes.len > 256) return false;
    for (bytes[1..], 0..) |next, i| if (next <= bytes[i]) return false;
    return true;
}

fn compose(allocator: Allocator, limit: usize, pieces: []const Text) Error![]u8 {
    var remaining = limit;
    for (pieces) |piece| {
        if (piece.len > remaining) return error.ByteLimit;
        remaining -= piece.len;
    }
    return std.mem.concat(allocator, u8, pieces);
}

/// Owns both the slice table and its individual keys.
pub const Batch = struct {
    allocator: Allocator,
    items: []const Text,

    pub fn deinit(self: *Batch) void {
        for (self.items) |item| self.allocator.free(item);
        self.allocator.free(self.items);
        self.* = undefined;
    }
};

test {
    _ = @import("tests.zig");
}
