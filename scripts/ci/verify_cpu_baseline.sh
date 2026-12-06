#!/usr/bin/env bash
#
# verify_cpu_baseline.sh — gate against x86-64-v3 / v4 ELF notes.
#
# GitHub's `ubuntu-latest` runner (Ubuntu 26.04, `amd64v3` variant) compiles C/C++
# with `-march=x86-64-v3` and links glibc startup objects whose
# `GNU_PROPERTY_X86_ISA_1_NEEDED` note demands x86-64-v3. glibc then refuses to
# start the binary on an x86-64-v2 CPU ("CPU ISA level is lower than required").
#
# This script fails if any inspected ELF binary declares a required ISA level
# above x86-64-v2. It does NOT run the binaries; it only inspects ELF notes.
#
# Usage: verify_cpu_baseline.sh <file> [<file> ...]

set -euo pipefail

if ! command -v readelf >/dev/null 2>&1; then
  echo "verify_cpu_baseline: readelf not found; skipping (install binutils)" >&2
  exit 0
fi

fail=0
# ISA levels strictly above the x86-64-v2 baseline we support.
declare -A BAD=( ["x86-64-v3"]=1 ["x86-64-v4"]=1 )

inspect() {
  local f="$1"
  [ -e "$f" ] || { echo "SKIP (missing): $f"; return; }
  # Only ELF objects carry these notes.
  local magic
  magic=$(head -c 4 "$f" 2>/dev/null | tr -d '\0') || true
  if [ "$magic" != "ELF" ] && ! readelf -h "$f" >/dev/null 2>&1; then
    echo "SKIP (not ELF): $f"
    return
  fi
  local note
  note=$(readelf -n "$f" 2>/dev/null | awk -F': ' '/x86 ISA needed/{print $2}')
  if [ -z "$note" ]; then
    echo "OK   (no ISA note): $f"
    return
  fi
  local bad_found=""
  local lvl
  IFS=',' read -ra parts <<< "$note"
  for p in "${parts[@]}"; do
    lvl="$(echo "$p" | tr -d ' \t')"
    if [ -n "${BAD[$lvl]:-}" ]; then
      bad_found="$bad_found $lvl"
    fi
  done
  if [ -n "$bad_found" ]; then
    echo "FAIL (requires$bad_found): $f  [note: $note]"
    fail=1
  else
    echo "OK   (max v2):        $f  [note: $note]"
  fi
}

for arg in "$@"; do
  inspect "$arg"
done

if [ "$fail" -ne 0 ]; then
  echo "verify_cpu_baseline: FAILED — a binary requires an ISA level above x86-64-v2." >&2
  echo "Build on Ubuntu 24.04 (non-amd64v3) and/or set GOAMD64=v2 + -march=x86-64-v2." >&2
  exit 1
fi
echo "verify_cpu_baseline: PASS — all inspected binaries are x86-64-v2 compatible."
