# State and crashes

voke keeps its state in `.voke/` in the project, and can be killed at any moment, `kill -9`
included, without that state going wrong. The next build then ends in exactly the state a build from
scratch would give, once no process the killed build started is still writing files
([below](#processes-that-outlive-a-kill)).

## What is in `.voke/`

It holds copies of outputs and what commands printed, so each build makes the directory readable by its
owner only (mode 700).

| Path | Holds |
|---|---|
| `log` | one JSON line per success: the step's name, what it depended on and the hashes of its outputs; the last line of a step wins |
| `cache/FP` | the outputs fingerprint FP gave: their paths, hashes and permissions |
| `blobs/HASH` | file contents, by SHA-256 |
| `last` | the JSON lines of the last build that ended, for [`voke last`](../reference/output.md#the-last-build) |
| `stamps` | each file's modification time, size and hash, so unchanged files are not read again |
| `sandbox/N` | the directory a sandboxed command runs in, while it runs |

The log is append-only. A build writes one line per step that ran or was restored, so 2,000 steps cost
2,000 short appends, not 2,000 rewrites of one file. It is rewritten whole only when it has grown to
more than twice the steps it describes, or when a kill cut its last line short.

voke never removes anything from the cache. Deleting `.voke/` is always safe, and the next build runs
everything once.

## Why a kill cannot leave a wrong state

The order of writes keeps every state the disk can be in consistent:

1. Before running a step, voke removes its old outputs and depfile.
2. After the command succeeds, the outputs' contents go into `blobs/`, each written under a temporary name
   and renamed, so a file there is whole or absent.
3. Then the fingerprint's entry in `cache/`, the same way.
4. Last, the step's line is appended to `log`.

A step counts as up to date only through a whole log line, written after all its outputs are hashed and
stored. A kill before that leaves no line, so the step runs again (or is restored, if its outputs reached the
cache). A kill in the middle of the line leaves a line that does not parse, which is ignored, and the log
is rewritten without it. A half-written output either fails its hash check or has no log line at all, so
voke never takes a step for up to date whose outputs its successful command did not all write.

## Processes that outlive a kill

The command voke started for a step dies with it. A process that command started in turn does not: the
assembler a compiler driver runs, a server it started, anything it put in the background. Such a process
can go on writing files after voke is gone. If it writes an output, or an input of another step, after
the next build has read that file, the build can take a step for up to date with the wrong content, and
later builds keep that until the file changes again.

So after killing voke, let those processes end, or stop them, before building again. Each command runs
in a process group of its own, whose id is the command's process id; `ps -eo pid,pgid,args` shows what is
left. When voke is not killed it does this itself. As each command ends, voke kills the rest of that
command's group.

Only one voke should run in a project at a time.
