{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.my.virtualisation;
in
{
  options.my.virtualisation = {
    enable = lib.mkEnableOption "Virtualisation and container support";

    libvirt.enable = lib.mkEnableOption "QEMU, KVM and libvirt";

    containers.enable = lib.mkEnableOption "Rootless Podman containers";
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [

      (lib.mkIf cfg.libvirt.enable {
        virtualisation.libvirtd = {
          enable = true;

          qemu = {
            package = pkgs.qemu_kvm;
            runAsRoot = false;

            swtpm.enable = true;
          };
        };

        programs.virt-manager.enable = true;
        virtualisation.spiceUSBRedirection.enable = true;

        users.users.${config.my.user.name}.extraGroups = [
          "libvirtd"
          "kvm"
        ];

        environment.systemPackages = with pkgs; [
          virt-viewer
          swtpm
          virtio-win
          spice-gtk
          libguestfs
        ];
      })

      (lib.mkIf cfg.containers.enable {
        virtualisation.containers.enable = true;

        virtualisation.podman = {
          enable = true;
          dockerCompat = true;

          defaultNetwork.settings = {
            dns_enabled = true;
          };
        };

        environment.systemPackages = with pkgs; [
          podman-compose
          distrobox
          buildah
          skopeo
        ];
      })

    ]
  );
}
