/// html | div.vo-hero

<p class="vo-hero__meta"><span>VOKE</span><span>0.5.1</span></p>
<p class="vo-hero__kicker">BUILD TOOL / WRITTEN IN VO</p>

//// html | div.vo-hero__grid

///// html | div.vo-hero__text

# voke, a build tool written in vo

voke is a build tool like Make. It runs external commands in a graph of steps and rebuilds only what is
out of date, but it decides what is out of date by comparing content instead of timestamps.

[Get started](start/first-build.md){ .md-button .md-button--primary }
[The build file](guide/build-file.md){ .md-button }

/////

///// html | div.vo-hero__code

```voke title="Vokefile"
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

/////

////

///

A step is out of date when what it depends on has different *content*: its command, its inputs, its
program, its environment. Every decision can be explained, and every result is available as JSON.

/// tab | A build

```console
$ voke build
== compile:src/main.c
== compile:src/net.c
== link
voke: 3 ran, 0 restored, 1 up to date
$ voke build
voke: 0 ran, 0 restored, 4 up to date
```

The second build runs nothing, because every step's fingerprint is the one it had when it last succeeded, and
every output still has the content it was written with.
///

/// tab | Why it ran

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

`src/net.h` is not in the build file. The compiler reported it in its depfile, and voke has tracked it
since. The reasons are a fixed set of texts.
///

/// tab | Going back

```console
$ git checkout src/net.h
$ voke build --explain
== compile:src/main.c (restored)
   because: input changed: src/net.h
== compile:src/net.c (restored)
   because: input changed: src/net.h
== link (restored)
   because: input changed: build/net.o
voke: 0 ran, 3 restored, 1 up to date
```

Results are kept by fingerprint, so going back to an earlier input writes the earlier outputs back, byte
for byte and with their permissions, without running anything.
///

/// tab | As JSON

```console
$ voke build --json
{"event":"step","name":"compile:src/net.c","status":"ran","reasons":["input changed: src/net.h"],"ms":18,"exit":0,"stdout":"","stderr":""}
{"event":"step","name":"compile:src/main.c","status":"ran","reasons":["input changed: src/net.h"],"ms":19,"exit":0,"stdout":"","stderr":""}
{"event":"step","name":"link","status":"uptodate","reasons":[],"ms":0,"exit":null,"stdout":"","stderr":""}
{"event":"step","name":"all","status":"uptodate","reasons":[],"ms":0,"exit":null,"stdout":"","stderr":""}
{"event":"summary","ran":2,"restored":0,"uptodate":2,"failed":0,"skipped":0,"wouldrun":0,"ms":39}
```

Here only a comment in `src/net.h` changed. Both objects were compiled again and came out with the same
bytes, so `link` stays up to date and the rebuild goes no further.
///

## What is different from Make

/// html | div.grid.cards

- **No implicit expansion**

    ---

    The build file is a small declarative language without `$` variables, pattern rules or shell syntax.
    The whole graph is known and checked before anything runs. [The build file](guide/build-file.md)

- **Content fingerprints**

    ---

    A step reruns when the SHA-256 of what it depends on changed. Touching a file does nothing; reverting
    one restores the earlier outputs from the cache. [When a step runs](guide/decisions.md)

- **Parallel steps**

    ---

    Independent steps run at once, limited by `-j` and by named pools, and each command's output is
    printed as one block when it ends. [Running in parallel](guide/parallel.md)

- **Headers it finds itself**

    ---

    A compiler's Make-style depfile adds inputs. A generated header a step uses without depending on it
    fails the step, so the build never relies on the order steps happen to run in. [Discovered inputs](guide/depfiles.md)

- **Sandboxed steps**

    ---

    `sandbox = true` runs a command in a fresh directory holding only its declared inputs, with only the
    environment it names. [The sandbox](guide/sandbox.md)

- **Safe to kill**

    ---

    `kill -9` at any moment leaves a project the next build finishes as a build from scratch would,
    once the processes the killed commands started have ended.
    [State and crashes](guide/state.md)

///
