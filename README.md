<img src="docs/voke.svg" alt="voke logo" width="96" height="96">

# voke

voke is a build tool written in [vo](https://github.com/d4n-larsson/volang). Like Make, it runs external commands in a graph of steps that depend on each other and rebuilds only what is out of date. It differs in how it decides what is out of date and in how it runs the steps. A step reruns when the *content* of what it depends on changed (its command, its inputs, its program, its environment), never because a timestamp moved. Results are kept in a content-addressed cache, so going back to an earlier input restores the earlier output without running anything. Independent steps run in parallel without interleaving their output, and every decision can be explained and read as JSON.

```voke
let cflags = ["-O2", "-Wall"]
pool link = 1

rule compile for src in glob("src/**/*.c") {
    let o = "build/" + stem(src) + ".o"
    in      = [src]
    out     = [o]
    run     = ["cc", cflags, "-MMD", "-MF", o + ".d", "-c", src, "-o", o]
    depfile = o + ".d"
}

rule link {
    in   = outputs("compile")
    out  = ["build/app"]
    run  = ["cc", "-o", "build/app", outputs("compile")]
    pool = "link"
}

rule all { in = outputs("link") }
```

```console
$ voke build --explain
== compile:src/main.c
   because: input changed: src/net.h
== compile:src/net.c
   because: input changed: src/net.h
== link
   because: input changed: build/net.o
voke: 3 ran, 0 restored, 1 up to date
```

voke has a small declarative build file (`Vokefile`) with no implicit expansion, checked whole before anything runs. Steps are decided by SHA-256 fingerprints, with early cutoff and a cache that restores outputs with their permissions. Commands run in parallel under `-j` and named pools, and each command's output comes as one block, with a live status line on a terminal. Make-style depfiles add discovered inputs, and steps can run sandboxed. voke's state survives `kill -9`. There is JSON output, a Graphviz graph and a Chrome trace. One executable, Linux only.

The documentation is at <https://d4n-larsson.github.io/voke/>. It has a getting-started section, a guide to the build file and to how voke decides and runs, and the reference.

## Features

- **A small build language.** No `$` variables, no pattern rules, no shell syntax, no implicit expansion. Values are strings, booleans and flat lists. Functions (`glob`, `outputs`, `stem`, `dir`, `base`) run when the file is read. The whole graph is known before anything runs, and every error in it is reported with its line and column, for the whole file and not only the targets asked for.
- **Content fingerprints.** A step's fingerprint covers its command, the names and values of its environment variables, its program's content and every input's content. Touching a file does nothing, and a step whose input was rebuilt with the same bytes stays up to date, so the rebuild goes no further.
- **A cache of earlier results.** Every successful step's outputs are kept by fingerprint in `.voke/`. Switching a branch back, or undoing an edit, writes the earlier outputs back byte for byte instead of running the commands.
- **Explained decisions.** `--explain`, `-n` and `--json` give each step's reasons from a fixed list: `new`, `rule changed`, `env changed: NAME`, `tool changed: PATH`, `input changed: PATH`, `output missing: PATH`, `output modified: PATH`, ...
- **Parallel steps.** A step starts the moment its own dependencies are done, never waiting for a batch. `-j` and named pools limit how many run at once. A command's output is printed in one block when it ends.
- **Discovered inputs.** A rule's `depfile` (as `cc -MMD` writes it) adds discovered inputs. A generated file a step reads without depending on it fails the step, so the build never relies on the order steps happen to run in.
- **Sandboxed steps.** `sandbox = true` runs a command in a fresh directory holding only its declared inputs, with only the environment variables it names. A file it writes without declaring it fails the step.
- **Safe to kill.** The cache and the append-only log are written so that `kill -9` at any moment leaves a project the next build finishes exactly as a build from scratch would, once any process the killed commands started has ended.
- **Declared effects.** voke is written in vo, so its `main` declares everything it may touch: the console, the clock, the environment, `sh` and files under the directory it runs in. `src/vo.effects` records it for review.

## Getting started

On x86-64 Linux, download the executable from the [latest release](https://github.com/d4n-larsson/voke/releases/latest)
(on ARM64, write `aarch64` for `x86_64`):

```sh
curl -fLO https://github.com/d4n-larsson/voke/releases/latest/download/voke-linux-x86_64
install -m 755 voke-linux-x86_64 ~/.local/bin/voke
```

To build from source you need Linux and the [vo toolchain](https://d4n-larsson.github.io/volang/start/install/), 0.26.0 or later.

```sh
make                       # builds ./voke: one executable, no runtime needed
make test                  # unit and acceptance tests, vo check, vo fmt --check
```

```sh
voke build                # bring the rule `all` up to date
voke build link test      # other targets: rules, instances (compile:src/a.c) or output paths
voke build --explain      # say why each step runs
voke build -n             # what would run and why, running nothing
voke build -j 4 -k        # 4 commands at a time; keep going after a failure
voke build cc=clang       # override a top-level `let`
voke build --json         # one JSON object per line
voke build --profile t.json   # a Chrome trace of the commands
voke check                # check the build file: every error, or nothing when it is fine
voke graph | dot -Tsvg > graph.svg
voke graph --json         # every step: what it reads, makes, runs, and its edges
voke last                 # the last build's JSON lines, every command's output whole
voke help                 # everything a program needs to drive voke, as Markdown
```

Exit statuses: 0 everything is up to date, 1 a step failed, 2 the command line is wrong (a usage error, an unknown target), 3 the build file has errors, 4 voke could not read or write its state, the build file or the profile.

## Repository layout

| Path | Contents |
|---|---|
| `src/` | voke in vo: `main.vo` and one file per concern (parser, checker, evaluator, graph, fingerprints, scheduler, runner, state); `vo.effects` records what every function may touch |
| `src/tests/` | the acceptance tests: each writes a project under `tmp/` and runs the built `./voke` in it |
| `docs/SPEC.md` | the specification voke was built to |
| `site/` | the documentation site: pages (`site/docs/`), the MkDocs configuration and a syntax highlighter for build files |

## Development

```sh
make test          # vo test src/main.vo, vo check, vo fmt --check
make site          # the documentation site into build/site (a Python venv with pinned MkDocs; network the first time)
make site-serve    # the site at http://127.0.0.1:8000 while you edit
```

`VO=/path/to/vo make` uses a vo that is not on the `PATH`. `.github/workflows/pages.yml` publishes the site on every push to `main` (one-time setup: Settings → Pages → Source: GitHub Actions).

`vo test src/main.vo` runs about 90 tests. The unit tests sit beside the code: properties for the depfile round trip, the scheduler on a simulated clock, and the fingerprint, plus every build-file error through the parser and checker. The acceptance tests cover every reason, the cache with permissions, early cutoff, discovered inputs, the sandbox, `-j` and pools, a slow step beside a fast chain, output blocks, failures with and without `-k`, `kill -9` in the middle of a build, the graph, the profile, and a load test of 2,000 copy steps and a join. That last one builds from scratch in about 1 s, again with nothing changed in about 0.15 s, and after one source changed in about 0.2 s.

## Status

voke implements all of [`docs/SPEC.md`](docs/SPEC.md). Out of scope, by design: GNU Make compatibility, remote caches and remote execution, cleaning the cache or outputs, watching files, including other build files, conditionals and macros, Windows, and more than one voke running in a project at once.
