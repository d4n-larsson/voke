# When a step runs

A step runs when the content of something it depends on changed, or when one of its outputs is not what it
wrote. Times never decide. Every decision comes with reasons from a fixed list.

## The fingerprint

A step's *fingerprint* covers:

- its `run`, `in`, `out`, `env` names, `depfile` and `sandbox`;
- the values of its `env` variables (set and unset count as different);
- the content of its program file;
- the content of each of its inputs: the declared ones, and the ones its depfile reported the last time
  it ran.

Contents are compared by their SHA-256. A step with outputs is **up to date** when its fingerprint is the
one recorded at its last success and every output still has the content it had then. Otherwise it runs,
after every step that makes one of its inputs or its program.

### Early cutoff

Inputs are compared by content, not by whether the step that made them ran. When a step runs again and
writes the same bytes as before, the steps after it stay up to date:

```console
$ voke build --json
{"event":"step","name":"compile:src/net.c","status":"ran","reasons":["input changed: src/net.h"],"ms":18,"exit":0,"stdout":"","stderr":""}
{"event":"step","name":"compile:src/main.c","status":"ran","reasons":["input changed: src/net.h"],"ms":19,"exit":0,"stdout":"","stderr":""}
{"event":"step","name":"link","status":"uptodate","reasons":[],"ms":0,"exit":null,"stdout":"","stderr":""}
```

Only a comment in `src/net.h` changed. The objects came out the same, so nothing was linked.

## The cache

Every successful step's outputs are kept in `.voke/`, by fingerprint. Before running a step, voke
looks there. When that fingerprint succeeded before, at any earlier time in this project, it writes the
outputs back, byte for byte and with the same permissions, instead of running the command. The step is
*restored*:

```console
$ voke build --explain
== chapter:chapters/02-ice.md (restored)
   because: input changed: chapters/02-ice.md
```

So switching branches back and forth, or undoing an edit, costs a copy instead of a rebuild. voke never
cleans the cache; delete `.voke/` to start over (the next build then runs everything once).

## Reasons

`--explain`, `-n` and `--json` give the reasons a step runs, worded exactly as below. In JSON each is an
object instead, its `kind` the text up to the `:` and its `path` (or for `env changed` its `name`) the
rest: `{"kind":"input changed","path":"src/a.c"}` ([format](../reference/output.md#json-output)).

| Reason | When |
|---|---|
| `new` | the step never succeeded (alone) |
| `rule changed` | `run`, `in`, `out`, `env` names, `depfile` or `sandbox` differ from the last success (alone) |
| `env changed: NAME` | the value of NAME differs (set and unset count as different) |
| `tool changed: PATH` | the program file's content differs (PATH as found) |
| `input changed: PATH` | the input's content differs, or it is gone (declared inputs in order, then discovered ones sorted) |
| `input will be rebuilt: PATH` | only with `-n`: in place of `input changed` for an input a step that would run makes |
| `output missing: PATH` | the output is not there |
| `output modified: PATH` | the output's content is not what the step wrote |
| `no outputs` | a rule with `run` and no `out` (alone) |

When neither `new`, `rule changed` nor `no outputs` applies, every other reason that applies is listed,
in the order of the table:

```console
$ MODE=fast voke build --explain
== gen
   because: env changed: MODE; tool changed: tools/gen.sh; output modified: gen.out
```

## A dry run

`-n` decides what would run and why, runs nothing and changes nothing:

```console
$ voke build -n
would run a: input changed: a.in
would run b: input will be rebuilt: a.out
voke: 2 would run, 1 up to date
```

`b` may well stay up to date in the real build, if `a` writes the same `a.out` again; a dry run cannot
know, so it says the input will be rebuilt.

## Reading files only when they changed

Hashing every input and output on every build would read the whole project each time. voke keeps each
file's hash with its modification time and size, and reads the file again only when the time or the size
changed. Decisions still compare hashes; times only spare reading files that did not change.

A file must have last changed more than a second before the build that read it for its time to stand in
for its content, so a file rewritten in the same clock tick is never missed. The one change this does not
see is new content of the same size with its old modification time put back on purpose (`touch -d`).
Deleting `.voke/stamps` makes the next build read everything.

## Success and failure

A step **succeeds** when its command exits 0, every declared output exists, and its depfile (if it has
one) exists and can be read. Otherwise it **fails**. A failed step's state is not recorded, so it runs
again next time. Before running a step, voke removes its old outputs and depfile, so an output a command
forgot to write is never mistaken for one it wrote. What happens to the rest of the build after a failure
is in [Running in parallel](parallel.md#failures).
