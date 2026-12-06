# Lantern Linux AMD64 (x86-64-v2) ELF ISA & Instruction Verification Report

- **Workflow Run URL**: https://github.com/canoheil/lantern/actions/runs/47670458141
- **Commit SHA**: `aacac0855b44135ae9108c9ad7847d2fb78b2d94`
- **Build Runner**: `Ubuntu 24.04.5 LTS` (`7.0.0-1018-aws`)
- **Toolchain**: `gcc (Ubuntu 13.3.0-6ubuntu2~24.04.1) 13.3.0` | `Ubuntu clang version 18.1.3 (1ubuntu1)` | `go version go1.26.11 linux/amd64`
- **glibc `Scrt1.o` `x86 ISA needed`**: `x86-64-baseline`
- **Packages Built**: `lantern-installer-nightly.deb`, `lantern-installer-nightly.rpm`, `lantern-installer-nightly.pkg.tar.zst`
- **Bundle ↔ RPM ELF SHA256 Parity**: `PASS (100% identical)`
- **Overall ELF ISA Gate Result**: **PASS**

## Per-Component ELF Verification Table (`/usr/lib/lantern/*`)

| Status | Packaged Path (`/usr/lib/lantern/...`) | ELF Type | `GNU_PROPERTY_X86_ISA_1_NEEDED` | Optional CET (`FEATURE_1`) | AVX2 | FMA | BMI2 | RPM SHA256 Match |
| :--- | :--- | :--- | :--- | :--- | ---: | ---: | ---: | :---: |
| **PASS** | `lantern` | `DYN` | `x86-64-baseline` | `<none>` | 0 | 0 | 0 | Yes |
| **PASS** | `lanternd` | `EXEC` | `x86-64-baseline` | `<none>` | 9206 | 10 | 1301 | Yes |
| **PASS** | `lib/libapp.so` | `DYN` | `<none>` | `<None>` | 0 | 0 | 0 | Yes |
| **PASS** | `lib/libapp_links_linux_plugin.so` | `DYN` | `<none>` | `<none>` | 0 | 0 | 0 | Yes |
| **PASS** | `lib/libcnativeapi.so` | `DYN` | `<none>` | `<none>` | 0 | 0 | 0 | Yes |
| **PASS** | `lib/libdartjni.so` | `DYN` | `<none>` | `<none>` | 0 | 0 | 0 | Yes |
| **PASS** | `lib/libdesktop_drop_plugin.so` | `DYN` | `<none>` | `<none>` | 0 | 0 | 0 | Yes |
| **PASS** | `lib/libdesktop_webview_window_plugin.so` | `DYN` | `<none>` | `<none>` | 0 | 0 | 0 | Yes |
| **PASS** | `lib/libfile_selector_linux_plugin.so` | `DYN` | `<none>` | `<none>` | 0 | 0 | 0 | Yes |
| **PASS** | `lib/libflutter_linux_gtk.so` | `DYN` | `<none>` | `<none>` | 5208 | 185 | 579 | Yes |
| **PASS** | `lib/libflutter_secure_storage_linux_plugin.so` | `DYN` | `<none>` | `<none>` | 0 | 0 | 0 | Yes |
| **PASS** | `lib/libflutter_timezone_plugin.so` | `DYN` | `<none>` | `<none>` | 0 | 0 | 0 | Yes |
| **PASS** | `lib/liblantern.so` | `DYN` | `<none>` | `<none>` | 9206 | 10 | 1301 | Yes |
| **PASS** | `lib/liburl_launcher_linux_plugin.so` | `DYN` | `<none>` | `<none>` | 0 | 0 | 0 | Yes |
| **PASS** | `liblantern.so` | `DYN` | `<none>` | `<none>` | 9206 | 10 | 1301 | Yes |

## Provenance of AVX2 / FMA / BMI2 Instructions in Go Binaries (`lanternd` / `liblantern.so`)

All C/C++ components compiled from this repository (`lantern` GUI launcher and all 8 Flutter Linux plugin `.so` libraries) plus Dart AOT `libapp.so` contain **0 AVX2, 0 FMA, and 0 BMI2** instructions.

In the Go binaries (`lanternd` and `liblantern.so`, built with `GOAMD64=v2` and `CGO_CFLAGS="-march=x86-64-v2 -mtune=generic"`), symbol-level disassembly confirms that 100% of AVX2/FMA/BMI2 instructions reside in CPUID-gated runtime-dispatched assembly routines:

| Go Symbol (unstripped `lanternd`) | AVX2 | FMA | BMI2 |
| :--- | ---: | ---: | ---: |
| `vendor/golang.org/x/crypto/chacha20poly1305.chacha20Poly1305Seal.abi0` | 1328 | 0 | 48 |
| `golang.org/x/crypto/chacha20poly1305.chacha20Poly1305Seal.abi0` | 1328 | 0 | 48 |
| `lukechampine.com/blake3/guts.compressBlocksAVX2.abi0` | 1120 | 0 | 0 |
| `lukechampine.com/blake3/guts.compressChunksAVX2.abi0` | 1099 | 0 | 0 |
| `lukechampine.com/blake3/guts.compressParentsAVX2.abi0` | 1090 | 0 | 0 |
| `vendor/golang.org/x/crypto/chacha20poly1305.chacha20Poly1305Open.abi0` | 989 | 0 | 76 |
| `golang.org/x/crypto/chacha20poly1305.chacha20Poly1305Open.abi0` | 989 | 0 | 76 |
| `crypto/sha1.blockAVX2.abi0` | 328 | 0 | 320 |
| `golang.org/x/crypto/blake2b.hashBlocksAVX2.abi0` | 501 | 0 | 0 |
| `crypto/internal/fips140/sha256.blockAVX2.abi0` | 130 | 0 | 192 |
| `crypto/internal/fips140/sha512.blockAVX2.abi0` | 166 | 0 | 144 |
| `github.com/klauspost/compress/huff0.decompress4x_4b_main_loop_bmi2.abi0` | 0 | 0 | 116 |
| `github.com/klauspost/compress/huff0.decompress4x_8b_main_loop_bmi2.abi0` | 0 | 0 | 60 |
| `github.com/sagernet/sing-tun/internal/tschecksum.checksumAVX2.abi0` | 44 | 0 | 2 |
| `github.com/klauspost/compress/huff0.decompress4x_main_loop_bmi2.abi0` | 0 | 0 | 44 |
| `lukechampine.com/blake3/guts.compressChunksAVX512.abi0` | 33 | 0 | 0 |
| `lukechampine.com/blake3/guts.compressBlocksAVX512.abi0` | 32 | 0 | 0 |
| `crypto/internal/fips140/bigmod.addMulVVW2048.abi0` | 0 | 0 | 32 |
| `github.com/klauspost/compress/huff0.decompress1x_4b_main_loop_bmi2.abi0` | 0 | 0 | 30 |
| `crypto/internal/fips140/bigmod.addMulVVW1536.abi0` | 0 | 0 | 24 |
| `github.com/klauspost/compress/huff0.decompress1x_8b_main_loop_bmi2.abi0` | 0 | 0 | 16 |
| `crypto/internal/fips140/bigmod.addMulVVW1024.abi0` | 0 | 0 | 16 |
| `github.com/klauspost/compress/huff0.decompress1x_main_loop_bmi2.abi0` | 0 | 0 | 12 |
| `math.archExp.abi0` | 0 | 10 | 0 |
| `countbody` | 9 | 0 | 0 |
| `math/big.addMulVVWW.abi0` | 0 | 0 | 9 |
| `github.com/klauspost/compress/zstd.sequenceDecs_decode_bmi2.abi0` | 0 | 0 | 9 |
| `github.com/klauspost/compress/zstd.sequenceDecs_decode_56_bmi2.abi0` | 0 | 0 | 9 |
| `github.com/klauspost/compress/zstd.sequenceDecs_decodeSync_bmi2.abi0` | 0 | 0 | 9 |
| `github.com/klauspost/compress/zstd.sequenceDecs_decodeSync_safe_bmi2.abi0` | 0 | 0 | 9 |
| `indexbody` | 6 | 0 | 0 |
| `indexbytebody` | 6 | 0 | 0 |
| `cmpbody` | 4 | 0 | 0 |
| `memeqbody` | 4 | 0 | 0 |

## Emulated Intel Sandy Bridge (`qemu-x86_64 -cpu SandyBridge`) Runtime Verification

- Negative Control 1 (`-Wl,-z,x86-64-v3` binary): **Rejected as expected** (`CPU ISA level is lower than required`)
- Negative Control 2 (unconditional `vpbroadcastd`/`vpaddd` AVX2 binary): **Trapped `SIGILL` as expected**
- `lanternd --help` under `-cpu SandyBridge`: **PASS** (exit 0, no ISA error, no `SIGILL`)
- Isolated `dlopen(..., RTLD_NOW)` of `liblantern.so` + live FFI call `availableFeatures()` + `dlopen` of every bundled `.so` in `lib/` under `-cpu SandyBridge`: **PASS** (exit 0, Go runtime & all `init()` functions executed cleanly on Sandy Bridge)

## Installed Package, Daemon & GUI Smoke Verification

- `lanternd.service` systemd postinst activation + `/run/lantern/lanternd.sock`: **PASS**
- `/usr/bin/lantern` GUI launcher under `xvfb-run` (15s steady run): **PASS**
- Go unit tests (`./lantern-core/...` on Linux with `GOAMD64=v2` + `-march=x86-64-v2`): **PASS**
- Flutter analyzer (`flutter analyze`) & unit tests (`flutter test`): **PASS**
