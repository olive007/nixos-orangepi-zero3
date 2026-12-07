# The generic image: just enough to log in over SSH and take it from there.
# For your own machine, import module.nix into your own configuration instead
# (see the README).
{ pkgs, ... }:

{
  networking.hostName = "orangepi-zero3";

  # DHCP on every Ethernet interface.
  networking.useNetworkd = true;
  networking.useDHCP = false;
  systemd.network.networks."10-ethernet" = {
    matchConfig.Name = "en* eth*";
    networkConfig.DHCP = "yes";
  };

  # Same default login as the vendor's Orange Pi images, so it is easy to guess:
  # change the password with `passwd` right after the first login.
  users.users.orangepi = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    initialPassword = "orangepi";
  };

  services.openssh = {
    enable = true;
    settings.PermitRootLogin = "no";
  };

  environment.systemPackages = [
    pkgs.git # Fetch flakes and your own configuration.
    pkgs.vim # Edit files over SSH.
  ];

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # The board has no swap partition; compressed RAM swap helps Nix builds on 1-4 GB.
  zramSwap.enable = true;
  # Keep journald from filling the SD card.
  services.journald.settings.Journal.SystemMaxUse = "200M";

  system.stateVersion = "26.11";
}
