const std = @import("std");
const Io = std.Io;
const lib = @import("tick_replay");

const version = "0.1.0";

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    const args = try init.minimal.args.toSlice(init.arena.allocator());

    var out_buf: [8192]u8 = undefined;
    var out_fw: Io.File.Writer = .init(.stdout(), io, &out_buf);
    const out = &out_fw.interface;
    var err_buf: [512]u8 = undefined;
    var err_fw: Io.File.Writer = .init(.stderr(), io, &err_buf);
    const err = &err_fw.interface;
    defer err.flush() catch {};

    const cmd = lib.cli.parse(args[1..]) catch |e| {
        try err.print("error: {s}\n{s}", .{ @errorName(e), lib.cli.usage });
        return 2;
    };
    switch (cmd) {
        .help => try out.writeAll(lib.cli.usage),
        .version => try out.print("tick-replay {s}\n", .{version}),
        .gen => |g| try lib.gen.generate(out, .{ .ticks = g.ticks, .seed = g.seed, .symbol = g.symbol }),
        .replay => |r| return runReplay(io, r, out, err),
    }
    try out.flush();
    return 0;
}

fn runReplay(io: Io, r: lib.cli.ReplayArgs, out: *Io.Writer, err: *Io.Writer) !u8 {
    var in_buf: [64 * 1024]u8 = undefined;
    const file = if (std.mem.eql(u8, r.path, "-"))
        Io.File.stdin()
    else
        Io.Dir.cwd().openFile(io, r.path, .{}) catch |e| {
            try err.print("error: cannot open {s}: {s}\n", .{ r.path, @errorName(e) });
            return 1;
        };
    var fr: Io.File.Reader = .init(file, io, &in_buf);

    const stats = lib.replay.run(io, &fr.interface, out, err, .{
        .speed = r.speed,
        .symbol = r.symbol,
        .limit = r.limit,
        .skip_bad = r.skip_bad,
    }) catch |e| {
        try err.print("error: {s}\n", .{@errorName(e)});
        return 1;
    };
    if (stats.bad > 0) try err.print("skipped {d} bad lines\n", .{stats.bad});
    return 0;
}
