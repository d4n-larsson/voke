# Build file errors

Every error is found before anything runs, for the whole file (not only the targets asked for), and
reported on stderr as `FILE:LINE:COL: error: TEXT` at the place named, one line per error, with exit
status 3. With `--json` each error is a [JSON line](output.md#errors) on stdout instead, and its
*kind* says which row of this table it is.

| Error | Kind | Place | TEXT contains |
|---|---|---|---|
| a syntax error | `syntax` | the offending token | `expected` |
| a build file that is not UTF-8 | `syntax` | the first byte that is not | `not UTF-8` |
| a name used before it is defined, or not at all | `undefined` | the name | `undefined: NAME` |
| a name defined twice, a rule's `let` or loop name that is also a top-level `let` | `duplicate` | the second definition | `already defined: NAME` |
| `true` or `false` as the name of a `let` or a loop | `syntax` | the name | `expected a name` |
| a value of the wrong type (`+` of a string and a list, a list for `depfile`, ...) | `type` | the expression | `type` |
| an unknown field, a field given twice, `out` without `run` | `field` | the field | the field's name |
| an `env` name that is not a variable name (a letter or `_`, then letters, digits and `_`) | `field` | the `env` field | `not a variable name` |
| `sandbox = true` together with `depfile` | `field` | the `depfile` field | `depfile` |
| an undeclared pool | `undefined` | the `pool` field | `undefined pool` |
| a bad path in `in`, `out` or `depfile`, or one under `.voke/` | `path` | the field | the path |
| a `glob` pattern with `./`, `..` or a leading `/` | `path` | the call | the pattern |
| two instances with the same output | `duplicate-output` | the second one's `out` | `P` and both instance names |
| an output given twice in one `out` | `duplicate-output` | the `out` field | `output P is given twice` |
| an output inside another output (`d` and `d/x`) | `duplicate-output` | the inner one's `out` | `output P is inside output D` |
| an input that no rule makes and that is not a file in the project | `missing-input` | the `in` field | `no rule makes P` |
| a program in the project (`tools/gen.sh`, `./gen`) that no rule makes and that is not a file | `missing-input` | the `run` field | `no rule makes the program P` |
| a cycle | `cycle` | the rule of one step in it | `cycle: A -> B -> ... -> A` (instance names) |

Lines and columns count from 1; columns count characters. The errors come sorted by place, one per
place, so a `for` rule whose 100 instances have the same bad path gives one error, naming the first.

voke checks the file in four stages and reports every error of the first stage that has any, since a
later stage would only repeat them:

1. **Syntax.** After a syntax error voke skips to the next `let`, `pool` or `rule` that starts in
   column 1 and goes on from there, so each statement gives at most one syntax error.
2. **Names and types.** A `let` whose value has an error still counts as defined, so its uses add no
   more errors.
3. **Values**: paths, pools, `outputs()` of a rule not defined yet, `sandbox` with `depfile`. An
   instance with an error is left out.
4. **The graph**: outputs made twice, inputs nothing makes, and the first cycle found.

## Suggestions

When the name in an error is close to one voke knows, the error says which:

```console
$ voke check
Vokefile:3:11: error: undefined: srcs (did you mean `src`?)
$ voke build al
error: unknown target: al (did you mean `all`?)
```

With `--json` the suggestion is the error line's `suggestion` field, and `message` leaves it out. voke
suggests for an undefined name (among those defined at that point), function, pool or `outputs()`
rule, an unknown field, an input nothing makes (among the outputs of rules), an unknown target
(among rules, instances and outputs) and an override of no `let` (among the string `let`s). The
suggestion is the closest candidate by edits (a character added, removed or changed, or two swapped),
and only one within a third of the name's length, at least one edit.

## Examples

```voke
rule a {
    in = ["a.txt"
}
```

```console
$ voke check
Vokefile:3:1: error: expected `,` or `]`, found `}`
```

```voke
let a = "x" + ["y"]
```

```console
$ voke check
Vokefile:1:9: error: type error: `+` joins two strings or two lists, not a str and a list
```

```voke
rule c for f in ["a", "b"] {
    out = ["same"]
    run = ["true"]
}
```

```console
$ voke check
Vokefile:2:5: error: output same is made by both c:a and c:b
```

```voke
rule a {
    in  = ["b.out"]
    out = ["a.out"]
    run = ["true"]
}

rule b {
    in  = ["a.out"]
    out = ["b.out"]
    run = ["true"]
}
```

```console
$ voke check
Vokefile:1:6: error: cycle: a -> b -> a
```

In a cycle, `A -> B` reads "A makes an input of B", as in [`voke graph`](output.md#graph).

## Command-line errors

These are errors of the command line rather than of the file. They have no place, and give exit
status 2:

```console
$ voke build flags=x
error: cannot override flags
$ voke build nope
error: unknown target: nope
```

The first means the `let` does not exist or its value is not a string. Their kinds are `override`,
`unknown-target`, `usage` (a bad option or command), `no-build-file` (no `Vokefile` here, or no `-f`
file), `no-last-build` (`voke last` before any build ended) and `io` (voke could not read or write
its state, the build file or the `--profile` file; exit status 4). A file named `.voke`, the build
file's name before it was `Vokefile`, is an `io` error too, because it is in the way of the state
directory `.voke/`. Rename it to `Vokefile`.
