//! Pure pacing math: turns tick timestamps and a speed into wall clock offsets.
const std = @import("std");

pub const Speed = union(enum) {
    /// Never sleep.
    max,
    /// Multiplier on real time. 1 is real time, 10 is ten times faster.
    factor: f64,
};

pub const SpeedError = error{BadSpeed};

pub fn parseSpeed(s: []const u8) SpeedError!Speed {
    if (std.mem.eql(u8, s, "max")) return .max;
    const f = std.fmt.parseFloat(f64, s) catch return error.BadSpeed;
    if (!std.math.isFinite(f) or f <= 0) return error.BadSpeed;
    return .{ .factor = f };
}

/// Nanoseconds after replay start at which the tick stamped `cur_ms` is due.
/// Timestamps that go backwards are due immediately.
pub fn dueOffsetNs(first_ms: u64, cur_ms: u64, speed: Speed) u64 {
    const factor = switch (speed) {
        .max => return 0,
        .factor => |f| f,
    };
    if (cur_ms <= first_ms) return 0;
    const delta_ns: f64 = @as(f64, @floatFromInt(cur_ms - first_ms)) * 1_000_000.0;
    const scaled = delta_ns / factor;
    if (scaled >= @as(f64, @floatFromInt(std.math.maxInt(u63)))) return std.math.maxInt(u63);
    return @intFromFloat(scaled);
}

/// How long to sleep given the due offset and the time already elapsed.
pub fn sleepNs(due_ns: u64, elapsed_ns: u64) u64 {
    return if (due_ns > elapsed_ns) due_ns - elapsed_ns else 0;
}
