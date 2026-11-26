{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.my.librewolf.enable = lib.mkEnableOption "Custom LibreWolf configuration";

  config = lib.mkIf config.my.librewolf.enable {

    fonts.packages = with pkgs; [
      noto-fonts
    ];

    home-manager.users.${config.my.user.name} = {
      programs.librewolf = {
        enable = true;

        policies = {
          ExtensionSettings = import ./librewolf/extensions.nix;
        };

        profiles.default = {
          id = 0;
          isDefault = true;

          settings = {
            # Custom CSS
            "toolkit.legacyUserProfileCustomizations.stylesheets" = true;

            # Dark appearance
            "extensions.activeThemeID" = "firefox-compact-dark@mozilla.org";

            "browser.theme.content-theme" = 0;
            "browser.theme.toolbar-theme" = 0;
            "layout.css.prefers-color-scheme.content-override" = 0;

            # Mandatory monospace fonts
            "browser.display.use_document_fonts" = 0;
            "font.default.x-western" = "monospace";
            "font.name.serif.x-western" = "Noto Sans Mono";
            "font.name.sans-serif.x-western" = "Noto Sans Mono";
            "font.name.monospace.x-western" = "Noto Sans Mono";
            "font.size.variable.x-western" = 14;
            "font.size.fixed.x-western" = 14;

            # Bitwarden handles passwords
            "signon.rememberSignons" = false;

            # Disable sponsored content
            "browser.newtabpage.activity-stream.showSponsored" = false;
            "browser.newtabpage.activity-stream.showSponsoredTopSites" = false;
          };

          userChrome = builtins.readFile ./librewolf/userChrome.css;

          userContent = builtins.readFile ./librewolf/userContent.css;
        };
      };
    };
  };
}
