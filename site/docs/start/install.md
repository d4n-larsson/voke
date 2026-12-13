# Installing voke

voke is one executable, and it runs on Linux. Download a release, or build it from its vo source.

## Download

Each [release](https://github.com/d4n-larsson/voke/releases) has a statically linked executable for
x86-64 Linux, `voke-linux-x86_64`, and one for ARM64 Linux, `voke-linux-aarch64`. Neither needs vo or the
source tree. On ARM64, write `aarch64` for `x86_64` below:

```console
$ curl -fLO https://github.com/d4n-larsson/voke/releases/latest/download/voke-linux-x86_64
$ curl -fLO https://github.com/d4n-larsson/voke/releases/latest/download/voke-linux-x86_64.sha256
$ sha256sum -c voke-linux-x86_64.sha256
voke-linux-x86_64: OK
$ install -m 755 voke-linux-x86_64 ~/.local/bin/voke
$ voke check
error: no build file Vokefile here (-f FILE names another)
```

That is the expected answer outside a project, because voke looks for a build file named `Vokefile` in the
current directory. voke also needs `sh` on the `PATH`, because it runs every command through it (without letting it
parse anything). Beyond that, the commands in your build files need whatever programs they name.

## Build from source

On RISC-V, or to change voke, build it. You need:

- Linux (x86-64, ARM64 or RISC-V 64, wherever vo runs).
- The vo toolchain, 0.26.0 or later (see [installing vo](https://d4n-larsson.github.io/volang/start/install/)).

```console
$ git clone https://github.com/d4n-larsson/voke.git
$ cd voke
$ make
vo build src/main.vo -o voke
built voke: 17 files, 13424131 bytes
$ install -m 755 voke ~/.local/bin/voke
```

The result, `./voke`, holds the whole program, like the release executable.

## Check it

```console
$ make test
```

builds voke and runs its unit and acceptance tests (`vo test src/main.vo`), about 90 tests that take
about 25 seconds. The acceptance tests write projects under `tmp/` and run the built `./voke` in them.

Next: [a first build](first-build.md).
