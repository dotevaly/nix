{ config, lib, pkgs, ... }:

let
  user = config.my.user;
in
{
  boot.kernelPackages = lib.mkDefault pkgs.linuxPackages_latest;

  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      auto-optimise-store = true;
    };

    optimise = {
      automatic = true;
      dates = [ "weekly" ];
    };
  };

  programs.nh = {
    enable = true;
    flake = "${user.home}/nix";
    clean = {
      enable = true;
      dates = "daily";
      extraArgs = "--keep 2";
    };
  };

  nixpkgs.config.allowUnfree = true;

  time.timeZone = lib.mkDefault user.timezone;

  i18n.defaultLocale = lib.mkDefault user.locale;

  i18n.supportedLocales = lib.mkDefault (
    lib.unique (
      map (locale: "${locale}/UTF-8") [
        user.locale
        user.regionalLocale
        "en_US.UTF-8"
      ]
    )
  );

  i18n.extraLocaleSettings = lib.mkDefault {
    LC_ADDRESS = user.regionalLocale;
    LC_IDENTIFICATION = user.regionalLocale;
    LC_MEASUREMENT = user.regionalLocale;
    LC_MONETARY = user.regionalLocale;
    LC_NAME = user.regionalLocale;
    LC_NUMERIC = user.regionalLocale;
    LC_PAPER = user.regionalLocale;
    LC_TELEPHONE = user.regionalLocale;
    LC_TIME = user.regionalLocale;
  };

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
  };

  services.openssh = {
    enable = true;
    openFirewall = true;
    settings = {
      PasswordAuthentication = true;
      KbdInteractiveAuthentication = true;
      PermitRootLogin = "no";
    };
  };

  # Do not start sshd on boot; start manually with `sudo systemctl start sshd`
  systemd.services.sshd.wantedBy = lib.mkForce [ ];
}
