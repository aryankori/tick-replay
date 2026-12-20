//! tick-replay library root.
pub const tick = @import("tick.zig");
pub const pacing = @import("pacing.zig");
pub const gen = @import("gen.zig");
pub const replay = @import("replay.zig");
pub const cli = @import("cli.zig");

test {
    @import("std").testing.refAllDecls(@This());
}
