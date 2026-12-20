//! Deterministic synthetic tick generator (seeded random walk).
const std = @import("std");
const tick = @import("tick.zig");

pub const Options = struct {
    ticks: u64 = 1000,
    seed: u64 = 1,
    symbol: []const u8 = "SYN",
    start_ms: u64 = 1_700_000_000_000,
};

const start_price: i64 = 100 * tick.price_scale;
const min_price: i64 = tick.price_scale;
const max_step: i64 = 50;

/// Write `opts.ticks` ticks, one CSV line each, preceded by a header line.
pub fn generate(w: *std.Io.Writer, opts: Options) std.Io.Writer.Error!void {
    var prng = std.Random.DefaultPrng.init(opts.seed);
    const rand = prng.random();
    try w.writeAll("ts_ms,symbol,price,size\n");
    var ts = opts.start_ms;
    var price = start_price;
    var i: u64 = 0;
    while (i < opts.ticks) : (i += 1) {
        ts += rand.intRangeAtMost(u64, 1, 250);
        price = @max(min_price, price + rand.intRangeAtMost(i64, -max_step, max_step));
        const size = rand.intRangeAtMost(u32, 1, 500);
        try tick.format(w, .{ .ts_ms = ts, .symbol = opts.symbol, .price = price, .size = size });
    }
}

const testing = std.testing;

fn genToString(opts: Options) ![]u8 {
    var aw: std.Io.Writer.Allocating = .init(testing.allocator);
    errdefer aw.deinit();
    try generate(&aw.writer, opts);
    return aw.toOwnedSlice();
}

test "same seed gives identical bytes, different seed differs" {
    const a = try genToString(.{ .ticks = 200, .seed = 5 });
    defer testing.allocator.free(a);
    const b = try genToString(.{ .ticks = 200, .seed = 5 });
    defer testing.allocator.free(b);
    const c = try genToString(.{ .ticks = 200, .seed = 6 });
    defer testing.allocator.free(c);
    try testing.expectEqualStrings(a, b);
    try testing.expect(!std.mem.eql(u8, a, c));
}

test "generated ticks parse, ascend in time and stay positive" {
    const s = try genToString(.{ .ticks = 500, .seed = 11, .symbol = "ZZZ" });
    defer testing.allocator.free(s);
    var it = std.mem.splitScalar(u8, s, '\n');
    try testing.expect(tick.isHeader(it.next().?));
    var count: u64 = 0;
    var prev: u64 = 0;
    while (it.next()) |line| {
        if (line.len == 0) continue;
        const t = try tick.parseLine(line);
        try testing.expect(t.ts_ms > prev);
        try testing.expect(t.price >= min_price);
        try testing.expectEqualStrings("ZZZ", t.symbol);
        prev = t.ts_ms;
        count += 1;
    }
    try testing.expectEqual(@as(u64, 500), count);
}
