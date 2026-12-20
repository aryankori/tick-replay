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
