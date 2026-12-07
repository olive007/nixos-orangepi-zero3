# NixOS on the Orange Pi Zero 3

A NixOS hardware module and a flashable SD card image for the
[Orange Pi Zero 3](http://www.orangepi.org/html/hardWare/computerAndMicrocontrollers/details/Orange-Pi-Zero-3.html)
(Allwinner H618).

- NixOS 26.11, mainline kernel (6.18 LTS) and mainline U-Boot, all from nixpkgs
- Boots from SD card; the root partition grows to fill the card on first boot
- Wired Ethernet with DHCP, SSH enabled
- Serial console on the debug UART (115200 baud)

Tested on a 4 GB board with wired Ethernet, headless. Wi-Fi, Bluetooth and
HDMI are not set up or tested.

## Use the image

1. Download `nixos-orangepi-zero3.img.zst` from the
   [releases](https://github.com/olive007/nixos-orangepi-zero3/releases).
2. Write it to an SD card with [balenaEtcher](https://etcher.balena.io/), or on
   Linux with [scripts/flash-sdcard.sh](scripts/flash-sdcard.sh), which
   verifies the card afterwards:

   ```sh
   sudo scripts/flash-sdcard.sh /dev/sdX nixos-orangepi-zero3.img.zst
   ```

3. Insert the card, plug in Ethernet and power. The first boot takes a couple
   of minutes. Find the board's address on your router (hostname
   `orangepi-zero3`) and log in:

   ```sh
   ssh orangepi@<address>
   ```

| User | Password |
| --- | --- |
| `orangepi` | `orangepi` |

This is the same default login as the vendor's images, so anyone on your
network can guess it: **change it with `passwd` right after the first login.**
`orangepi` can use `sudo`; root login over SSH is disabled.

## Use the module in your own configuration

The image is only a starting point. For a machine you keep, import the
hardware module into your own flake and build your own system:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    orangepi-zero3 = {
      # A commit or tag archive, so the pin never moves on its own.
      url = "https://github.com/olive007/nixos-orangepi-zero3/archive/<commit-or-tag>.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, orangepi-zero3, ... }: {
    nixosConfigurations.my-pi = nixpkgs.lib.nixosSystem {
      system = "aarch64-linux";
      modules = [
        orangepi-zero3.nixosModules.default
        ./configuration.nix
      ];
    };
  };
}
```

This repository uses Git's SHA-256 object format, which Nix cannot clone yet,
so `github:olive007/nixos-orangepi-zero3` and `git+https://` references fail.
Archive URLs like the one above work. Use a full commit hash or a tag rather
than `refs/heads/main`: a branch archive changes with every push and then no
longer matches your lock file.

On the board, switch to it with
`sudo nixos-rebuild switch --flake .#my-pi`. To flash a card with your own
configuration instead, build
`.#nixosConfigurations.my-pi.config.system.build.sdImage`.

## Build and test

With Nix on an aarch64 machine (or with aarch64 emulation):

```sh
nix build .#sd-image
```

Without Nix, [scripts/nix.sh](scripts/nix.sh) runs it in Docker; see the file
for the one-time emulation setup.

[scripts/test-qemu.sh](scripts/test-qemu.sh) boots the image in QEMU and checks
that it reaches the login prompt, grows its partition and answers on SSH. QEMU
cannot emulate the board itself, so U-Boot, the device tree and the onboard
Ethernet are only exercised on real hardware.

## How it boots

The H618 boot ROM reads U-Boot from the card at 8 KiB. U-Boot (nixpkgs'
`ubootOrangePiZero3`) reads `/boot/extlinux/extlinux.conf` from the root
partition and loads the kernel, the initrd and the board's device tree
(`sun50i-h618-orangepi-zero3.dtb`). [module.nix](module.nix) sets this up, and
works around a bug in nixpkgs' root-partition growth script.

## License

[MIT](LICENSE)
