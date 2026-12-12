# Discovered inputs

A compiler knows which headers a source file includes, so the build file does not have to list them. A rule
with a `depfile` reads the Make-style dependency file its command writes, and tracks those files as inputs
from the next build on.

```voke
rule compile for src in glob("src/**/*.c") {
    let o = "build/" + stem(src) + ".o"
    in      = [src]
    out     = [o]
    run     = ["cc", "-MMD", "-MF", o + ".d", "-c", src, "-o", o]
    depfile = o + ".d"
}
```

After the command succeeds, voke reads `build/main.o.d`:

```make
build/main.o: src/main.c src/net.h /usr/include/stdio.h \
  /usr/include/features.h
```

Every dependency of every rule in the file becomes a *discovered input* of the step, and counts from the
next build on, exactly like a declared one. voke records its content as the command read it, so a file
that changed while the command ran makes the next build run the step again.

```console
$ voke build --explain
== compile:src/main.c
   because: input changed: src/net.h
```

## The format

- One or more rules, `TARGETS: DEPS`.
- A line ending in `\` continues on the next.
- `\ ` is a space inside a path, `\#` is `#` (as gcc writes it), and `$$` is `$`.
- Paths outside the project are ignored: absolute ones not under the project's directory, and ones that
  leave it with `..`. System headers are not tracked.

A step with a `depfile` succeeds only when the depfile exists and can be read after the command.

## Generated files

A discovered input that another step makes must be among this step's dependencies, direct or not.
Otherwise the step fails:

```console
== compile:src/main.c FAILED (exit 0)
voke: compile:src/main.c: undeclared dependency on generated file build/version.h (made by version)
```

It compiled only because `version` happened to run first. Add the generated file (or `outputs("version")`)
to the step's `in`, and the order is guaranteed.

Discovered inputs that are outputs of other steps also show as edges in [`voke graph`](../reference/output.md#graph).

A sandboxed step cannot have a depfile, because in a sandbox it could only report inputs it was already given.
