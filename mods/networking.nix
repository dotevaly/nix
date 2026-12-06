{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.my.networking.enable = lib.mkEnableOption "Network administration and diagnostics";

  config = lib.mkIf config.my.networking.enable {

    networking.networkmanager.plugins = lib.optionals config.networking.networkmanager.enable [

      pkgs.networkmanager-openvpn

    ];

    environment.systemPackages = with pkgs; [
      # Network diagnostics
      nmap
      tcpdump
      mtr
      traceroute
      iperf3
      ethtool
      iproute2
      bind
      whois
      socat
      netcat-openbsd
      arp-scan

      # Bandwidth monitoring
      iftop
      nethogs
      bmon

      # Communication
      karere
      signal-desktop
      vesktop
      iamb

      # HTTP and TLS
      curl
      wget
      openssl
      httpie

      # Remote administration
      openssh
      mosh
      remmina
      freerdp
      rsync
      rclone

      # VPN tools
      wireguard-tools
      openvpn
      eduvpn-client
      tailscale

      # Terminal utilities
      tmux
      (btop.override {
        cudaSupport = builtins.elem "nvidia" config.services.xserver.videoDrivers;
      })
      # IRC
      weechat
      irssi

      # Hardware and serial
      usbutils
      pciutils
      lshw
    ];

    programs.wireshark = {
      enable = true;
      package = pkgs.wireshark;
    };

    users.users.${config.my.user.name}.extraGroups = [
      "wireshark"
    ];
  };
}
