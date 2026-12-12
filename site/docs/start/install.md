# Installing voke

voke is one executable, built from its vo source with the vo toolchain. It runs on Linux.

## Prerequisites

- Linux (x86-64, ARM64 or RISC-V 64, wherever vo runs).
- The vo toolchain, 0.25.0 or later (see [installing vo](https://d4n-larsson.github.io/volang/start/install/)).
- `sh` on the `PATH`. voke runs every command through it (without letting it parse anything), and the
  commands in your build files need whatever programs they name.

## Build

```console
$ git clone https://github.com/d4n-larsson/voke.git
$ cd voke
$ make
vo build src/main.vo -o voke
built voke: 17 files, 13424131 bytes
```

The result, `./voke`, holds the whole program and needs neither vo nor the source tree to run. Put it on
your `PATH`:

```console
$ install -m 755 voke ~/.local/bin/voke
$ voke check
error: no build file Vokefile here (-f FILE names another)
```

That is the expected answer outside a project, because voke looks for a build file named `Vokefile` in the
current directory.

## Check it

```console
$ make test
```

builds voke and runs its unit and acceptance tests (`vo test src/main.vo`), about 90 tests that take
about 25 seconds. The acceptance tests write projects under `tmp/` and run the built `./voke` in them.

Next: [a first build](first-build.md).
