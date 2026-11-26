{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.my.development.enable = lib.mkEnableOption "Software and embedded development";

  config = lib.mkIf config.my.development.enable {

    environment.systemPackages = with pkgs; [
      # Editors
      vscode

      # C and C++
      gcc
      clang
      clang-tools
      gdb
      lldb
      valgrind

      # Build systems
      gnumake
      cmake
      ninja
      meson
      pkg-config

      # Languages
      python3
      uv
      rustup
      go
      nodejs
      typescript

      # Embedded development
      arduino-ide
      arduino-cli
      platformio
      avrdude
      openocd
      dfu-util
      picocom
      minicom

      # Git utilities
      git-lfs
      lazygit

      # Development utilities
      jq
      yq-go
      ripgrep
      fd
      fzf
      shellcheck
      shfmt
      nil
      nixfmt
      strace
      ltrace

      # API development
      bruno
    ];

    users.users.${config.my.user.name}.extraGroups = [
      "dialout"
    ];

    services.udev.packages = with pkgs; [
      platformio-core
      openocd
    ];
  };
}
