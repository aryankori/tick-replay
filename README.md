# tick-replay

Replays synthetic market tick data from a CSV at any speed. It is one static Windows exe written in Zig, with no Python or broker SDK to install.

## Why it exists

Most tick data replayers need Python or a broker SDK before they print a single line. If you only want to feed fake ticks into a trading or backtesting program on a Windows laptop, that is a lot of setup. tick-replay is one file with no runtime: point it at a CSV and pipe the output wherever you need it.

Similar projects, for example [tardis-python](https://github.com/tardis-dev/tardis-python) and [crypto-rl](https://github.com/sadighian/crypto-rl), are Python packages tied to a hosted data API or a training stack. tick-replay works offline, includes its own generator for synthetic ticks, and does one thing: it writes ticks to standard output with the original timing, scaled by a speed factor.

## Sample output

```sh
tick-replay gen --ticks 20 --seed 7 > ticks.csv
tick-replay replay ticks.csv --speed max --limit 3
```

```text
1700000000014,SYN,99.9967,346
1700000000121,SYN,100.0014,243
1700000000302,SYN,99.9997,39
```

The same seed always gives the same ticks.

## Install

Requirements: [Zig](https://ziglang.org/download/) 0.17.1 or newer. There is no ready-made download yet.

```sh
git clone https://github.com/aryankori/tick-replay.git
cd tick-replay
zig build -Doptimize=ReleaseSmall
```

The program is `zig-out/bin/tick-replay` (`tick-replay.exe` on Windows, about 480 KB). To build the Windows exe from another system:

```sh
zig build -Dtarget=x86_64-windows -Doptimize=ReleaseSmall
```

## Usage

Replay a file ten times faster than real time:

```sh
tick-replay replay ticks.csv --speed 10
```

Options for `replay`:

| Flag | Meaning |
|---|---|
| `--speed N` | Speed factor. `1` is real time, `10` is ten times faster, `max` never waits (default `1`) |
| `--symbol S` | Only output ticks for symbol `S` |
| `--limit N` | Stop after `N` ticks |
| `--skip-bad` | Skip malformed lines and report how many, instead of failing |

Use `-` as the file name to read from standard input.

Options for `gen`: `--ticks N` (default 1000), `--seed N` (default 1), `--symbol S` (default `SYN`).

### CSV format

One tick per line, with an optional header line. Prices have at most 4 decimals.

```text
ts_ms,symbol,price,size
1700000000007,SYN,100.0000,120
```

## Design notes

- Prices are stored as integers scaled by 10000, so there is no floating point drift.
- Waits are measured from the start of the replay, so rounding errors do not add up.
- Output is flushed before each wait, so the next program sees each tick when it is due.

## Project structure

```text
src/tick.zig     tick type, line parser and formatter
src/pacing.zig   turns timestamps and speed into wait times
src/gen.zig      synthetic tick generator
src/replay.zig   the read, filter, wait, write loop
src/cli.zig      argument parsing
src/main.zig     entry point
tests/           end to end test and its sample files
```

## Tests

```sh
zig build test
```

This runs unit tests, tests on random inputs, and an end to end test on `tests/fixtures/sample.csv`. CI runs them on Windows and Linux.

## Tech stack

- Zig 0.17.1, standard library only

## Status

experiment. Generating and replaying work.

Known problem on Windows: appending with `>>` to a file that already has content overwrites the start of that file. Write to a new file with `>`, or use a pipe.

Ideas for later: several symbols with their own speeds, TCP and named pipe output, looping, and jumping to a timestamp.

## Licence

MIT, see [LICENSE](LICENSE).
