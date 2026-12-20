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
