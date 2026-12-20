//! Command line parsing. Pure: takes argument slices, returns a command.
const std = @import("std");
const pacing = @import("pacing.zig");

pub const ReplayArgs = struct {
    path: []const u8,
    speed: pacing.Speed = .{ .factor = 1.0 },
    symbol: ?[]const u8 = null,
    limit: ?u64 = null,
    skip_bad: bool = false,
};

pub const GenArgs = struct {
    ticks: u64 = 1000,
    seed: u64 = 1,
    symbol: []const u8 = "SYN",
};

pub const Command = union(enum) {
    replay: ReplayArgs,
    gen: GenArgs,
    help,
    version,
};

pub const ParseError = error{
    NoCommand,
    UnknownCommand,
    UnknownFlag,
    MissingValue,
    MissingFile,
    BadNumber,
    BadSpeed,
};

/// `args` excludes the program name.
pub fn parse(args: []const []const u8) ParseError!Command {
    if (args.len == 0) return error.NoCommand;
    const cmd = args[0];
    if (eql(cmd, "help") or eql(cmd, "--help") or eql(cmd, "-h")) return .help;
    if (eql(cmd, "--version") or eql(cmd, "version")) return .version;
    if (eql(cmd, "replay")) return .{ .replay = try parseReplay(args[1..]) };
    if (eql(cmd, "gen")) return .{ .gen = try parseGen(args[1..]) };
    return error.UnknownCommand;
}

fn parseReplay(args: []const []const u8) ParseError!ReplayArgs {
    var out: ReplayArgs = .{ .path = "" };
    var have_path = false;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        const a = args[i];
        if (eql(a, "--skip-bad")) {
            out.skip_bad = true;
        } else if (eql(a, "--speed")) {
            out.speed = pacing.parseSpeed(try value(args, &i)) catch return error.BadSpeed;
        } else if (eql(a, "--symbol")) {
            out.symbol = try value(args, &i);
        } else if (eql(a, "--limit")) {
            out.limit = try number(args, &i);
        } else if (a.len > 1 and a[0] == '-') {
            return error.UnknownFlag;
        } else {
            out.path = a;
            have_path = true;
        }
    }
    if (!have_path) return error.MissingFile;
    return out;
}

fn parseGen(args: []const []const u8) ParseError!GenArgs {
    var out: GenArgs = .{};
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        const a = args[i];
        if (eql(a, "--ticks")) {
            out.ticks = try number(args, &i);
        } else if (eql(a, "--seed")) {
            out.seed = try number(args, &i);
        } else if (eql(a, "--symbol")) {
            out.symbol = try value(args, &i);
        } else return error.UnknownFlag;
    }
    return out;
}

fn value(args: []const []const u8, i: *usize) ParseError![]const u8 {
    i.* += 1;
    if (i.* >= args.len) return error.MissingValue;
    return args[i.*];
}

fn number(args: []const []const u8, i: *usize) ParseError!u64 {
    return std.fmt.parseInt(u64, try value(args, i), 10) catch error.BadNumber;
}

fn eql(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

pub const usage =
    \\tick-replay: replay synthetic tick CSV at any speed
    \\
    \\usage:
    \\  tick-replay replay <file|-> [--speed N|max] [--symbol S] [--limit N] [--skip-bad]
    \\  tick-replay gen [--ticks N] [--seed N] [--symbol S]
    \\  tick-replay --help | --version
    \\
;

const testing = std.testing;

test "parse replay with all flags" {
    const c = try parse(&.{ "replay", "a.csv", "--speed", "4", "--symbol", "X", "--limit", "9", "--skip-bad" });
    try testing.expectEqualStrings("a.csv", c.replay.path);
    try testing.expectEqual(@as(f64, 4), c.replay.speed.factor);
    try testing.expectEqualStrings("X", c.replay.symbol.?);
    try testing.expectEqual(@as(u64, 9), c.replay.limit.?);
    try testing.expect(c.replay.skip_bad);
}

test "parse replay max speed and stdin" {
    const c = try parse(&.{ "replay", "-", "--speed", "max" });
    try testing.expectEqualStrings("-", c.replay.path);
    try testing.expect(c.replay.speed == .max);
}

test "parse gen defaults and overrides" {
    const d = try parse(&.{"gen"});
    try testing.expectEqual(@as(u64, 1000), d.gen.ticks);
    const c = try parse(&.{ "gen", "--ticks", "5", "--seed", "9", "--symbol", "Q" });
    try testing.expectEqual(@as(u64, 5), c.gen.ticks);
    try testing.expectEqual(@as(u64, 9), c.gen.seed);
    try testing.expectEqualStrings("Q", c.gen.symbol);
}

test "parse errors" {
    try testing.expectError(error.NoCommand, parse(&.{}));
    try testing.expectError(error.UnknownCommand, parse(&.{"dance"}));
    try testing.expectError(error.MissingFile, parse(&.{"replay"}));
    try testing.expectError(error.MissingValue, parse(&.{ "replay", "a", "--speed" }));
    try testing.expectError(error.BadSpeed, parse(&.{ "replay", "a", "--speed", "0" }));
    try testing.expectError(error.BadNumber, parse(&.{ "gen", "--ticks", "x" }));
    try testing.expectError(error.UnknownFlag, parse(&.{ "gen", "--nope" }));
    try testing.expect((try parse(&.{"--help"})) == .help);
    try testing.expect((try parse(&.{"--version"})) == .version);
}
