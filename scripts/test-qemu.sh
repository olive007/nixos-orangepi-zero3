#!/usr/bin/env bash
# Boot-test the built SD image under QEMU (generic arm64 "virt" machine).
#
# QEMU cannot emulate the H618 board itself, so this uses QEMU's own U-Boot
# instead of the Orange Pi one. Everything after U-Boot comes from the image:
# extlinux.conf, kernel, initrd, root filesystem and systemd services.
# Needs Nix with aarch64-linux support. Without Nix: scripts/nix.sh scripts/test-qemu.sh
set -euo pipefail

timeout_s="${TIMEOUT:-900}"
repo=$(cd "$(dirname "$0")/.." && pwd)
out=$repo/out
mkdir -p "$out"

nix build "path:$repo#packages.aarch64-linux.sd-image" -o /tmp/sd
nix build "path:$repo#packages.aarch64-linux.uboot-qemu" -o /tmp/uboot
qemu=$(nix build --no-link --print-out-paths --inputs-from "path:$repo" 'nixpkgs#qemu^out')
openssh=$(nix build --no-link --print-out-paths --inputs-from "path:$repo" 'nixpkgs#openssh^out')

img=$(ls /tmp/sd/sd-image/*.img)
rm -f /tmp/disk.qcow2 "$out/serial.log" /tmp/ser.in /tmp/ser.out
mkfifo /tmp/ser.in /tmp/ser.out
"$qemu/bin/qemu-img" create -q -f qcow2 -F raw -b "$img" /tmp/disk.qcow2 8G

"$qemu/bin/qemu-system-aarch64" \
  -M virt -cpu cortex-a53 -smp 4 -m 2048 \
  -bios /tmp/uboot/u-boot.bin \
  -drive if=none,file=/tmp/disk.qcow2,id=hd -device virtio-blk-device,drive=hd \
  -netdev user,id=net0,hostfwd=tcp:127.0.0.1:2222-:22 -device virtio-net-device,netdev=net0 \
  -display none -serial pipe:/tmp/ser -monitor none &
qpid=$!
cat /tmp/ser.out > "$out/serial.log" &
exec 3>/tmp/ser.in
trap 'kill $qpid 2>/dev/null || true' EXIT
logged_in=0

start=$(date +%s)
result=FAIL
while (( $(date +%s) - start < timeout_s )); do
  if ! kill -0 $qpid 2>/dev/null; then echo "QEMU exited early"; break; fi
  # Once the login prompt shows, log in on the serial console and dump state.
  if (( ! logged_in )) && grep -q 'login:' "$out/serial.log" 2>/dev/null; then
    sleep 20
    printf 'orangepi\n' >&3; sleep 5; printf 'orangepi\n' >&3; sleep 10
    printf '%s\n' 'echo ==DIAG==; ip -br addr; networkctl --no-pager; systemctl is-active sshd systemd-networkd; systemctl --failed --no-pager; journalctl -b -u expand-root-partition --no-pager | tail -3; id; df -h /; echo ==END==' >&3
    logged_in=1
  fi
  if "$openssh/bin/ssh-keyscan" -p 2222 -T 30 127.0.0.1 2>/dev/null | grep -q ssh-ed25519; then
    grep -q 'login:' "$out/serial.log" && { result=PASS; break; }
    sshd_up=1
  fi
  if grep -qE 'Kernel panic|emergency mode|You are in emergency|Failed to mount|stage 1 failed|An error occurred in stage 1|No more bootdevs|RD image overlaps' "$out/serial.log" 2>/dev/null; then
    echo "Boot failure detected"; break
  fi
  sleep 5
done

# Give the serial-console diagnostics time to finish before QEMU is stopped.
for _ in $(seq 24); do
  grep -q '^==END==' "$out/serial.log" 2>/dev/null && break
  (( logged_in )) || break
  sleep 5
done
if [[ $result == FAIL ]]; then
  echo "--- verbose ssh-keyscan:"
  "$openssh/bin/ssh-keyscan" -v -p 2222 -T 60 127.0.0.1 2>&1 | tail -8 || true
fi
echo "--- elapsed $(( $(date +%s) - start ))s"
grep -aE 'U-Boot 20|Retrieving file|Starting kernel|Linux version|stage 1|stage 2|Reached target|sshd|login:' "$out/serial.log" | tr -d '\r' | head -40 || true
[[ $result == FAIL && ${sshd_up:-0} == 1 ]] && echo "(sshd answered, but no login prompt on the serial console)"
grep -a -A60 '^==DIAG==' "$out/serial.log" | tr -d '\r' | tail -60 || true
echo "RESULT: $result"
[[ $result == PASS ]]
