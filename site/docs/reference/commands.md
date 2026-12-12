# Commands and options

Five commands, a handful of options, targets, overrides, and exit statuses that a script can rely on.

```text
voke build [-f FILE] [-j N] [-k] [-n] [--explain] [--json] [--max-output BYTES] [--profile FILE] [TARGET...] [NAME=VALUE...] [-- TARGET...]
voke check [-f FILE] [--json] [NAME=VALUE...]
voke graph [-f FILE] [--json] [TARGET...] [NAME=VALUE...] [-- TARGET...]
voke last [-f FILE] [--json]
voke help
```

voke runs in the directory that holds the build file (the *project*) and keeps its state under
`.voke/` there, creating it when it is missing.

## Commands

| Command | Does |
|---|---|
| `voke build [TARGET...]` | brings the targets up to date (default: the rule `all`) |
| `voke check` | reads the build file and checks the whole graph; prints nothing and exits 0 when it is fine |
| `voke help` | prints the [page for agents](../agents.md) as Markdown: everything needed to drive voke (also `voke --help`, `voke -h`) |
| `voke last` | prints the JSON lines of the last build that ended here, output uncut ([format](output.md#the-last-build)) |
| `voke graph [TARGET...]` | prints the graph of the targets (default: every step) as Graphviz DOT, or with `--json` one line per step ([format](output.md#graph)) |

## Options

| Option | Meaning |
|---|---|
| `-f FILE` | the build file (default `Vokefile`) |
| `-j N` | at most N commands at a time, 1 to 64 (default 8) |
| `-k` | keep going after a failure: still run everything that does not depend on a failed step |
| `-n` | dry run: decide what would run and why, run nothing, change nothing |
| `--explain` | say why each step runs |
| `--max-output BYTES` | keep at most BYTES of each command's stdout and stderr: the start and the end ([long output](output.md#long-output)) |
| `--json` | machine-readable output for every command, errors included ([format](output.md#json-output)) |
| `--profile FILE` | write a trace of the build to FILE ([format](output.md#profile)) |
| `NAME=VALUE` | override a top-level `let` ([overrides](../guide/build-file.md#overrides)) |

Options may come anywhere after the command. `build` takes them all; `check`, `graph` and `last` take
`-f` and `--json`, and another option is a usage error. The FILE of `-f` and `--profile` is in the
directory voke starts in or below it, because voke reads and writes nowhere else.

## Targets

A target is a rule name (all its instances), an instance name (`compile:src/a.c`) or an output path
(`build/app`). voke builds the targets and everything they depend on, and nothing else. After `--`,
every word is a target, so an output named `-v` or `a=b` can be one: `voke build -- -v`.

```console
$ voke build link
$ voke build compile:src/net.c
$ voke build build/app test
```

## Exit statuses

| Status | When |
|---|---|
| 0 | everything asked for is up to date at the end (with `-n`: the build file and the targets are fine) |
| 1 | a step failed |
| 2 | the command line is wrong: a usage error (a text containing `usage:` on stderr), an unknown target (`error: unknown target: T`), an override of no string `let`, no build file, or (`voke last`) no build yet |
| 3 | the build file is wrong: one or more [build file errors](errors.md) |
| 4 | voke could not read or write a file of its own: its state under `.voke/`, the build file or the `--profile` file |

When errors of more than one kind come together, the lowest of 2, 3 and 4 wins. With `--json` each
error is also an [`error` line](output.md#errors) with its kind.

```console
$ voke build nope
error: unknown target: nope
$ voke build -j 0
usage: voke build [-f FILE] [-j N] [-k] [-n] [--explain] [--json] [--max-output BYTES] [--profile FILE] [TARGET...] [NAME=VALUE...] [-- TARGET...]
error: -j takes a number from 1 to 64, not 0
$ voke check -j 2
usage: voke check [-f FILE] [--json] [NAME=VALUE...]
error: voke check does not take -j
```
