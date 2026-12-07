{
  description = "NixOS for the Orange Pi Zero 3: hardware module and flashable SD card image";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs =
    { self, nixpkgs }:
    let
      system = "aarch64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
    in
    {
      # Hardware support only; import it into your own NixOS configuration.
      nixosModules.default = ./module.nix;

      # The generic image published in the releases.
      nixosConfigurations.orangepi-zero3 = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          ./module.nix
          ./image.nix
        ];
      };

      packages.${system} = {
        sd-image = self.nixosConfigurations.orangepi-zero3.config.system.build.sdImage;
        default = self.packages.${system}.sd-image;
        # Generic QEMU U-Boot, used only by scripts/test-qemu.sh. Its default
        # initrd address sits right after the kernel, which is too tight for the
        # 6.18 kernel, so load the initrd higher up.
        uboot-qemu = pkgs.ubootQemuAarch64.override {
          extraConfig = ''
            CONFIG_USE_PREBOOT=y
            CONFIG_PREBOOT="setenv ramdisk_addr_r 0x50000000"
          '';
        };
      };

      formatter.${system} = pkgs.nixfmt-tree;
    };
}
