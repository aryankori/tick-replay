# tick-replay

One static Windows exe that replays a synthetic tick CSV at any speed. Written in Zig, standard library only.

## Problem

Most tick replayers need Python or a broker SDK before they print a single line. If you only want to feed fake ticks into your quant suite on a Windows laptop, that is a lot of setup. tick-replay is one file with no runtime: copy `tick-replay.exe`, point it at a CSV, pipe the output wherever you need it.

## What is different

Similar projects I found (for example tardis-python and crypto-rl) are Python packages tied to a hosted data API or a training stack. tick-replay is a single native binary, works offline, ships its own deterministic synthetic data generator, and does one thing: emit ticks to stdout with the original timing scaled by a speed factor.

## Install

You need Zig 0.17.1 or newer.

```sh
git clone https://github.com/aryankori/tick-replay
cd tick-replay
zig build -Doptimize=ReleaseSmall
```

The binary is `zig-out/bin/tick-replay`. For the static Windows exe, cross compile from any OS:

```sh
zig build -Dtarget=x86_64-windows -Doptimize=ReleaseSmall
```

The result is `zig-out/bin/tick-replay.exe`. It has no DLL dependencies beyond the Windows system libraries.

## Run

Tick format, one per line, optional header line starting with `ts_ms`:

```
ts_ms,symbol,price,size
1700000000007,SYN,100.0000,120
```

Prices have at most 4 decimals. All data is synthetic.

Generate 20 deterministic ticks, then replay them at 10 times speed:

```sh
tick-replay gen --ticks 20 --seed 7 > ticks.csv
tick-replay replay ticks.csv --speed 10
```

Options for `replay`:

| flag | meaning |
| --- | --- |
| `--speed N` | speed factor, `1` is real time, `10` is ten times faster, `max` never sleeps (default `1`) |
| `--symbol S` | only emit ticks for symbol `S` |
| `--limit N` | stop after `N` emitted ticks |
| `--skip-bad` | skip malformed lines and report the count on stderr instead of failing |

Use `-` as the file to read from stdin. Options for `gen`: `--ticks N` (default 1000), `--seed N` (default 1), `--symbol S` (default `SYN`).

## Design notes

- `tick.zig`: the tick type, line parser and formatter. Prices are stored as integers scaled by 10000, so there is no float drift.
- `pacing.zig`: pure functions that turn a timestamp and a speed into a wall clock offset. Sleeps target an absolute schedule from the start, so rounding errors do not accumulate.
- `gen.zig`: seeded random walk generator. Same seed, same bytes, on every platform.
- `replay.zig`: the read, filter, sleep, write loop. Output is flushed before each sleep so downstream tools see ticks as they are due.
- `cli.zig`: argument parsing, kept pure so it is unit tested. `main.zig` only wires things together.

## Tests

```sh
zig build test
```

This runs unit tests, property style tests over random inputs, and an end to end test on `tests/fixtures/sample.csv`.

## Roadmap

- Multi symbol interleaving with per symbol speed.
- Optional TCP and named pipe output.
- Loop mode and seek to a timestamp.
