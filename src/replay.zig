//! The replay loop: read lines, filter, wait until each tick is due, write.
const std = @import("std");
const Io = std.Io;
const tick = @import("tick.zig");
const pacing = @import("pacing.zig");

pub const Options = struct {
    speed: pacing.Speed = .{ .factor = 1.0 },
    symbol: ?[]const u8 = null,
    limit: ?u64 = null,
    skip_bad: bool = false,
};

pub const Stats = struct {
    emitted: u64 = 0,
    filtered: u64 = 0,
    bad: u64 = 0,
};

pub const Error = error{ BadLine, ReadFailed, WriteFailed, StreamTooLong, Canceled };

/// Replay ticks from `in` to `out`. Diagnostics go to `diag`.
pub fn run(
    io: Io,
    in: *Io.Reader,
    out: *Io.Writer,
    diag: *Io.Writer,
    opts: Options,
) Error!Stats {
    var stats: Stats = .{};
    var first_ms: ?u64 = null;
    var line_no: u64 = 0;
    const start = Io.Clock.awake.now(io);

    while (true) {
        if (opts.limit) |lim| if (stats.emitted >= lim) break;
        const line = (try in.takeDelimiter('\n')) orelse break;
        line_no += 1;
        if (isBlank(line) or (line_no == 1 and tick.isHeader(line))) continue;

        const t = tick.parseLine(line) catch |e| {
            stats.bad += 1;
            diag.print("line {d}: {s}\n", .{ line_no, @errorName(e) }) catch {};
            if (opts.skip_bad) continue;
            return error.BadLine;
        };
        if (opts.symbol) |want| if (!std.mem.eql(u8, want, t.symbol)) {
            stats.filtered += 1;
            continue;
        };

        const base = first_ms orelse t.ts_ms;
        first_ms = base;
        const due = pacing.dueOffsetNs(base, t.ts_ms, opts.speed);
        if (due > 0) {
            const elapsed: u64 = @intCast(@max(0, start.untilNow(io, .awake).nanoseconds));
            const wait = pacing.sleepNs(due, elapsed);
            if (wait > 0) {
                try out.flush();
                try io.sleep(.fromNanoseconds(wait), .awake);
            }
        }
        try tick.format(out, t);
        stats.emitted += 1;
    }
    try out.flush();
    return stats;
}

fn isBlank(line: []const u8) bool {
    return std.mem.trim(u8, line, " \t\r").len == 0;
}

const testing = std.testing;

fn runString(input: []const u8, opts: Options) !struct { out: []u8, stats: Stats } {
    var in: Io.Reader = .fixed(input);
    var aw: Io.Writer.Allocating = .init(testing.allocator);
    errdefer aw.deinit();
    var diag_buf: [256]u8 = undefined;
    var diag: Io.Writer = .fixed(&diag_buf);
    const stats = try run(testing.io, &in, &aw.writer, &diag, opts);
    return .{ .out = try aw.toOwnedSlice(), .stats = stats };
}

const sample =
    "ts_ms,symbol,price,size\n" ++
    "1000,AAA,10.0000,1\n" ++
    "\n" ++
    "1010,BBB,20.5000,2\n" ++
    "1020,AAA,10.1000,3\n";

test "max speed passes ticks through and drops the header" {
    const r = try runString(sample, .{ .speed = .max });
    defer testing.allocator.free(r.out);
    try testing.expectEqualStrings(
        "1000,AAA,10.0000,1\n1010,BBB,20.5000,2\n1020,AAA,10.1000,3\n",
        r.out,
    );
    try testing.expectEqual(@as(u64, 3), r.stats.emitted);
}

test "symbol filter and limit" {
    const f = try runString(sample, .{ .speed = .max, .symbol = "AAA" });
    defer testing.allocator.free(f.out);
    try testing.expectEqualStrings("1000,AAA,10.0000,1\n1020,AAA,10.1000,3\n", f.out);
    try testing.expectEqual(@as(u64, 1), f.stats.filtered);

    const l = try runString(sample, .{ .speed = .max, .limit = 2 });
    defer testing.allocator.free(l.out);
    try testing.expectEqual(@as(u64, 2), l.stats.emitted);
}

test "bad line fails, or is skipped with skip_bad" {
    const bad = "1000,AAA,10.0,1\nnot a tick\n1020,AAA,10.1,3\n";
    try testing.expectError(error.BadLine, runString(bad, .{ .speed = .max }));
    const r = try runString(bad, .{ .speed = .max, .skip_bad = true });
    defer testing.allocator.free(r.out);
    try testing.expectEqual(@as(u64, 2), r.stats.emitted);
    try testing.expectEqual(@as(u64, 1), r.stats.bad);
}

test "paced replay takes about the scaled time" {
    const input = "1000,AAA,10.0,1\n1400,AAA,10.1,1\n"; // 400 ms of data
    const t0 = Io.Clock.awake.now(testing.io);
    const r = try runString(input, .{ .speed = .{ .factor = 4.0 } });
    defer testing.allocator.free(r.out);
    const took_ms: i64 = @intCast(@divTrunc(t0.untilNow(testing.io, .awake).nanoseconds, 1_000_000));
    try testing.expect(took_ms >= 90);
    try testing.expect(took_ms < 600);
}
