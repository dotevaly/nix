{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.my.fonts.enable = lib.mkEnableOption "Comprehensive desktop font collection";

  config = lib.mkIf config.my.fonts.enable {

    fonts = {
      enableDefaultPackages = true;
      fontDir.enable = true;

      packages =
        with pkgs;
        [
          # General purpose
          noto-fonts
          dejavu_fonts
          liberation_ttf
          freefont_ttf
          cantarell-fonts
          inter
          roboto
          roboto-mono
          roboto-slab
          open-sans
          lato
          montserrat
          poppins
          raleway
          source-sans
          source-serif
          merriweather
          ibm-plex

          # Microsoft and document compatibility
          corefonts
          carlito
          caladea
          gyre-fonts

          # Monospace and programming
          jetbrains-mono
          fira-code
          fira-code-symbols
          fira-mono
          fira-sans
          hack-font
          iosevka
          cascadia-code
          source-code-pro
          inconsolata
          julia-mono
          mononoki
          terminus_font
          victor-mono
          ubuntu-classic

          # International
          noto-fonts-cjk-sans
          noto-fonts-cjk-serif
          unifont

          # Emoji and symbols
          noto-fonts-color-emoji
          font-awesome
          material-design-icons
          material-symbols

          # Mathematics and technical documents
          stix-two
          lmodern
          newcomputermodern

        ]
        ++ builtins.filter lib.isDerivation (builtins.attrValues pkgs.nerd-fonts);

      fontconfig = {
        enable = true;

        defaultFonts = {
          serif = [
            "Noto Serif"
            "Noto Serif CJK SC"
          ];

          sansSerif = [
            "Noto Sans"
            "Noto Sans CJK SC"
          ];

          monospace = [
            "Noto Sans Mono"
            "JetBrainsMono Nerd Font Mono"
            "Noto Sans Mono CJK SC"
          ];

          emoji = [
            "Noto Color Emoji"
          ];
        };
      };
    };
  };
}
