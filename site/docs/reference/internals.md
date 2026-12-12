# How voke is built

voke is a vo program of about 3,900 lines, plus 800 lines of acceptance tests. A pure core decides what to do, and a thin shell reads files
and runs commands. Its effects are reviewed like any vo program's.

## The grant

`main` may use only `console`, `clock`, `env`, `process("sh")`, and `file.read`, `file.write` and
`file.delete` scoped to `./`, the directory voke starts in. `src/vo.effects` records it, and `vo check`
fails if a change makes any function reach further.

vo makes a `process` grant name its programs, and a build tool runs whatever its build file says, so every
command goes through `sh` without being parsed by it:

```sh
sh -c 'unset PWD; exec "$@"' sh PROGRAM ARGS...
```

runs PROGRAM with exactly ARGS. (`sh` exports `PWD` on its own, so it is removed unless the rule names
`PWD` in `env`.) The grant therefore confines voke's own file access to the project but not the
commands it runs, which is the nature of a build tool.

For the same reason voke cannot read a program outside the project, such as `/usr/bin/cc`, to hash it.
`sh` reads it instead (`cat -- PROGRAM`), as it does a program found through `PATH`.

## The source

| File | Holds |
|---|---|
| `src/syntax.vo`, `src/parse.vo` | the lexer and the parser of build files |
| `src/typecheck.vo` | names and types, checked statically, so a rule over an empty `glob` is checked too |
| `src/eval.vo` | evaluates the file into instances; `glob` is passed in, so evaluation is pure |
| `src/project.vo` | reads the file, globs the disk, and evaluates again until no glob picks up an output |
| `src/graph.vo` | outputs, dependencies, cycles, targets |
| `src/fingerprint.vo` | rule hashes, fingerprints and the reasons, all pure |
| `src/sched.vo` | the scheduler: ready queue, slots, pools, failures; pure |
| `src/steps.vo`, `src/build.vo` | deciding each step, restoring from the cache, the build loop |
| `src/runner.vo` | runs one command, in the project or a sandbox, in a worker process |
| `src/store.vo` | `.voke/`: the log, the cache, file stamps |
| `src/depfile.vo` | the depfile parser |
| `src/report.vo`, `src/cli.vo` | text, JSON, DOT and trace output, the status line; the command line |

## Running commands

`std.process` waits for a program to end, so voke runs each command in a `std.workers` worker: one per
slot, started as they are needed. The build loop decides every ready step itself (up to date, restored, or
to run), hands steps to run to free workers, and waits for the first worker to answer. A step starts the
moment its dependencies are done; nothing waits for a batch.

Workers do the slow part of a step: running the command, hashing its outputs and storing them in the
cache. The loop records the result, prints the step's block in one write, and releases its dependents.

## Tests

`vo test src/main.vo` runs about 90 tests:

- **Unit tests** beside the code: the depfile round trip and the scheduler (on a simulated clock, with
  random graphs, durations, `-j` and pools) and the fingerprint are properties; every build file error is
  checked through the parser and checker; reasons, paths, globs and output formats have examples.
- **Acceptance tests** in `src/tests/`, which cannot import voke's code: each writes a project under
  `tmp/`, runs the built `./voke` in it through `sh`, and checks its exit status, output, `--json` lines
  and the files it leaves. Commands there use only `sh`, `cat`, `cp`, `printf`, `sleep`, `date` and
  `mkdir`. They cover every reason, the cache with executable bits, early cutoff, discovered inputs, the
  sandbox, `-j` and pools (the commands count each other with `mkdir`), a slow step beside a fast chain,
  output blocks, failures with and without `-k`, `kill -9` in the middle of a build, the graph, the
  profile, and a load test: 2,000 copy steps and a join.

On a laptop the load test builds from scratch in about 1 second, builds again with nothing changed in
about 0.15 seconds, and rebuilds after one source changed (exactly two commands) in about 0.2 seconds.
