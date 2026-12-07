# NixOS hardware support for the Orange Pi Zero 3 (Allwinner H618): boot
# loader, kernel and a bootable SD card layout. Import it from any NixOS
# configuration; `config.system.build.sdImage` is then a flashable image.
#
# U-Boot (SPL + ATF + U-Boot proper) is written raw at 8 KiB, where the H618
# boot ROM looks for it. U-Boot then reads extlinux.conf from the root
# partition and picks the board device tree itself (fdtfile is set by
# orangepi_zero3_defconfig), so the same image also boots under QEMU's
# generic U-Boot for testing.
{
  config,
  lib,
  pkgs,
  modulesPath,
  ...
}:

let
  uboot = pkgs.ubootOrangePiZero3;
in
{
  imports = [ "${modulesPath}/installer/sd-card/sd-image.nix" ];

  boot.loader.grub.enable = false;
  boot.loader.generic-extlinux-compatible.enable = true;

  boot.kernelPackages = pkgs.linuxPackages;
  # ttyAMA0 is QEMU's UART (ignored on the board); ttyS0 is the Orange Pi debug UART.
  boot.kernelParams = [
    "console=tty0"
    "console=ttyAMA0,115200"
    "console=ttyS0,115200n8"
  ];
  boot.initrd.availableKernelModules = [
    "sunxi-mmc"
    # Only needed to boot-test the image in QEMU.
    "virtio_pci"
    "virtio_blk"
    "virtio_net"
  ];

  image.baseName = lib.mkDefault "nixos-orangepi-zero3";

  sdImage = {
    compressImage = false;
    # The boot ROM reads U-Boot from the start of the card; keep the small
    # unused FAT partition well clear of it.
    firmwarePartitionOffset = 8;
    firmwareSize = 16;
    populateFirmwareCommands = "";
    populateRootCommands = ''
      mkdir -p ./files/boot
      ${config.boot.loader.generic-extlinux-compatible.populateCmd} \
        -c ${config.system.build.toplevel} -d ./files/boot
    '';
    postBuildCommands = ''
      dd if=${uboot}/u-boot-sunxi-with-spl.bin of=$img bs=1024 seek=8 conv=notrunc
    '';
  };

  # The upstream script reads the partition number from padded `lsblk` output
  # ("2  "), which sfdisk rejects, so the root partition never grows. Read it
  # from sysfs instead.
  systemd.services.expand-root-partition.script = lib.mkForce ''
    rootPart=$(${pkgs.util-linux}/bin/findmnt -n -o SOURCE /)
    bootDevice=$(${pkgs.util-linux}/bin/lsblk -npo PKNAME "$rootPart")
    partNum=$(cat "/sys/class/block/$(basename "$rootPart")/partition")

    echo ",+," | ${pkgs.util-linux}/bin/sfdisk -N"$partNum" --no-reread "$bootDevice"
    ${pkgs.parted}/bin/partprobe
    ${pkgs.e2fsprogs}/bin/resize2fs "$rootPart"
  '';
}
