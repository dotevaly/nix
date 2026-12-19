{ config, lib, pkgs, ... }:

{
  options.my.shell.enable =
    lib.mkEnableOption "Standard shell environment";

  config = lib.mkIf config.my.shell.enable {

    # System packages
    environment.systemPackages = with pkgs; [
      git
      wget
      curl
      nixfmt
      openssh
      tree
    ];

    # Enable ZSH as the login shell
    programs.zsh.enable = true;
    users.users.${config.my.user.name}.shell = pkgs.zsh;

    # Use Bitwarden rather than the native SSH agent
    programs.ssh.startAgent = false;

    # User environment
    home-manager.users.${config.my.user.name} = {

      home.packages = with pkgs; [
        hyfetch
        fastfetch
      ];

      home.sessionVariables = {
        EDITOR = "nvim";
        VISUAL = "nvim";
        SSH_AUTH_SOCK = "$HOME/.bitwarden-ssh-agent.sock";
      };

      # Neovim
      programs.neovim = {
        enable = true;
        defaultEditor = true;
        viAlias = true;
        vimAlias = true;
      };

      # ZSH
      programs.zsh = {
        enable = true;
        enableCompletion = true;

        autosuggestion.enable = true;

        oh-my-zsh = {
          enable = true;
          theme = "darkblood";

          plugins = [
            "sudo"
          ];
        };

        shellAliases = {
          suvi = "sudo nvim";
          ll = "ls -lah";
	        utgcc = "gcc -std=c99 -Wall -Werror -lm -o";
          umfam="echo 0 | sudo tee /sys/devices/platform/hp-wmi/hwmon/hwmon*/pwm1_enable > /dev/null";
          umfaa="echo 2 | sudo tee /sys/devices/platform/hp-wmi/hwmon/hwmon*/pwm1_enable > /dev/null";
        };

        initContent = ''
          export SSH_AUTH_SOCK="$HOME/.bitwarden-ssh-agent.sock"

          hyfetch
        '';
      };

    };

  };
}
