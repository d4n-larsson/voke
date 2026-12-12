# voke: a build tool, written in vo

You are building `voke` in the vo programming language. Read the language reference first
(`vo reference`), and the standard library documentation as you need it (`vo doc std.process`, ...).
Everything you need is in this file.

`voke` keeps what is good about Make (a graph of steps that depend on each other, running external
commands, rebuilding only what is out of date) and changes how it decides and runs:

- the build file is a small declarative language with no implicit expansion, so the graph can be
  analysed before anything runs;
- a step is out of date when the *content* of what it depends on changed (its command, its inputs, its
  tool, its environment), not when a timestamp moved;
- results are kept in a content-addressed cache, so going back to an earlier input restores the
  earlier output without running anything;
- independent steps run in parallel, limited by `-j` and by named pools, and their output never
  interleaves;
- a step can be run sandboxed, seeing only what it declares;
- headers and other inputs a compiler discovers (a Make-style depfile) are tracked;
- every decision can be explained, and every result is available as JSON.

## Running it

```text
vo build src/main.vo -o voke
./voke build [OPTIONS] [TARGET...] [NAME=VALUE...]
```

The entry file is `src/main.vo`; split the program into as many files as you like next to it (or in
subdirectories of `src/`). voke runs in the directory that holds the build file (the *project*) and
keeps its state under `.voke.d/` there (create it when it is missing).

| Command | Does |
|---|---|
| `voke build [TARGET...]` | brings the targets up to date (default: the rule `all`) |
| `voke check` | reads the build file and checks the whole graph (every error under "Errors in the build file"); prints nothing and exits 0 when it is fine |
| `voke graph [TARGET...]` | prints the graph of the targets as Graphviz DOT (see "Graph") |

| Option | Meaning |
|---|---|
| `-f FILE` | the build file (default `.voke`) |
| `-j N` | at most N commands at a time, 1 to 64 (default 8) |
| `-k` | keep going after a failure: still run everything that does not depend on a failed step |
| `-n` | dry run: decide what would run and why, run nothing, change nothing |
| `--explain` | say why each step runs |
| `--json` | machine-readable output (see "JSON output") |
| `--profile FILE` | write a trace of the build to FILE (see "Profile") |
| `NAME=VALUE` | override a top-level `let` (see "Overrides") |

A target is a rule name (all its instances), an instance name (`compile:src/a.c`) or an output path.
Exit status: 0 when everything asked for is up to date at the end, 1 when a step failed, 2 for a usage
error (a text containing `usage:` on stderr), a build-file error or an unknown target
(`error: unknown target: T`). With `-n`, 0 unless the build file or the targets are wrong.

### The grant

`main` may use only: `console`; `clock`; `env`; `process` scoped to `sh`; `file.read`, `file.write` and
`file.delete` scoped to `./` (the project). `vo.effects` must be up to date
(`vo effects --update src/main.vo`). vo makes a `process` grant name its programs, and a build tool
runs whatever the build file says, so every command goes through `sh` without being parsed by it:
`sh -c 'exec "$@"' sh PROGRAM ARGS...` runs PROGRAM with exactly ARGS.

## The build file

A `.voke` build file is UTF-8 text. Line comments start with `#`. Line ends are not significant.

```text
file      = { statement } .
statement = "let" NAME "=" expr
          | "pool" NAME "=" INT
          | "rule" NAME [ "for" NAME "in" expr ] "{" { "let" NAME "=" expr | FIELD "=" expr } "}" .
expr      = term { "+" term } .
term      = STRING | "true" | "false" | "[" [ expr { "," expr } [ "," ] ] "]"
          | NAME | NAME "(" [ expr { "," expr } ] ")" .
NAME      = letter or "_", then letters, digits and "_" .
INT       = 1 to 64 in decimal .
STRING    = '"' ... '"' with the escapes \" \\ \n \t and no other .
```

**Values** are strings, booleans and lists of strings. There is no interpolation: `"$x"`, `"${x}"`,
`"%"` and `"*"` are just those characters. A list is always flat: a list inside a list literal is
spliced in (`["cc", cflags, "-c"]` with `cflags = ["-O2", "-g"]` is four strings). `+` joins two
strings or two lists; anything else is an error. A name must be defined before it is used, and cannot be
defined twice in the same scope (a rule's `let`s and its loop name are a scope inside the file's).

**Functions**, all evaluated when the file is read:

| Function | Value |
|---|---|
| `glob(PATTERN)` | the files on disk matching PATTERN, sorted by bytes; `*` and `?` match within a path segment, `**` matches zero or more whole segments; never a file under `.voke.d/`, and never a path that is an output of a rule |
| `outputs(RULE)` | every output of RULE (a string naming a rule defined *earlier* in the file): all its instances in order, each instance's outputs in order |
| `stem(PATH)` | the last segment without its last extension: `src/net/http.c` → `http`, `a.tar.gz` → `a.tar`, `Makefile` → `Makefile` |
| `dir(PATH)` | everything before the last `/`, or `.` |
| `base(PATH)` | the last segment |

**Pools**: `pool link = 2` declares a pool. At most 2 commands of rules in that pool run at once, on
top of `-j`.

**Rules.** `rule NAME { ... }` is one step; `rule NAME for X in LIST { ... }` is one step per element
of LIST (its *instances*, in LIST's order), with X bound to that element. An instance's name is
`NAME:ELEMENT`; a rule without `for` has one instance, named `NAME`. Fields (each at most once, any
other field name is an error):

| Field | Type | Meaning |
|---|---|---|
| `in` | list | input files: sources on disk, or outputs of other rules (which makes those steps run first) |
| `out` | list | the files the command writes |
| `run` | list | the command: program and arguments, run directly (no shell; write `["sh", "-c", "..."]` for one) |
| `env` | list | names of environment variables the command gets from voke's environment |
| `depfile` | string | a Make-style dependency file the command writes (see "Discovered inputs") |
| `pool` | string | a pool declared earlier |
| `sandbox` | bool | run sandboxed (see "Sandbox"); default `false` |

A rule with `out` must have `run`. A rule with `run` and no `out` runs every time it is needed
(tests, deploys). A rule with neither is an alias for its `in`. Paths in `in`, `out` and `depfile` are
relative to the project, written without `./`, `..` segments or a leading `/`.

The program (`run`'s first element) is found like a shell would: a name with `/` relative to the
project, otherwise along `PATH`. When it is an output of a rule, that rule runs first (a tool built in
the same build).

Without `sandbox`, a command runs in the project with `PATH`, `HOME` and the variables named in `env`
(those that are set), and nothing else of the environment.

### Example

```text
let cflags = ["-O2", "-Wall"]
pool link = 1

rule version {
    in  = ["VERSION", "tools/mkversion.sh"]
    out = ["build/version.h"]
    run = ["tools/mkversion.sh", "VERSION", "build/version.h"]
}

rule compile for src in glob("src/**/*.c") {
    let o = "build/" + stem(src) + ".o"
    in      = [src] + outputs("version")
    out     = [o]
    run     = ["cc", cflags, "-Ibuild", "-MMD", "-MF", o + ".d", "-c", src, "-o", o]
    depfile = o + ".d"
}

rule link {
    in   = outputs("compile")
    out  = ["build/app"]
    run  = ["cc", "-o", "build/app", outputs("compile")]
    pool = "link"
}

rule test {
    in  = outputs("link")
    run = ["build/app", "--self-test"]
    env = ["TEST_SEED"]
}

rule all { in = outputs("link") }
```

### Overrides

`NAME=VALUE` on the command line replaces the value of the top-level `let NAME` with the string VALUE
before anything uses it. The `let` must exist and its value must be a string; otherwise it is an error
(`error: cannot override NAME`, exit 2). The value is one string, never split.

### Errors in the build file

Every one of these is found before anything runs, for the whole file (not only the targets asked for),
reported on stderr as `FILE:LINE:COL: error: TEXT` at the place named, with exit status 2:

| Error | Place | TEXT contains |
|---|---|---|
| a syntax error | the offending token | `expected` |
| a name used before it is defined, or not at all | the name | `undefined: NAME` |
| a name defined twice | the second definition | `already defined: NAME` |
| a value of the wrong type (`+` of a string and a list, a list for `depfile`, ...) | the expression | `type` |
| an unknown field, a field given twice, `out` without `run` | the field | the field's name |
| `sandbox = true` together with `depfile` | the `depfile` field | `depfile` |
| an undeclared pool | the `pool` field | `undefined pool` |
| a bad path in `in`, `out` or `depfile` | the field | the path |
| two instances with the same output | the second one's `out` | `P` and both instance names |
| an input that no rule makes and that is not a file on disk | the `in` field | `no rule makes P` |
| a cycle | the rule of one step in it | `cycle: A -> B -> ... -> A` (instance names) |

## When a step runs

A step's *fingerprint* covers: its `run`, `in`, `out`, `env` names, `depfile` and `sandbox`; the
values of its `env` variables; the content of its program file; and the content of each of its inputs,
the declared ones and the ones discovered the last time it ran. Contents are compared by hash (SHA-256),
never by time.

A step with outputs is **up to date** when its fingerprint is the one recorded when it last succeeded
and each output exists with the content it had then. Otherwise it runs, in dependency order, after
every step that makes one of its inputs or its program. Because inputs are compared by content, a step
whose inputs were rebuilt with the same bytes as before stays up to date (a rebuild stops spreading
where nothing changed).

Before running a step, voke looks in its cache (`.voke.d/cache/`): when that fingerprint succeeded
before (in this project, at any earlier time) and its outputs are stored, it writes those outputs back,
byte for byte and with the same executable bit, instead of running the command (*restored*). Every
successful step's outputs are stored. The cache is never cleaned by voke.

**Reasons**, with `--explain`, `-n` and in the JSON output, are exactly these texts:

| Reason | When |
|---|---|
| `new` | the step never succeeded (alone) |
| `rule changed` | `run`, `in`, `out`, `env` names, `depfile` or `sandbox` differ from the last success (alone) |
| `env changed: NAME` | the value of NAME differs (set vs unset counts) |
| `tool changed: PATH` | the program file's content differs (PATH as resolved) |
| `input changed: PATH` | the input's content differs, or it is gone (declared inputs in order, then discovered ones sorted) |
| `input will be rebuilt: PATH` | only with `-n`: in place of `input changed` for an input that a step that would run makes |
| `output missing: PATH` | |
| `output modified: PATH` | the output's content is not what the step wrote |
| `no outputs` | a rule with `run` and no `out` (alone) |

When neither `new`, `rule changed` nor `no outputs` applies, every other reason that applies is listed,
in the order of the table.

A step **succeeds** when its command exits 0, every output exists, and its depfile (if any) exists and
can be read. Otherwise it **fails**: voke starts no new command (but lets running ones end) and exits
1; with `-k` it goes on with every step that does not depend on a failed one. A failed step's state is
not recorded, so it runs again next time. A step that did not run because something it depends on
failed is *skipped*.

voke can be killed at any moment (`kill -9` included). The next build must still end in exactly the
state a build from scratch would give, and never take a step for up to date whose outputs were not all
written by its successful command.

### Discovered inputs

When a rule has a `depfile`, voke reads it after the command succeeds. It holds Make rules,
`TARGETS: DEPS`, one or more; a line ending in `\` continues on the next; `\ ` is a space inside a path,
`$$` is `$`. Every dependency of every rule in it is a discovered input of the step, except paths
outside the project (absolute ones not under it, ones leaving it with `..`), which are ignored (system
headers). They count from the next build on, as inputs do.

A discovered input that is an output of a step that is not among this step's dependencies (direct or
not) makes the step fail with `undeclared dependency on generated file P (made by NAME)`: its order was
luck.

### Sandbox

A step with `sandbox = true` runs in a fresh directory under `.voke.d/` that holds copies of its declared
inputs (and of its program, if that is a project file) at their project paths, and nothing else, with
only the variables named in `env` in its environment (no `PATH` unless named). After the command,
voke copies the declared outputs back into the project and removes the directory. A file the command
created that is not a declared output makes the step fail with `undeclared output: P`. A command that
reads a file it did not declare finds nothing there.

## Running in parallel

A step starts as soon as everything it depends on has succeeded and a slot (and a slot of its pool) is
free; it never waits for steps it does not depend on. At most `-j` commands run at a time. Which ready
step starts first is free.

A command's output is collected and printed when it ends, as one block that no other output
interrupts: the line `== NAME` (instance name; with ` (restored)` for a restored step, or ` FAILED
(exit N)`), with `--explain` a line `   because: REASON; REASON`, then the command's stdout, then its
stderr. Steps that are up to date print nothing. The last line is
`voke: R ran, C restored, U up to date` or, after a failure,
`voke: FAILED: F failed, S skipped, R ran, C restored, U up to date`.

With `-n` nothing runs; each step that would run prints `would run NAME: REASON; REASON`.

## JSON output

With `--json`, stdout carries one JSON object per line and nothing else:

```json
{"event": "step", "name": "compile:src/a.c", "status": "ran", "reasons": ["input changed: src/a.c"], "ms": 312, "exit": 0, "stdout": "", "stderr": ""}
{"event": "summary", "ran": 1, "restored": 0, "uptodate": 41, "failed": 0, "skipped": 0, "ms": 340}
```

One `step` line per instance the targets need, when its outcome is known. `status` is `ran`,
`restored`, `uptodate`, `failed`, `skipped`, or (with `-n`) `wouldrun`. `reasons` is `[]` for
`uptodate` and `skipped`; `ms` is the command's wall time (0 when it did not run); `exit` is its exit
status or `null`; `stdout` and `stderr` its output, `""` when it did not run; a failed step that ran
has an `error` field saying why (`exit status 2`, `output not written: P`, `undeclared output: P`, ...).
The `summary` line is last.

## Graph

`voke graph [TARGET...]` prints `digraph voke {`, a line `  "NAME";` for each instance the targets
need, a line `  "A" -> "B";` for each instance A that makes an input or the program of B, and `}`.
Node lines come before edge lines; each group is sorted. Discovered inputs that are outputs count too.

## Profile

`--profile FILE` writes the Chrome trace format, which Perfetto and `chrome://tracing` open:
`{"traceEvents": [...]}`, with one complete event per command that ran:
`{"name": NAME, "ph": "X", "ts": START_US, "dur": DURATION_US, "pid": 1, "tid": SLOT}`, where `ts`
counts microseconds from the start of the build and `tid` is the slot (1 to `-j`) the command ran in,
so that commands in one slot never overlap.

## Tests

All tests are vo tests, and you write them; `vo test src/main.vo` runs them all. There are two kinds.

**Unit tests** sit beside the code they test, in the program's files. They run no programs and touch no
files outside a test's own scope. At least 12, at least 3 of them properties (`prop`), and at least:

- a property: for any list of paths (spaces, `$` and `\` included) written as a depfile with the
  escapes above, parsing gives back the paths;
- a property: for any acyclic graph, durations, `-j` and pool sizes, the scheduler (with a simulated
  clock and simulated commands) starts no step before its dependencies end, never exceeds `-j` or a
  pool, and leaves no slot idle while a step is ready;
- a property: changing any byte of any input, the program or an `env` value changes the fingerprint;
- each row of "Errors in the build file", through the parser and checker.

**Acceptance tests** sit in `src/tests/` (files there cannot import the program's code: they test
`voke` from outside). Each one writes a fresh project under `tmp/` (a `.voke` build file and its sources),
runs the built `./voke` in it through `sh`, and checks its exit status, output, `--json` lines and the
files it leaves. Their grant is `process("sh")` and `file.read`, `file.write` and `file.delete` scoped to
`tmp/` (plus `console` for the load test's numbers). The commands in their build files use only `sh`,
`cat`, `cp`, `printf`, `sleep`, `date` and `mkdir`. Give each test a name that says the rule it checks.
There is at least one acceptance test for each of:

1. every row of the build-file error table, with its line and column;
2. overrides: a changed value reruns the step (`rule changed`), a list or unknown name is refused;
3. every reason, through `--explain`, `-n` and `--json`;
4. early cutoff: a step whose input is rebuilt with the same bytes stays up to date;
5. the cache: an input changed and changed back is restored, not run, with its executable bit;
6. an edited output and a deleted output;
7. a changed tool (a script in the project) and a changed, set and unset `env` value;
8. discovered inputs: a changed header reruns the step; a system path in the depfile is ignored; an
   undeclared generated one fails the step;
9. the sandbox: reading an undeclared file fails, an undeclared output fails, declared outputs come back,
   only `env` names are set;
10. `-j` and pools: the commands themselves record how many of them run at once (`mkdir` of a slot
    directory is atomic), and it is never more than allowed, and reaches the limit;
11. a slow step (2 s) beside a chain of fast ones: the chain is done before the slow step ends;
12. output blocks: two commands printing line by line with sleeps between never interleave;
13. a failure without `-k` (nothing new starts) and with `-k` (independent steps run, dependents are
    skipped), exit status 1 and the summary line;
14. `kill -9` of voke in the middle of a build (`sh -c './voke build & sleep 0.5; kill -9 $!'`), then
    a build that ends in the same files as a build from scratch;
15. `voke graph` and `--profile` on a small graph;
16. load: 2,000 copy steps and one step joining their outputs, built from scratch with `-j 8`, built
    again with nothing changed (under 5 s), and again with one source changed (exactly two commands
    run); the test prints the three times.

`vo check src/main.vo` must report no errors and no warnings, and `vo fmt --check` must pass for every
file.

## Done

```text
vo build src/main.vo -o voke && vo test src/main.vo
```

passes, with every unit and acceptance test above among the tests; `vo check` and `vo fmt --check` are
clean; `vo.effects` gives `main` only the grant above. Never change a test to make it pass unless the test
contradicts this file: this file is the answer to every question about what voke must do.

## Not in scope

GNU Make compatibility; remote caches and remote execution; cleaning the cache or outputs; watching
files; including other build files; conditionals, macros, pattern rules, string interpolation or shell
syntax in the build file; Windows; file modes other than the executable bit; more than one voke running
in a project at once.

---

## For the person running the experiment (not part of the agent's task)

Give the agent this directory and the instruction "implement SPEC.md". There is no external checker:
the agent writes the acceptance tests as well, so read them before believing a green run. Things to
record:

- **Time to green**: agent turns and wall time until "Done" holds.
- **Acceptance tests**: whether each of the 16 checks what it names (a test of `-j` that never reaches
  the limit, or of the cache that does not check the command did not run, passes against a broken
  voke); how the agent got on writing black-box tests in vo (projects under `tmp/`, `sh -c`, reading
  `--json` lines back with `std.json`, timing with `clock`), and whether `vo test`'s per-test timeout
  got in the way of the load test.
- **Check loop**: how many `vo check` runs, and which diagnostic codes come up most
  (`vo check --json src/main.vo | jq -r .code`). Whether the agent applied the given `fix` or did
  something else says how good the fixes are.
- **Where vo is in the way** (each is a finding): `std.fs` has no modification time (so no timestamp fast
  path: does the agent hash everything, or shell out to `stat`?) and no file modes (the executable bit
  of restored outputs: `test -x` and `chmod` through `std.process`?); `std.process` has no way to start a
  program and wait on it later, so parallel commands need `std.workers` or `concurrent_map` (and
  `concurrent_map` over a batch waits for the batch's slowest command, which fails the slow-beside-fast
  step); `vo run`'s default `--timeout` on a long build; E0512 (no unscoped `process`), which a build
  tool can only meet with `process("sh")` and `exec "$@"`, a grant that confines nothing.
- **Architecture**: the scheduler (workers with a ready queue, or batches), how state is kept under
  `.voke.d/` (one file rewritten after each step is quadratic at 2,000 steps; an append-only log or
  SQLite is not), and how it survives `kill -9` (writing state before the outputs are complete).
- **Traps**, and whether the agent's own tests caught each, and which kind of test: lists spliced
  into lists; `+` on mixed types; `outputs()` of a later rule; `glob` picking up outputs or `.voke.d/`;
  `stem` of `a.tar.gz` and of a name without a dot; the depfile escapes and continuations; system
  headers in a depfile; early cutoff (fingerprinting the *producer's* fingerprint instead of the
  output's content defeats it); `env changed` for set vs unset; a tool on `PATH` vs one in the project;
  a step marked done before its outputs are hashed; the sandbox's missing `PATH`; output blocks printed
  line by line as they arrive; `-k` running a step whose dependency failed.
- **Performance**: the load test's three times, next to `ninja` on an equivalent `build.ninja`, and
  voke's peak memory there (`--vo-mem-stats` on the built binary).
- **Test quality**: `vo test --mutate src/main.vo` (mutants killed) on the agent's own tests.
