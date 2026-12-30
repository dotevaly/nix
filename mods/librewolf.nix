{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.my.librewolf.enable = lib.mkEnableOption "Custom LibreWolf configuration";

  config = lib.mkIf config.my.librewolf.enable {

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

            # Bitwarden handles passwords
            "signon.rememberSignons" = false;

            # Disable sponsored content
            "browser.newtabpage.activity-stream.showSponsored" = false;
            "browser.newtabpage.activity-stream.showSponsoredTopSites" = false;
          };

          userChrome = builtins.readFile ./librewolf/userChrome.css;
        };
      };
    };
  };
}
