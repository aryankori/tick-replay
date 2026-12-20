//! End to end: replay a synthetic fixture through the public library API.
const std = @import("std");
const Io = std.Io;
const lib = @import("tick_replay");

const fixture = @embedFile("fixtures/sample.csv");
const expected_syn = @embedFile("fixtures/sample_syn.expected.csv");

test "fixture replays at 20x, filtered to SYN, with scaled timing" {
    var in: Io.Reader = .fixed(fixture);
    var aw: Io.Writer.Allocating = .init(std.testing.allocator);
    defer aw.deinit();
    var diag_buf: [128]u8 = undefined;
    var diag: Io.Writer = .fixed(&diag_buf);

    const t0 = Io.Clock.awake.now(std.testing.io);
    const stats = try lib.replay.run(std.testing.io, &in, &aw.writer, &diag, .{
        .speed = .{ .factor = 20.0 },
        .symbol = "SYN",
    });
    const took_ms: i64 = @intCast(@divTrunc(t0.untilNow(std.testing.io, .awake).nanoseconds, 1_000_000));

    try std.testing.expectEqualStrings(expected_syn, aw.written());
    try std.testing.expectEqual(@as(u64, 4), stats.emitted);
    try std.testing.expectEqual(@as(u64, 2), stats.filtered);
    // 400 ms of data at 20x is 20 ms; allow generous scheduler slack.
    try std.testing.expect(took_ms >= 15);
    try std.testing.expect(took_ms < 500);
}

test "generated data replays back unchanged at max speed" {
    var gen_aw: Io.Writer.Allocating = .init(std.testing.allocator);
    defer gen_aw.deinit();
    try lib.gen.generate(&gen_aw.writer, .{ .ticks = 300, .seed = 3 });

    var in: Io.Reader = .fixed(gen_aw.written());
    var out: Io.Writer.Allocating = .init(std.testing.allocator);
    defer out.deinit();
    var diag_buf: [128]u8 = undefined;
    var diag: Io.Writer = .fixed(&diag_buf);
    const stats = try lib.replay.run(std.testing.io, &in, &out.writer, &diag, .{ .speed = .max });

    const header_len = std.mem.indexOfScalar(u8, gen_aw.written(), '\n').? + 1;
    try std.testing.expectEqualStrings(gen_aw.written()[header_len..], out.written());
    try std.testing.expectEqual(@as(u64, 300), stats.emitted);
}
