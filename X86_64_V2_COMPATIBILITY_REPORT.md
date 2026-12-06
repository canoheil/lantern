# Lantern Linux x86-64-v2 Compatibility — Investigation Report

**Target CPU:** Intel Core i3-2100 (Sandy Bridge) — x86-64-v2 capable
(SSE4.1, SSE4.2, AVX, POPCNT). **Not** capable of AVX2, FMA, BMI2 (x86-64-v3).
**Symptom:** Official Linux build aborts with `CPU ISA level is lower than required`.

---

## 1. Root cause (short version)

The message is **not** produced by Lantern's code and **not** by the Go runtime's
own micro-architecture check. It is emitted by **glibc**, which refuses to start
an executable whose ELF note (`NT_GNU_PROPERTY_TYPE_0`, property
`GNU_PROPERTY_X86_ISA_1_NEEDED`) declares the binary **requires the x86-64-v3**
instruction set. The binary is stamped with that requirement by the **build
environment's C toolchain**, not by Lantern's source and not by `GOAMD64`.

Lantern's Linux build runs on GitHub's `ubuntu-latest` runner. In the current
(late-2026) fleet that resolves to **Ubuntu 26.04**, which is configured with the
**`amd64v3` architecture variant**. On such a host:

* `gcc` defaults to `-march=x86-64-v3`, so any C/C++ compiled through CGO (and the
  Flutter C++ GUI shell) actually contains AVX2/FMA/BMI2 instructions.
* The glibc **startup objects** (`Scrt1.o`, `crt1.o`, `libc_nonshared.a`) shipped
  as the `amd64v3` variants carry the `x86-64-v3` ISA marker, and the linker copies
  that marker into **every** binary it links — including pure-Go CGO binaries that
  themselves contain no AVX2.

The marker alone is fatal: glibc validates it **before `main()`** and aborts on a
v2 CPU, regardless of whether the executed code paths ever use AVX2.

## 2. Evidence

This is a well-documented, recurring 2026 failure mode caused by the
`ubuntu-26.04` / `amd64v3` runner image. Representative, authoritative sources:

* **actions/setup-python #1390** — *"ubuntu-26.04 sets `APT::Architecture-Variants "amd64v3"`, so its gcc 15 defaults to `-march=x86-64-v3` and `libc.so.6` / `Scrt1.o` are the v3 builds… A plain `int main(void){return 0;}` built there also dies as Westmere"*.
* **go-sysmon PR #96** (verbatim) — *"Go built them for GOAMD64=v1. The requirement came from the C toolchain of the ubuntu-26.04 runner, which installs Ubuntu's amd64v3 packages: its gcc compiles for x86-64-v3 by default, so the cgo glue holds AVX instructions, and its glibc startup object (Scrt1.o) carries the x86-64-v3 marker the linker copies into every binary."*
* **ds4linux #18**, **plantuml #3003**, **signal-cli #2099** — identical root cause (too-new runner image stamps the v3 ELF note).

Confirmation on an affected binary:
```bash
readelf -n lanternd | grep -A1 'x86 ISA'
#   x86 ISA needed: x86-64-baseline, x86-64-v2, x86-64-v3   <-- the v3 entry kills it
```

## 3. Linux build pipeline (as inspected)

| Component | How it is built | CGO? | Why it is affected |
|---|---|---|---|
| `lantern` (Flutter GUI / "launcher") | `flutter build linux` → CMake → host clang/g++ | yes (C++) | C++ executable links the `amd64v3` `crt*.o` → v3 ELF note. **This is the binary that prints the error.** |
| `liblantern.so` | `make desktop-lib` → `go build -buildmode=c-shared` (tags `with_gvisor,with_quic,with_wireguard,with_utls,with_grpc`) | **yes** (`CGO_ENABLED=1`, `dart_api_dl` glue) | CGO links the `amd64v3` `Scrt1.o` → v3 ELF note; cgo glue also compiled `-march=x86-64-v3`. |
| `lanternd` | `make lanternd-linux-amd64` → `go build` with `CGO_ENABLED=1` | **yes** | Same as above. |

Relevant config found:
* `go.mod` declares `go 1.26.11`; **no `GOAMD64` is set anywhere** in `Makefile`,
  `release.yml`, or `build-linux.yml`. Go therefore defaults to `GOAMD64=v1`
  (x86-64-v1 codegen).
* `build-linux.yml` amd64 matrix runner = **`ubuntu-latest`** (arm64 correctly uses
  `ubuntu-24.04-arm`). `release.yml` calls this workflow.
* `Dockerfile` base = **`ubuntu:latest`** (also now resolves to 26.04/amd64v3).

## 4. Why it is NOT Go / `GOAMD64`

* Go's default `GOAMD64` is `v1`; the repo sets no other value, so Go codegen alone
  never emits AVX2/FMA/BMI2.
* Even if `GOAMD64=v3` were set, the standard Go runtime **runtime-dispatches** its
  optimized assembly (e.g. `memmove`, AES-GCM in `golang.org/x/crypto`,
  `klauspost/compress`, `minio/sha256-simd`). gVisor/sing-box/quic-go assembly is
  likewise CPUID-gated with scalar fallbacks. So changing `GOAMD64` does **not**
  remove the v3 ELF note — the note is stamped by the C linker's startup object,
  which is independent of `GOAMD64`. This is exactly why "do not assume `GOAMD64=v2`
  alone solves it" is correct.

## 5. Why it is NOT Lantern's source or third-party C dependencies

* `github.com/getlantern/radiance` (the core, pinned `de2b85ca3838`) is **pure Go**
  (438 `.go` files, **zero** `.c/.cc/.h/.s/.S` files).
* The only CGO in this repo is the trivial `dart_api_dl` FFI glue
  (`lantern-core/dart_api_dl/include/dart_api_dl.c`). There are **no** vendored C
  crypto/compression libraries and no `#cgo CFLAGS:-march=…` directives in the tree.
* The heavy SIMD work is in **Go assembly** (`gvisor`, `sing-box`, `quic-go`,
  `x/crypto`, `klauspost`, `minio/sha256-simd`) and is runtime-dispatched — safe on
  v2 when built with `GOAMD64≤v2`.

So the **only** non-Go native code in the Linux binaries is (a) the `dart_api_dl`
cgo glue, (b) the Flutter C++ runner shell, and (c) system libraries linked at
*load* time (not compiled into the shipped binary). None of these *sources* request
v3 — the v3 marker is imposed by the **build host's `amd64v3` toolchain**.

## 6. Exact source of AVX2 / FMA / BMI2

**The build environment, not the code.** On the `ubuntu-latest` (Ubuntu 26.04,
`amd64v3`) runner:

1. `gcc`/`g++` compile CGO glue and the Flutter C++ shell with
   `-march=x86-64-v3`, so the object code literally contains AVX2/FMA/BMI2
   instructions.
2. The `amd64v3` glibc startup object (`Scrt1.o` et al.) carries the
   `x86-64-v3` `GNU_PROPERTY_X86_ISA_1_NEEDED` note, which the linker embeds in the
   final ELF. glibc aborts before `main()` on a v2 CPU.

Because of (2), the binary is rejected even if (1) were somehow avoided.

## 7. The fix (two layers)

### Layer 1 — Build on a baseline toolchain (the necessary fix)
Pin the Linux build to a distribution whose default toolchain targets x86-64
**baseline** (Ubuntu 24.04, which is *not* `amd64v3` — confirmed by
setup-python #1390: "*24.04 is baseline for both*"). This removes the v3 `crt*.o`
marker and makes gcc emit baseline/v2 codegen.

* `build-linux.yml`: amd64 matrix runner `ubuntu-latest` → `ubuntu-24.04`.
* `Dockerfile`: `FROM ubuntu:latest` → `FROM ubuntu:24.04`.

### Layer 2 — Explicit v2 flags (defense-in-depth)
Guarantee v2 codegen regardless of host, and satisfy the stated requirement to apply
`GOAMD64=v2` / `-march=x86-64-v2` "where appropriate":

* `Makefile`: add `GOAMD64 ?= v2` and a `LINUX_CGO_ARCH_FLAGS ?= -march=x86-64-v2
  -mtune=generic`, applied to `liblantern.so` (via `desktop-lib`) and `lanternd`
  (linux-amd64). macOS/Windows builds are left untouched (their `CGO_ARCH_FLAGS`
  stays empty).
* `linux/CMakeLists.txt`: add `add_compile_options(-march=x86-64-v2 -mtune=generic)`
  gated to `x86_64` so the Flutter C++ launcher is also v2.

These two layers together ensure: no v3 ELF note (Layer 1) **and** no actual AVX2
instructions (Layer 2).

## 8. Verification

```bash
# 1. ELF note must NOT list x86-64-v3 / x86-64-v4
for b in build/linux/x64/release/bundle/lantern \
         bin/linux/liblantern.so bin/linux-amd64/lanternd; do
  echo "== $b =="; readelf -n "$b" | grep -i 'x86 ISA' || echo '  (no ISA note)'
done

# 2. No AVX2/FMA/BMI2 instructions actually present (v2 sanity)
objdump -d bin/linux-amd64/lanternd | grep -Ei 'vex|vfmadd|vbmi|vp?mul|vperm' | head

# 3. Start without the ISA error and without SIGILL (use QEMU to emulate a v2 CPU)
qemu-x86_64 -cpu Westmere build/linux/x64/release/bundle/lantern --version   # Westmere = x86-64-v2
# On the real i3-2100: lantern must start, lanternd must come up, liblantern.so
# must load, and a real connect/disconnect round trip must succeed.

# 4. Automated gate (added): make verify-cpu-baseline
```

A new `scripts/ci/verify_cpu_baseline.sh` + `make verify-cpu-baseline` target fails
the build if any bundled Linux binary demands > x86-64-v2, mirroring go-sysmon PR #96.

## 9. What was deliberately preserved

* No authentication, encryption, server-side checks, protocol, or VPN logic was
  touched. The change is purely a **codegen/toolchain** adjustment; networking,
  stealth (samizdat/radiance), and gVisor/WireGuard data paths are unchanged.
* No dependency was removed or stubbed. The build still pulls the same
  `radiance`/gVisor/sing-box/quic stack and produces the same `liblantern.so`,
  `lanternd`, and Flutter GUI — just compiled for the v2 baseline.

## 10. Limitations of this investigation (no fabrication)

* **No build was executed in this environment.** There is no Go toolchain installed
  and `go.dev` / `proxy.golang.org` (and GitHub tarball/`codeload` egress) are not
  reachable from the sandbox, so modules could not be downloaded and binaries could
  not be produced or inspected with `readelf`/`objdump` here. The diagnosis above is
  based on: (a) full static inspection of the repo's pipeline (Makefile, CI,
  Dockerfile, CMake), (b) inspection of `radiance` source via the GitHub API, and
  (c) the documented `ubuntu-26.04`/`amd64v3` behavior. The exact ELF-note output in
  §2 is the canonical signature to confirm on the real official binary.
* **Proprietary `app.env`** (1Password secret) is not required for this change; the
  ISA issue is independent of app configuration.
* Final binary-level verification (start on the i3-2100, daemon up, `liblantern.so`
  load, real VPN connect) must be run on a proper Linux build host with network access
  to the Go module proxy, using §8.

## 11. Files changed

* `Makefile` — `GOAMD64=v2` + `LINUX_CGO_ARCH_FLAGS` for Linux `liblantern.so` and
  `lanternd`; new `verify-cpu-baseline` target.
* `.github/workflows/build-linux.yml` — amd64 runner `ubuntu-latest` → `ubuntu-24.04`.
* `Dockerfile` — base `ubuntu:latest` → `ubuntu:24.04`.
* `linux/CMakeLists.txt` — baseline `-march=x86-64-v2` for the Flutter C++ launcher.
* `scripts/ci/verify_cpu_baseline.sh` — new ISA-baseline gate.
