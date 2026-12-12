# A first build

A small project from start to finish: a build file, a first build, a change, the reasons voke gives, the
cache, a dry run and the graph.

The project renders the chapters of a book from Markdown-like text into HTML, one chapter at a time, and
joins them into one page. It needs only `sh` and `cat`.

## The project

```console
$ mkdir book && cd book
$ mkdir chapters tools
$ printf '# Snow\nIt fell all night.\n' > chapters/01-snow.md
$ printf '# Ice\nThe lake froze.\n' > chapters/02-ice.md
```

The renderer is a shell script in the project, `tools/render.sh` (made executable with `chmod +x`):

```sh title="tools/render.sh"
#!/bin/sh
# render.sh IN OUT: a heading line and paragraphs, as HTML.
{
    read -r title
    printf '<h1>%s</h1>\n' "${title#\# }"
    while read -r line; do
        printf '<p>%s</p>\n' "$line"
    done
} < "$1" > "$2"
```

And the build file, `Vokefile`:

```voke title="Vokefile"
# A small book: each chapter rendered on its own, then joined.
let title = "Winter"

rule chapter for src in glob("chapters/*.md") {
    let html = "build/" + stem(src) + ".html"
    in  = [src]
    out = [html]
    run = ["tools/render.sh", src, html]
}

rule book {
    in  = outputs("chapter")
    out = ["build/book.html"]
    run = ["sh", "-c", "{ printf '<title>%s</title>\\n' \"$1\"; shift; cat \"$@\"; } > build/book.html",
           "sh", title, outputs("chapter")]
}

rule all { in = ["build/book.html"] }
```

- `rule chapter for src in glob(...)` is one step per file the pattern finds: `chapter:chapters/01-snow.md`
  and `chapter:chapters/02-ice.md`.
- `outputs("chapter")` is every output of every instance of `chapter`, in order. Naming them as `book`'s
  inputs makes `book` run after them.
- `run` is a program and its arguments, run directly. There is no shell unless you ask for one, as `book`
  does; `title` and the chapter files reach the script as `$1`, `$2`, ... without being split or expanded.
- `all` has neither `run` nor `out`, so it is an alias for its inputs. It is also the target `voke build`
  brings up to date when no target is named.

## Build it

```console
$ voke build
== chapter:chapters/01-snow.md
== chapter:chapters/02-ice.md
== book
voke: 3 ran, 0 restored, 1 up to date
$ cat build/book.html
<title>Winter</title>
<h1>Snow</h1>
<p>It fell all night.</p>
<h1>Ice</h1>
<p>The lake froze.</p>
```

Each step that ran prints a block starting with `== NAME`, followed by what its command printed. The last
line counts the steps. Build again and nothing runs:

```console
$ voke build
voke: 0 ran, 0 restored, 4 up to date
```

## Change something

Edit a chapter and ask why things run:

```console
$ printf '# Ice\nThe lake froze solid.\n' > chapters/02-ice.md
$ voke build --explain
== chapter:chapters/02-ice.md
   because: input changed: chapters/02-ice.md
== book
   because: input changed: build/02-ice.html
voke: 2 ran, 0 restored, 2 up to date
```

The other chapter stays up to date. Changing a file's time (`touch`) changes nothing, because voke
compares contents. [When a step runs](../guide/decisions.md) lists every reason.

## Go back

Put the chapter back as it was:

```console
$ printf '# Ice\nThe lake froze.\n' > chapters/02-ice.md
$ voke build --explain
== chapter:chapters/02-ice.md (restored)
   because: input changed: chapters/02-ice.md
== book (restored)
   because: input changed: build/02-ice.html
voke: 0 ran, 2 restored, 2 up to date
```

Both steps had succeeded with exactly these inputs before, so voke wrote their earlier outputs back from
its cache (`.voke/` in the project) instead of running them.

## Ask before running

`-n` says what would run and why, and changes nothing. `NAME=VALUE` replaces a top-level `let`:

```console
$ voke build -n title=Spring
would run book: rule changed
voke: 1 would run, 3 up to date
```

## See the graph

```console
$ voke graph
digraph voke {
  "all";
  "book";
  "chapter:chapters/01-snow.md";
  "chapter:chapters/02-ice.md";
  "book" -> "all";
  "chapter:chapters/01-snow.md" -> "book";
  "chapter:chapters/02-ice.md" -> "book";
}
```

`voke graph | dot -Tsvg > graph.svg` draws it with Graphviz.

## A mistake

A build file is checked whole before anything runs. Misspell the rule name in the last line of `book`'s `run`, `outputs("chapters")`:

```console
$ voke check
Vokefile:15:25: error: undefined: chapters (outputs() needs a rule defined earlier)
```

The exit status is 3. [Build file errors](../reference/errors.md) lists every error voke reports.

Next: [the build file](../guide/build-file.md) in full.
