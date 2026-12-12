# voke for agents: findings and plan

The question was whether voke is built for agents first. It is not. It was built for a person at a
terminal, with scripts and CI second. Several of its core choices suit agents anyway, but its
machine-readable side stopped at `voke build`. This file lists what an agent-first voke needs, in
order of importance, and what has been done.

## Already in voke's favour

- Decisions follow content, not timestamps: rewriting a file with the same bytes rebuilds nothing.
- `-n` and `--explain` give reasons from a fixed list, so an agent can ask what an edit will cost.
- `voke build --json` gives one event per step, with each command's stdout and stderr kept apart.
- The whole graph is checked before anything runs; exit statuses are documented.
- The sandbox and the undeclared-input check fail loudly instead of passing by luck.
- A build survives `kill -9`, so an interrupted agent never leaves a broken state, provided it lets
  the processes the killed commands started end before building again.

## Changes

1. **Every command speaks JSON, errors included.** *Done.* With `--json`, every error (in the
   build file, on the command line, an unknown target, a usage error) is a line
   `{"event":"error","kind":...,"file":...,"line":...,"col":...,"message":...}` on stdout, with
   `kind` from a fixed list, so an agent branches on the kind rather than on the wording.
2. **All build-file errors, not only the first.** *Done.* voke reports every error of the first
   stage that finds any (syntax; names and types; values; the graph), one per place in the file,
   sorted by place. A syntax error resumes at the next `let`, `pool` or `rule` in column 1.
3. **A queryable graph.** *Done.* `voke graph --json` gives one line per step with its rule, place,
   inputs (declared and discovered), outputs, command, environment, pool, the steps it depends on
   and the steps that depend on it. `voke graph` with no target covers every step in the file.
4. **Structured reasons.** *Done.* In JSON each reason is an object:
   `{"kind":"input changed","path":"src/net.h"}`, or `{"kind":"env changed","name":"MODE"}`.
5. **Bounded command output.** *Done, opt-in.* `--max-output BYTES` keeps the start and the end of
   each stream with a `[voke: N bytes cut]` line between, and `stdout_cut`/`stderr_cut` in JSON.
   Output is still whole by default; whether `--json` should cap it by default is open.
6. **Exit statuses that say whose fault it is.** *Done.* 2 the command line is wrong, 3 the build file
   is, 4 voke's own state could not be read or written.
7. **A versioned JSON format.** *Done.* Every JSON line starts with `"v":1`; it goes up when a field
   changes meaning or goes away, not when one is added. No `voke schema` command: the reference and
   the agents page describe every line, and a JSON Schema would be a second copy to keep in step.
8. **"Why not" and history.** *Done.* Every build that ends keeps its JSON lines, output uncut, in
   `.voke/last`; `voke last` prints them, which also recovers what `--max-output` cut. "Why did my
   change not rebuild X" is a jq one-liner over `voke graph --json X` (on the agents page), so it got
   no command of its own.
9. **Docs an agent can load.** *Done, without `voke help --json`.* The site has a "For agents" page
   (commands, exit statuses, every JSON line, error kinds, reasons, the language, jq recipes), an
   `llms.txt` index, and `llms-full.txt`, every page as one ~58 KB file, made by `make site`.
   `voke help` (and `--help`, `-h`) prints the agents page, so an agent with no network has it too;
   vo's `embed` carries the page in the executable.
10. **Suggested fixes.** *Done.* An undefined name, function, pool or `outputs()` rule, an unknown
    field, a missing input, an unknown target or override suggests the closest known one: in text
    ``(did you mean `src`?)``, in JSON a `suggestion` field. Not for usage errors (an unknown option
    or command) nor syntax errors.
