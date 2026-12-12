# For agents

This page holds everything a program needs to drive voke. `voke help` prints it too, so it is at hand
without a network. The rest of this site explains the same things at more length. The whole
site is also one text file, [llms-full.txt](https://d4n-larsson.github.io/voke/llms-full.txt).

## The loop

```console
$ voke check --json                       # nothing and exit 0, or one error line per mistake
$ voke build -n --json                    # what would run and why; runs nothing, changes nothing
$ voke build --json --max-output 4000     # build; each command's output capped to its start and end
$ voke last                               # the last build again, every command's output whole
```

- **Decide by exit status, then read the lines.** 0 everything asked for is up to date, 1 a step
  failed, 2 the command line is wrong, 3 the build file has errors, 4 voke could not read or write its
  state under `.voke/`, the build file or the `--profile` file.
- **Content decides, not time.** Writing a file with the same bytes changes nothing, so there is no
  need to touch or clean anything. `rm -rf .voke` is always safe and makes the next build run
  everything once.
- **Killing voke is safe for its state**, `kill -9` included. The next build finishes as one from
  scratch would. But a process that a killed command started (a compiler's assembler, anything in the
  background) can outlive voke and go on writing files; let it end before building again.
- **Targets** are rule names (all their instances), instance names (`compile:src/a.c`) or output
  paths (`build/app`). The default is the rule `all`; for `voke graph`, every step.

## Commands and options

| Command | Does |
|---|---|
| `voke build [TARGET...] [NAME=VALUE...]` | brings the targets and what they need up to date |
| `voke check` | checks the whole build file, all targets |
| `voke graph [TARGET...]` | the steps the targets need, with their edges (`--json`: one line per step) |
| `voke last` | the JSON lines of the last build that ended (always JSON) |
| `voke help` | this page (also `voke --help`, `voke -h`) |

| Option | Meaning |
|---|---|
| `--json` | stdout carries only JSON lines, errors included; nothing goes to stderr |
| `-n` | dry run: decide, run nothing, change nothing |
| `--max-output BYTES` | keep the first and last BYTES/2 of each command's stdout and stderr |
| `-k` | keep going after a failure |
| `-j N` | at most N commands at once, 1 to 64 (default 8) |
| `-f FILE` | another build file, in the current directory or below; the project is its directory |
| `--explain` | text output says why each step runs |
| `--profile FILE` | a Chrome trace of the commands |
| `NAME=VALUE` | replace the string value of the top-level `let NAME` |

## JSON lines

Every line has `"v":1` (the format's version; new fields may appear without it changing, so ignore
fields you do not know) and an `event`.

```json
{"v":1,"event":"step","name":"compile:src/a.c","status":"failed","reasons":[{"kind":"input changed","path":"src/a.c"}],"ms":41,"exit":1,"stdout":"","stderr":"src/a.c:3:1: error: ...\n","stdout_cut":0,"stderr_cut":0,"error":"exit status 1"}
{"v":1,"event":"summary","ran":0,"restored":0,"uptodate":12,"failed":1,"skipped":2,"wouldrun":0,"ms":60}
{"v":1,"event":"error","kind":"undefined","file":"Vokefile","line":3,"col":11,"message":"undefined: srcs","suggestion":"src"}
{"v":1,"event":"node","name":"link","rule":"link","line":9,"col":6,"in":["build/a.o"],"discovered":[],"out":["build/app"],"run":["cc","-o","build/app","build/a.o"],"env":[],"depfile":"","pool":"","sandbox":false,"deps":["compile:src/a.c"],"needed_by":["all"]}
```

**`step`**, one per step the targets need, when its outcome is known. `status` is `ran`, `restored`
(outputs copied back from the cache), `uptodate`, `failed`, `skipped` (a dependency failed), or with
`-n` `wouldrun`. `exit` is `null` when no command ran. `error` is only on `failed` steps: `exit status
N`, `output not written: P`, `undeclared output: P` (sandbox), `undeclared dependency on generated
file P (made by S)` (its depfile names another step's output it does not depend on), `cannot run the
command: ...`. `stdout_cut`/`stderr_cut` count the bytes `--max-output` left out.

**`summary`** is the last line of a build.

**`error`**: `file`, `line` and `col` are `null` for errors that have no place in the build file.
`suggestion` is the name or path most likely meant, or `null`. For an undefined name it replaces the
name at `line`:`col`; for a missing input or an unknown target it is a path or target that exists.
`kind` is one of:

| Kind | Exit | Fix |
|---|---|---|
| `syntax` | 3 | the token at the place |
| `undefined` | 3 | a name, function, pool or `outputs()` rule not defined (before this point) |
| `duplicate` | 3 | a name, rule, pool or instance defined twice |
| `type` | 3 | a value of the wrong type: `+` of a string and a list, a list where a string goes, ... |
| `field` | 3 | an unknown field, one given twice, `out` without `run`, an empty `run`, `depfile` with `sandbox`, an `env` name that is no variable name |
| `path` | 3 | a path or glob pattern with `./`, `..` or a leading `/`, or a path under `.voke/` |
| `duplicate-output` | 3 | two steps make one file, one `out` names it twice, or one output is inside another |
| `missing-input` | 3 | an input, or a program in the project, that no rule makes and is not on disk |
| `cycle` | 3 | steps that need each other; the message names them |
| `override` | 2 | `NAME=VALUE` for a `let` that does not exist or is not a string |
| `unknown-target` | 2 | a target that is no rule, instance or output |
| `usage` | 2 | a bad option or command |
| `no-build-file` | 2 | no `Vokefile` here (or no `-f` file) |
| `no-last-build` | 2 | `voke last` before any build ended |
| `io` | 4 | voke's state under `.voke/`, the build file or the `--profile` file could not be read or written |

voke reports every error of the first checking stage that has any (syntax; then names and types;
then values; then the graph), one per place, sorted by place. Fix them and check again, since the
next stage may have more.

**`node`** (`voke graph --json`): one per step. `line`/`col` is where its rule is. `discovered` lists
the inputs its depfile added at its last build. `deps` are the steps it needs, `needed_by` the steps
among those printed that need it.

## Reasons

A step runs for these reasons, as JSON `{"kind":K}`, `{"kind":K,"path":P}` or `{"kind":"env
changed","name":N}`:

| Kind | Means |
|---|---|
| `new` | it never succeeded |
| `rule changed` | its `run`, `in`, `out`, `env` names, `depfile` or `sandbox` changed |
| `no outputs` | it has `run` and no `out`, so it runs whenever it is needed |
| `env changed` | the value of an `env` variable changed |
| `tool changed` | the program's file changed |
| `input changed` | an input's content changed, or it is gone |
| `input will be rebuilt` | with `-n`: a step that would run makes this input |
| `output missing` | an output is not there |
| `output modified` | an output is not what the step wrote |

A step with no reason is up to date. One whose fingerprint matches an earlier success is
`restored` from the cache instead of run.

## Recipes

```sh
# Which step makes a path?
voke graph --json | jq -r 'select(any(.out[]; . == "build/app")) | .name'

# Which steps read a file, declared or discovered?
voke graph --json | jq -r 'select(any(.in[], .discovered[]; . == "src/net.h")) | .name'

# Why did a change not rebuild a step? If this prints nothing, the file is not among what the step,
# or anything it needs, reads.
voke graph --json link | jq -r 'select(any(.in[], .discovered[]; . == "src/net.h")) | .name'

# What would an edit cost? Make it, then:
voke build -n --json | jq -c 'select(.status == "wouldrun") | {name, reasons}'

# The failures of the last build, whole.
voke last | jq -r 'select(.status == "failed") | "== \(.name): \(.error)\n\(.stdout)\(.stderr)"'
```

If a step stays up to date although a file it reads changed, the file has the same bytes as at the
step's last success.

## The build file

```text
file      = { statement } .
statement = "let" NAME "=" expr
          | "pool" NAME "=" INT
          | "rule" NAME [ "for" NAME "in" expr ] "{" { "let" NAME "=" expr | FIELD "=" expr } "}" .
expr      = term { "+" term } .
term      = STRING | "true" | "false" | "[" [ expr { "," expr } [ "," ] ] "]"
          | NAME | NAME "(" [ expr { "," expr } ] ")" .
```

- Values are strings, booleans and flat lists of strings: a list inside a list is spliced in. `+`
  joins two strings or two lists. No interpolation: `"$x"` is those two characters.
- Names are defined before use and once: a rule's `let`s and loop name cannot reuse a top-level
  name, and `true` and `false` are never names. `#` starts a comment.
- Functions, run when the file is read: `glob(PATTERN)` (`*`, `?`, `**`; sorted; never an output of a
  rule), `outputs(RULE)` (a rule defined earlier), `stem(PATH)`, `dir(PATH)`, `base(PATH)`.
- `rule NAME for X in LIST { ... }` makes one step per element, named `NAME:ELEMENT`.
- Fields: `in` (list), `out` (list), `run` (list: program and arguments, no shell unless you ask for
  `["sh", "-c", ...]`), `env` (list of variable names passed through), `depfile` (string), `pool`
  (string, a `pool NAME = N` declared earlier), `sandbox` (bool). `out` needs `run`. A rule with
  neither is an alias for its `in`.
- Paths and glob patterns are relative to the project, without `./`, `..` or a leading `/`, and
  never under `.voke/`.
- A command gets `PATH`, `HOME` and its `env` variables, nothing else, and runs in the project
  directory.

```voke
let cflags = ["-O2", "-Wall"]

rule compile for src in glob("src/**/*.c") {
    let o = "build/" + stem(src) + ".o"
    in      = [src]
    out     = [o]
    run     = ["cc", cflags, "-MMD", "-MF", o + ".d", "-c", src, "-o", o]
    depfile = o + ".d"
}

rule link {
    in  = outputs("compile")
    out = ["build/app"]
    run = ["cc", "-o", "build/app", outputs("compile")]
}

rule all { in = outputs("link") }
```
