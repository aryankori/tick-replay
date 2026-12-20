//! Tick data model, line parser and formatter.
const std = @import("std");

/// Prices are stored as integers scaled by this factor (4 decimals).
pub const price_scale: i64 = 10_000;
const price_decimals = 4;

pub const Tick = struct {
    ts_ms: u64,
    symbol: []const u8,
    price: i64,
    size: u32,
};

pub const ParseError = error{
    MissingField,
    TooManyFields,
    BadTimestamp,
    EmptySymbol,
    BadPrice,
    BadSize,
};

/// True for the optional header line.
pub fn isHeader(line: []const u8) bool {
    return std.mem.startsWith(u8, std.mem.trim(u8, line, " \t\r"), "ts_ms");
}

/// Parse `ts_ms,symbol,price,size`. The symbol borrows from `line`.
pub fn parseLine(raw: []const u8) ParseError!Tick {
    const line = std.mem.trim(u8, raw, " \t\r\n");
    var it = std.mem.splitScalar(u8, line, ',');
    const ts_s = it.next() orelse return error.MissingField;
    const sym_s = it.next() orelse return error.MissingField;
    const price_s = it.next() orelse return error.MissingField;
    const size_s = it.next() orelse return error.MissingField;
    if (it.next() != null) return error.TooManyFields;

    const ts = std.fmt.parseInt(u64, ts_s, 10) catch return error.BadTimestamp;
    if (sym_s.len == 0) return error.EmptySymbol;
    const size = std.fmt.parseInt(u32, size_s, 10) catch return error.BadSize;
    return .{ .ts_ms = ts, .symbol = sym_s, .price = try parsePrice(price_s), .size = size };
}

/// Parse a positive decimal with at most 4 fractional digits into scaled units.
pub fn parsePrice(s: []const u8) error{BadPrice}!i64 {
    if (s.len == 0) return error.BadPrice;
    const dot = std.mem.indexOfScalar(u8, s, '.');
    const int_part = if (dot) |d| s[0..d] else s;
    const frac_part = if (dot) |d| s[d + 1 ..] else "";
    if (int_part.len == 0 or frac_part.len > price_decimals) return error.BadPrice;
    if (dot != null and frac_part.len == 0) return error.BadPrice;

    const whole = std.fmt.parseInt(i64, int_part, 10) catch return error.BadPrice;
    if (whole < 0) return error.BadPrice;
    var frac: i64 = 0;
    for (frac_part) |c| {
        if (c < '0' or c > '9') return error.BadPrice;
        frac = frac * 10 + (c - '0');
    }
    var pad = frac_part.len;
    while (pad < price_decimals) : (pad += 1) frac *= 10;

    const scaled = std.math.mul(i64, whole, price_scale) catch return error.BadPrice;
    const total = std.math.add(i64, scaled, frac) catch return error.BadPrice;
    if (total <= 0) return error.BadPrice;
    return total;
}

/// Write one tick as a CSV line, always with 4 price decimals.
pub fn format(w: *std.Io.Writer, t: Tick) std.Io.Writer.Error!void {
    const p: u64 = @intCast(@max(t.price, 0));
    const scale: u64 = @intCast(price_scale);
    const whole = p / scale;
    const frac = p % scale;
    try w.print("{d},{s},{d}.{d:0>4},{d}\n", .{ t.ts_ms, t.symbol, whole, frac, t.size });
}
