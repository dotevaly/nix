{
  nixpkgs,
  inputs,
  commonModules,
}:

let
  inherit (nixpkgs) lib;

  entries = builtins.readDir ../hosts;

  directories = lib.filterAttrs (
    name: type: type == "directory" && builtins.pathExists (../hosts + "/${name}/default.nix")
  ) entries;

  systems = lib.mapAttrsToList (
    name: _:
    lib.nixosSystem {
      specialArgs = {
        inherit inputs;
      };

      modules = commonModules ++ [
        (../hosts + "/${name}")
      ];
    }
  ) directories;

  names = map (host: host.config.networking.hostName) systems;

in
assert lib.assertMsg (
  builtins.length names == builtins.length (lib.unique names)
) "Duplicate hostnames found in hosts/";

builtins.listToAttrs (
  map (host: {
    name = host.config.networking.hostName;
    value = host;
  }) systems
)
