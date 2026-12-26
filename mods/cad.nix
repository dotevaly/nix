{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.my.cad.enable = lib.mkEnableOption "CAD and 3D printing applications";

  config = lib.mkIf config.my.cad.enable {
    my.flatpak.enable = lib.mkDefault true;

    services.flatpak.packages = [
      "com.bambulab.BambuStudio"
    ];

    environment.systemPackages = with pkgs; [
      # CAD
      freecad
      openscad
      blender
      solidcraft

      # Slicers
      orca-slicer
      prusa-slicer

      # Mesh manipulation
      meshlab
    ];
  };
}
