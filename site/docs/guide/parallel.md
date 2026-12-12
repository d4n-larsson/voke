# Running in parallel

Independent steps run at once, up to `-j` commands and the size of each pool. A command's output is
printed as one block when it ends, so two commands never interleave.

## Slots and pools

A step starts as soon as everything it depends on has succeeded and a slot is free (and, for a step in a
pool, a slot of its pool). It never waits for steps it does not depend on. At most `-j` commands run at a
time, 8 by default, 1 to 64.

```voke
pool link = 1

rule link for app in ["server", "client", "admin"] {
    in   = ["build/" + app + ".a"]
    out  = ["bin/" + app]
    run  = ["cc", "-o", "bin/" + app, "build/" + app + ".a"]
    pool = "link"
}
```

Here the three links run one at a time, because linking takes a lot of memory, while compiling goes on in
the other slots. A slow step never holds back a chain of fast ones beside it, because each step starts the
moment its own dependencies are done, not when a batch is.

Steps that are up to date or restored from the cache take no slot.

## Output

A command's standard output and standard error are collected while it runs and printed when it ends, as
one block that no other output interrupts:

```console
$ voke build -j 2 talk
== talk:A
A1
A2
A3
errA
== talk:B
B1
B2
B3
errB
voke: 2 ran, 0 restored, 0 up to date
```

The block starts with the line `== NAME` (the instance name, with ` (restored)` for a restored step, or
` FAILED (exit N)`). With `--explain` a line `   because: REASON; REASON` follows. Then come the
command's stdout and its stderr. Steps that are up to date print nothing. The last line counts the steps.

## On a terminal

When stdout is a terminal (and `--json` is off), voke also keeps a status line at the bottom while the
build runs, and redraws it four times a second:

```text
[1240/2001] 6 running · compile:src/big.c 4.2s
```

It shows the steps done of those the targets need, how many commands are running, and the one that has
run longest. Before each block it is erased, so blocks never contain it. In a pipe, a file or a CI log
there is no status line, and the output is exactly the blocks and the last line.

## Failures

When a step fails, voke starts no new command, lets the running ones end, and exits with status 1. Here
`bad` fails, `after` depends on it, and three `x` steps do not:

```console
$ voke build -j 1
== bad FAILED (exit 3)
oops
voke: FAILED: 1 failed, 5 skipped, 0 ran, 0 restored, 0 up to date
```

With `-k` it keeps going with every step that does not depend on a failed one. Those that do (`after`,
and `all`) are *skipped*:

```console
$ voke build -k
== bad FAILED (exit 3)
oops
== x:1
== x:2
== x:3
voke: FAILED: 1 failed, 2 skipped, 3 ran, 0 restored, 0 up to date
```

A failure that is not the command's exit status (an output it did not write, a file a sandboxed command
left behind) adds a line saying so to the block:

```console
== gen FAILED (exit 0)
voke: gen: output not written: build/gen.h
```

## The profile

`--profile FILE` writes the Chrome trace format, which [Perfetto](https://ui.perfetto.dev) and
`chrome://tracing` open. Each command that ran is one complete event, on the row of the slot it ran in.

```console
$ voke build -j 4 --profile trace.json
```

[Output, JSON, graph and profile](../reference/output.md#profile) has the format.
