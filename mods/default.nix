{ config, lib, pkgs, ... }:

{
  imports = [
    ./core.nix
    ./secrets.nix
    ./standard.nix
    ./shell.nix
    ./audio.nix
    ./kde.nix
  ];
}
