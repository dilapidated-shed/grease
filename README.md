# grease

A language to smooth the friction between things that come in contact with one another ("shell"), based on Oils/YSH and thickened with Grease-specific changes.

Grease is currently the working Oils/YSH-derived implementation and reference predecessor to `ish`. `ish` is a separate descendant intended to be written in Odriç; it is not a rename of this source tree and it does not make Grease depend on Odriç.

The implementation includes readable boolean operators and [native libc actions](docs/NATIVE-LIBC.md). The [sensor command](commands/sensors/README.md) and accelerometer inspection example are separate consumers; their evidence does not establish compiler-generated or current whole-runtime physical acceptance.

See [`docs/CURRENT-GREASE.md`](docs/CURRENT-GREASE.md) for the language boundary and historical reconciliation of branches, experiments, and receipts.

## Source

The Grease implementation is pinned under [`source/`](source) as a git submodule of [`dilapidated-shed/oils`](https://github.com/dilapidated-shed/oils). The gitlink in each Grease revision is the authoritative source pin; the branch hint `d/ysh-first-slice` identifies the development line. The [receipt workflow](.github/workflows/grease-receipt.yml) verifies and records the exact gitlink before building and running it.

Clone with submodules to obtain the complete source tree.

```sh
git clone --recurse-submodules https://github.com/dilapidated-shed/grease.git
```

Keeping the Oils-derived tree as a pinned submodule avoids copying the full upstream repository while giving Grease one stable, reproducible source location for CI and local builds.

## Native D on Linux x86-64

From a clean checkout on glibc Linux, choose an empty absolute directory
outside the checkout. The following commands use `/tmp/grease-package`.
Install Git, GNU Make, binutils, a C build environment, LDC, CMake, gawk
and readline headers. The [Linux workflow](.github/workflows/linux-d.yml)
lists the Ubuntu packages.

```sh
make -f host/linux-d.mk package OUTPUT=/tmp/grease-package
make -s -f host/linux-d.mk verify OUTPUT=/tmp/grease-package
/tmp/grease-package/bin/grease host/qualify.grease /tmp/grease-package
/tmp/grease-package/bin/grease -c 'var answer = 6 * 7; write -- "grease=$answer"'
```

The first command fetches three Git commits from [the compiler lock](host/toolchain.mk).
LDC bootstraps Icky DMD. Icky builds druntime, Phobos and the D sources
archived from the recorded Oils commit. A private build directory under
`TMPDIR` (default `/tmp`) uses about 300 MiB. Use an absolute scratch path
without spaces or shell metacharacters. A failed bootstrap leaves the directory
named in the log for inspection. Success removes it.

The Linux job builds twice on one runner with different scratch paths. It
compares executable bytes and every packaged file digest, then normalizes
tar member order, ownership, modes and timestamps. This checks the installed
files for one revision and host toolchain. Other systems can link different
runtime objects. The package receipt changes on each Grease revision.

Both `bin/grease` and `bin/ysh` name the same executable. Preserve the hard link
with tar or `cp -a`. The receipt in `receipts/build.tsv` binds its SHA-256 to
the Grease, Oils, compiler and runtime revisions. Offline verification checks
the file inventory, links, checksums and receipt against the checkout without
executing the package. Checksums detect corruption. For downloaded builds,
verify the archive digest against a trusted successful run before executing it.

Qualification checks the actual size and allocated blocks after fallocate,
the entire 4096-byte mapped page after synchronization, and both success
and missing-field rejection for the accelerometer consumer. The recorded
[fixture](host/accelerometer.tsv) is stdout from the
[inspection producer](https://github.com/Ashtray-Archer/utilities-android-phone-user/blob/c8e148889645113040f243d5d3c6801274eae3f1/accelerometer/tests/inspection_fixture.c).
The check also corrupts a private copy and rejects a rehashed wrong source pin.

The D interpreter is partial. See the [active failure replay](https://github.com/dilapidated-shed/oils/blob/ff4519fd2f2b0a09a2e6b0a1030bea9a924cab82/ysh/d/qualification/semantic-replay.md). The existing C++ oracle runs separately.
The phone and tablet jobs still build C++. This package makes no Android,
NetBSD, physical-device or managed host qualification claim.
