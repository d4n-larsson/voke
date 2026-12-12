# The sandbox

A step with `sandbox = true` runs in a fresh directory that holds only its declared inputs, with only the
environment variables it names. A command that reads something it did not declare finds nothing; one that
writes something it did not declare fails.

```voke
rule bundle {
    in      = ["web/index.html", "web/app.js"]
    out     = ["dist/bundle.tar"]
    run     = ["tar", "-cf", "dist/bundle.tar", "web"]
    env     = ["PATH"]
    sandbox = true
}
```

## What the command sees

- A directory under `.voke/sandbox/`, created fresh, holding copies of its declared inputs at their
  project paths, and of its program if that is a file in the project, with their permissions.
  Nothing else is there except the empty directories of its outputs.
- Only the variables named in `env`. There is no `PATH` unless it is named; a program found along `PATH`
  is given to the command by its full path, so `run` still works without one.

## After the command

- A file the command created that is not a declared output fails the step with `undeclared output: P`,
  and so does an empty directory or a link it left that no declared path is in.
- A declared output it did not write fails it with `output not written: P`.
- Otherwise voke copies the declared outputs back into the project, with their permissions, and
  removes the directory.

```console
$ voke build -k --json litter
{"event":"step","name":"litter","status":"failed","reasons":["new"],"ms":2,"exit":0,"stdout":"","stderr":"","error":"undeclared output: extra.txt"}
```

## Limits

The sandbox keeps a command to the files it declares inside the project. It does not stop a command from
reading absolute paths such as `/etc` or from using the network. It checks the build's
declarations and is not a security boundary. A sandboxed step cannot have a `depfile` (its inputs are exactly
the declared ones).
