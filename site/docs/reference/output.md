# Output, JSON, graph and profile

What voke prints, as text and as JSON, and the formats of `voke graph` and `--profile`.

## Text

Each step that ran, was restored or failed prints one block when it ends; up to date steps print nothing.

```text
== NAME                     (or: == NAME (restored), == NAME FAILED (exit N))
   because: REASON; REASON  (with --explain)
the command's stdout
the command's stderr
```

The last line is

```text
voke: R ran, C restored, U up to date
```

or, after a failure, `voke: FAILED: F failed, S skipped, R ran, C restored, U up to date`. On a
terminal, a [status line](../guide/parallel.md#on-a-terminal) is drawn below the blocks while the build
runs, and erased before each block and before the last line. With `-n`,
each step that would run prints `would run NAME: REASON; REASON` and the last line is
`voke: W would run, U up to date`.

## JSON output

With `--json`, stdout carries one JSON object per line and nothing else, for every command: `step`
and `summary` lines from `voke build`, `node` lines from [`voke graph`](#graph), and an
[`error`](#errors) line for each error. Nothing is written to stderr.

Every line starts with `"v":1`, the version of these formats. It goes up when a field changes its
meaning or goes away; a new field can be added without it, so ignore fields you do not know.

`voke build --json` prints:

```json
{"v":1,"event":"step","name":"compile:src/a.c","status":"ran","reasons":[{"kind":"input changed","path":"src/a.c"}],"ms":312,"exit":0,"stdout":"","stderr":"","stdout_cut":0,"stderr_cut":0}
{"v":1,"event":"summary","ran":1,"restored":0,"uptodate":41,"failed":0,"skipped":0,"wouldrun":0,"ms":340}
```

There is one `step` line per instance the targets need, written when its outcome is known:

| Field | Value |
|---|---|
| `name` | the instance name |
| `status` | `ran`, `restored`, `uptodate`, `failed`, `skipped`, or (with `-n`) `wouldrun` |
| `reasons` | the [reasons](../guide/decisions.md#reasons), each `{"kind":K}`, `{"kind":K,"path":P}` or, for `env changed`, `{"kind":K,"name":N}`, K being the reason's text up to its `:`; `[]` for `uptodate` and `skipped` |
| `ms` | the command's wall time; 0 when it did not run |
| `exit` | its exit status, or `null` |
| `stdout`, `stderr` | its output; `""` when it did not run |
| `stdout_cut`, `stderr_cut` | how many bytes [`--max-output`](#long-output) cut from the middle of each; 0 when none |
| `error` | only for `failed`: why (`exit status 2`, `output not written: P`, `undeclared output: P`, ...) |

The `summary` line is last.

### Long output

`--max-output BYTES` keeps at most BYTES of each command's stdout and of its stderr, in text and in
JSON: the first and last halves, cut at character boundaries, with a line `[voke: N bytes cut]` where
the middle was. Without it, output is kept whole. Either way, [`voke last`](#the-last-build) has
the whole output. A byte that is not part of a UTF-8 character is shown as U+FFFD (`�`).

## The last build

Every `voke build` that ends (not `-n`, and not one that was killed) keeps its JSON lines in
`.voke/last`, whatever it printed, with each command's output whole. `voke last` prints them:

```console
$ voke build --max-output 2000 > /dev/null
$ voke last | jq -r 'select(.status == "failed") | .stderr'
```

Before any build has ended, `voke last` fails with exit status 2 and the error kind `no-last-build`.

### Errors

An error in the build file or on the command line is a line of its own, and the
[exit status](commands.md#exit-statuses) is the same as without `--json`:

```json
{"v":1,"event":"error","kind":"undefined","file":"Vokefile","line":3,"col":11,"message":"undefined: srcs","suggestion":"src"}
{"v":1,"event":"error","kind":"unknown-target","file":null,"line":null,"col":null,"message":"unknown target: nope","suggestion":null}
```

| Field | Value |
|---|---|
| `kind` | one of a fixed list: `syntax`, `undefined`, `duplicate`, `type`, `field`, `path`, `duplicate-output`, `missing-input`, `cycle` ([build file errors](errors.md)), `override`, `unknown-target`, `usage`, `no-build-file`, `no-last-build`, `io` ([command line](errors.md#command-line-errors)) |
| `file`, `line`, `col` | where the error is in the build file; all three `null` when it has no place there |
| `message` | the text the error has without `--json`, without its suggestion |
| `suggestion` | the name or path most likely meant ([suggestions](errors.md#suggestions)), or `null` |

`voke check --json` prints nothing when the file is fine.

## Graph

`voke graph [TARGET...]` prints the steps the targets need; with no target, every step in the file.
It prints `digraph voke {`, a line `  "NAME";` for each step, a line `  "A" -> "B";` for each step A
that makes an input or the program of B, and `}`. Node lines come before edge lines, each group sorted.
Discovered inputs that are outputs of other steps count too.

```console
$ voke graph copy:x
digraph voke {
  "copy:x";
  "gen";
  "gen" -> "copy:x";
}
```

`voke graph --json` prints the same steps as one line each, sorted by name, with what the step is:

```json
{"v":1,"event":"node","name":"copy:x","rule":"copy","line":6,"col":6,"in":["gen.txt"],"discovered":[],"out":["x.txt"],"run":["sh","-c","cp gen.txt $0.txt","x"],"env":[],"depfile":"","pool":"","sandbox":false,"deps":["gen"],"needed_by":["all"]}
```

| Field | Value |
|---|---|
| `name`, `rule` | the instance name and its rule |
| `line`, `col` | where the rule is in the build file |
| `in`, `out`, `run`, `env`, `depfile`, `pool`, `sandbox` | the rule's fields for this instance, evaluated |
| `discovered` | the inputs its depfile added at its last build; `[]` before one |
| `deps` | the steps it depends on: the edges into it |
| `needed_by` | the steps that depend on it, among those printed: the edges out of it |

A script can read from `voke graph --json` which step makes a path (`out`), which steps read one
(`in`, `discovered`), and what a step depends on or is needed by, without parsing DOT.

## Profile

`--profile FILE` writes the Chrome trace format, which Perfetto and `chrome://tracing` open:

```json
{"traceEvents":[{"name":"gen","ph":"X","ts":2000,"dur":104000,"pid":1,"tid":1}]}
```

There is one complete event per command that ran. `ts` counts microseconds from the start of the build,
`dur` is the command's duration, and `tid` is the slot (1 to `-j`) it ran in, so commands in one slot
never overlap.
