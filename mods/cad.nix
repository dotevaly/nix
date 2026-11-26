{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.my.cad.enable = lib.mkEnableOption "CAD and 3D printing applications";

  config = lib.mkIf config.my.cad.enable {
    environment.systemPackages = with pkgs; [
      # CAD
      freecad
      openscad
      blender

      # Slicers
      bambu-studio
      orca-slicer
      prusa-slicer

      # Mesh manipulation
      meshlab
    ];
  };
}
