#!/usr/bin/env bash
# Write an image to the SD card and verify it by reading it back.
#
# Accepts a raw .img or a .img.zst. Refuses non-USB or oversized devices, and
# asks you to type the device name. Linux only; elsewhere use balenaEtcher.
# Usage: sudo ./flash-sdcard.sh /dev/sdX path/to/image.img[.zst]
set -euo pipefail

dev=${1:?usage: sudo $0 /dev/sdX image}
image=${2:?usage: sudo $0 /dev/sdX image}
[[ $EUID == 0 ]] || { echo "Run with sudo." >&2; exit 1; }
[[ -b $dev && $(lsblk -dno TYPE "$dev") == disk ]] || { echo "$dev is not a whole disk." >&2; exit 1; }
[[ -f $image ]] || { echo "No such image: $image" >&2; exit 1; }

size=$(blockdev --getsize64 "$dev")
tran=$(lsblk -dno TRAN "$dev" | tr -d ' ')
if [[ $tran != usb ]] || (( size > 1100 * 1000**3 )); then
  echo "$dev does not look like the SD card (transport '$tran', $((size / 1000**3)) GB)." >&2
  exit 1
fi
if lsblk -no MOUNTPOINTS "$dev" | grep -q .; then
  echo "A partition on $dev is mounted; unmount it first." >&2; exit 1
fi

if [[ $image == *.zst ]]; then
  command -v zstd >/dev/null || { echo "Install zstd to flash a .zst image." >&2; exit 1; }
  img_size=$(zstd -lv "$image" 2>/dev/null | awk '/Decompressed Size/ {gsub(/[(),]/,""); print $(NF-1)}')
  read_image() { zstd -dcq "$image"; }
else
  img_size=$(stat -c %s "$image")
  read_image() { cat "$image"; }
fi
[[ $img_size =~ ^[0-9]+$ ]] || { echo "Could not determine the image size." >&2; exit 1; }
(( img_size <= size )) || { echo "Image ($img_size bytes) is larger than $dev ($size bytes)." >&2; exit 1; }

echo
lsblk -o NAME,SIZE,FSTYPE,LABEL,MODEL "$dev"
echo
echo "This ERASES $dev and writes $(basename "$image") ($((img_size / 1024**2)) MiB)."
read -rp "Type the device name ($(basename "$dev")) to continue: " answer
[[ $answer == "$(basename "$dev")" ]] || { echo "Aborted."; exit 1; }

want=$(read_image | sha256sum | cut -d' ' -f1)
wipefs -aq "$dev"
read_image | dd of="$dev" bs=4M iflag=fullblock oflag=direct conv=fsync status=progress
sync
blockdev --flushbufs "$dev"

echo "== Verifying (reading the card back)"
echo 3 > /proc/sys/vm/drop_caches
got=$(head -c "$img_size" "$dev" | sha256sum | cut -d' ' -f1)
if [[ $got != "$want" ]]; then
  echo "VERIFY FAILED: the card does not match the image." >&2; exit 1
fi
echo "Card verified ($want)."
echo "Done. You can remove the card."
