#!/usr/bin/env bash
# Run a command in a Nix container, for machines without Nix (WSL, macOS...).
#
# aarch64 builds on x86 need QEMU user emulation, registered once per boot:
#   docker run --privileged --rm tonistiigi/binfmt:qemu-v9.2.2 --install arm64
# Usage: scripts/nix.sh 'nix build path:.#packages.aarch64-linux.sd-image'
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"

exec docker run --rm -i \
  -v nix-store:/nix \
  -v "$repo":"$repo" -w "$repo" \
  -e NIX_CONFIG=$'experimental-features = nix-command flakes\nextra-platforms = aarch64-linux\nsandbox = false\nfilter-syscalls = false\nmax-jobs = auto\ncores = 0' \
  nixos/nix:2.28.3 bash -c "$*"
