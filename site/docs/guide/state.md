# State and crashes

voke keeps its state in `.voke/` in the project, and can be killed at any moment, `kill -9`
included. The next build then ends in exactly the state a build from scratch would give.

## What is in `.voke/`

| Path | Holds |
|---|---|
| `log` | one JSON line per success: the step's name, what it depended on and the hashes of its outputs; the last line of a step wins |
| `cache/FP` | the outputs fingerprint FP gave: their paths, hashes and permissions |
| `blobs/HASH` | file contents, by SHA-256, readable by their owner only |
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

Commands that were running when voke was killed die with it.

Only one voke should run in a project at a time.
