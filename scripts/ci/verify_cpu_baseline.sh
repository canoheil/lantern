#!/usr/bin/env bash
#
# verify_cpu_baseline.sh — gate against ELF binaries requiring > x86-64-v2.
#
# GitHub's `ubuntu-latest` runner (Ubuntu 26.04, `amd64v3` variant) compiles C/C++
# with `-march=x86-64-v3` and links glibc startup objects (Scrt1.o) whose
# `GNU_PROPERTY_X86_ISA_1_NEEDED` note demands `x86-64-v3`. glibc then refuses to
# start the binary on an x86-64-v2 CPU ("CPU ISA level is lower than required").
#
# This script inspects ELF files (or recursively all regular ELF files under any
# directory argument) and fails if any x86-64 ELF declares an `x86 ISA needed`
# level outside the x86-64-v2 allowlist (`x86-64-baseline`, `x86-64-v2`).
#
# Usage: verify_cpu_baseline.sh <file-or-dir> [<file-or-dir> ...]

set -euo pipefail

if [ "$#" -lt 1 ]; then
  echo "usage: $0 <file-or-dir> [<file-or-dir> ...]" >&2
  exit 2
fi

if ! command -v readelf >/dev/null 2>&1; then
  echo "verify_cpu_baseline: ERROR: readelf not found (install binutils)" >&2
  exit 1
fi

fail=0
checked=0

# Only these ISA levels are supported by x86-64-v2 (Sandy Bridge) CPUs.
is_allowed_isa() {
  case "$1" in
    x86-64-baseline|x86-64-v2) return 0 ;;
    *) return 1 ;;
  esac
}

inspect_file() {
  local f="$1"
  [ -f "$f" ] || return 0

  # Fast check for ELF magic (\x7fELF) before invoking readelf.
  local magic
  magic="$(od -An -tx1 -N4 "$f" 2>/dev/null | tr -d ' \t\n')" || true
  if [ "$magic" != "7f454c46" ]; then
    return 0
  fi

  local hdr
  if ! hdr="$(LC_ALL=C readelf -h "$f" 2>/dev/null)"; then
    echo "FAIL (corrupt ELF):   $f"
    fail=1
    return 0
  fi

  checked=$((checked + 1))

  local machine
  machine="$(printf '%s\n' "$hdr" | sed -n 's/^[[:space:]]*Machine:[[:space:]]*//p' | head -n1)"
  if [ "$machine" != "Advanced Micro Devices X86-64" ]; then
    echo "OK   (non-x86_64: $machine): $f"
    return 0
  fi

  # Extract every `x86 ISA needed: ...` list from NT_GNU_PROPERTY_TYPE_0.
  # Note: readelf prints either:
  #   `      Properties: x86 ISA needed: x86-64-baseline, x86-64-v3`
  # or (when preceded by `x86 feature: IBT, SHSTK`):
  #   `\tx86 ISA needed: x86-64-baseline, x86-64-v3`
  # Using sed `s/.*x86 ISA needed:[[:space:]]*//p` handles both forms cleanly.
  local notes note
  notes="$(LC_ALL=C readelf -n "$f" 2>/dev/null || true)"
  note="$(printf '%s\n' "$notes" | sed -n 's/.*x86 ISA needed:[[:space:]]*//p' | paste -sd, -)"

  if [ -z "$note" ]; then
    echo "OK   (no ISA note):   $f"
    return 0
  fi

  local bad_found=""
  local p lvl
  IFS=',' read -ra parts <<< "$note"
  for p in "${parts[@]}"; do
    lvl="$(printf '%s' "$p" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    [ -z "$lvl" ] && continue
    if ! is_allowed_isa "$lvl"; then
      bad_found="${bad_found:+$bad_found, }$lvl"
    fi
  done

  if [ -n "$bad_found" ]; then
    echo "FAIL (requires $bad_found): $f  [x86 ISA needed: $note]"
    fail=1
  else
    echo "OK   (max v2):        $f  [x86 ISA needed: $note]"
  fi
}

for arg in "$@"; do
  if [ ! -e "$arg" ]; then
    echo "FAIL (missing path):  $arg" >&2
    fail=1
    continue
  fi
  if [ -d "$arg" ]; then
    while IFS= read -r -d '' entry; do
      inspect_file "$entry"
    done < <(find "$arg" -type f -print0 | sort -z)
  else
    inspect_file "$arg"
  fi
done

if [ "$checked" -eq 0 ]; then
  echo "verify_cpu_baseline: FAILED — no ELF binaries were found to inspect." >&2
  exit 1
fi

if [ "$fail" -ne 0 ]; then
  echo "verify_cpu_baseline: FAILED — one or more binaries require an ISA level above x86-64-v2." >&2
  echo "Build on Ubuntu 24.04 (non-amd64v3) and set GOAMD64=v2 + -march=x86-64-v2." >&2
  exit 1
fi
echo "verify_cpu_baseline: PASS — all $checked ELF binaries are x86-64-v2 compatible."
