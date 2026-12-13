# The build file

A `Vokefile` is written in a small declarative language of values, named pools and rules. Nothing in it is
expanded implicitly, so voke knows and checks the whole graph before anything runs.

The build file is UTF-8 text, `Vokefile` in the project's directory by default (`-f FILE` names another,
by convention `NAME.voke`; the
project is then that file's directory). Line comments start with `#`. Line ends mean nothing.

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

## Values

There are three kinds of value: strings, booleans and lists of strings.

- **No interpolation.** `"$x"`, `"${x}"`, `"%"` and `"*"` are just those characters.
- **Lists are flat.** A list inside a list literal is spliced in, so with `cflags = ["-O2", "-g"]`,
  `["cc", cflags, "-c"]` is four strings.
- **`+` joins two strings or two lists.** Anything else, a string and a list for instance, is an error.
- **Names are defined before they are used, and once.** A rule's `let`s and its loop name form a scope
  inside the file's, and cannot reuse a name the file defined before them. `true` and `false` are
  values, never names.

```voke
let cc     = "cc"
let warn   = ["-Wall", "-Wextra"]
let cflags = ["-O2"] + warn
let gen    = "build/gen"
```

## Functions

All of them are evaluated when the file is read.

| Function | Value |
|---|---|
| `glob(PATTERN)` | the files matching PATTERN, sorted by bytes; `*` and `?` match within a path segment, `**` matches zero or more whole segments; never a file under `.voke/` and never an output of a rule |
| `outputs(RULE)` | every output of RULE, a rule defined *earlier* in the file: all its instances in order, each instance's outputs in order |
| `stem(PATH)` | the last segment without its last extension: `src/net/http.c` → `http`, `a.tar.gz` → `a.tar`, `Makefile` → `Makefile` |
| `dir(PATH)` | everything before the last `/`: `.` when there is none, `/` for a path just under the root |
| `base(PATH)` | the last segment |

`glob` leaves out the outputs of rules even when they are on disk from an earlier build, so a rule over
`glob("src/**/*.c")` does not pick up a generated `src/gen.c` that another rule makes.

## Pools

```voke
pool link = 2
```

At most 2 commands of the rules in pool `link` run at once, on top of the limit `-j` sets. A pool is
declared before a rule names it.

## Rules

`rule NAME { ... }` is one step. `rule NAME for X in LIST { ... }` is one step per element of LIST (its
*instances*, in LIST's order), with X bound to the element. An instance is named `NAME:ELEMENT`; a rule
without `for` has one instance, named `NAME`.

```voke
rule compile for src in glob("src/**/*.c") {
    let o = "build/" + stem(src) + ".o"
    in      = [src]
    out     = [o]
    run     = ["cc", "-c", src, "-o", o]
}
```

Inside the braces come `let`s, evaluated per instance, and fields, each at most once:

| Field | Type | Meaning |
|---|---|---|
| `in` | list | input files: sources on disk, or outputs of other rules (which makes those steps run first) |
| `out` | list | the files the command writes |
| `run` | list | the command: a program and its arguments, run directly |
| `env` | list | names of environment variables the command gets from voke's environment |
| `depfile` | string | a Make-style dependency file the command writes ([discovered inputs](depfiles.md)) |
| `pool` | string | a pool declared earlier |
| `sandbox` | bool | run in a [sandbox](sandbox.md); default `false` |

Three shapes of rule:

- **`out` and `run`**: a step that makes files. It runs when it is out of date.
- **`run` and no `out`**: a step that runs every time it is needed, such as tests and deploys.
- **neither**: an alias for its `in`, such as `rule all { in = outputs("link") }`.

A rule with `out` must have `run`. Paths in `in`, `out` and `depfile`, and `glob` patterns, are relative
to the project, written without `./`, `..` segments or a leading `/`, and never under `.voke/`.

### The command

`run` is never given to a shell to parse. `["sh", "-c", "..."]` asks for one, and the arguments after the
script reach it as `$1`, `$2`, ...:

```voke
rule stamp {
    in  = ["VERSION"]
    out = ["build/version.txt"]
    run = ["sh", "-c", "printf 'version %s\\n' \"$(cat VERSION)\" > \"$1\"", "sh", "build/version.txt"]
}
```

The program, `run`'s first element, is found as a shell would find it: a name with a `/` is a file (`./gen` is
the project file `gen`, `/usr/bin/cc` a file outside the project), any other name is looked up along `PATH`. When the program is an output of a rule, that rule runs
first, so a build can build its own tools:

```voke
rule tool {
    in  = ["tools/gen.c"]
    out = ["build/gen"]
    run = ["cc", "-o", "build/gen", "tools/gen.c"]
}

rule tables {
    in  = ["tables.def"]
    out = ["build/tables.h"]
    run = ["build/gen", "tables.def", "build/tables.h"]
}
```

A command runs in the project directory with `PATH`, `HOME` and the variables named in `env` (those that
are set), and nothing else of voke's environment. Its program's content, and the values of its `env`
variables, are part of what decides whether it runs again.

## Overrides

`NAME=VALUE` on the command line replaces the value of the top-level `let NAME` with the string VALUE,
before anything uses it. The `let` must exist and its value must be a string; otherwise voke stops with
`error: cannot override NAME` and exit status 2. VALUE is one string, never split.

```console
$ voke build cc=clang
$ voke build 'title=A long title'
```

A step whose command changes this way runs again with the reason `rule changed`.

## A larger example

```voke title="Vokefile"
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

`voke build` brings `all` up to date; `voke build test` also runs the tests, and with them every step
they need.

## What the language leaves out

No conditionals, macros, pattern rules, string interpolation or shell syntax, and no including other
build files. A build that needs a choice takes it as an [override](#overrides) or as a different target.
