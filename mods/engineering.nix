{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.my.engineering.enable = lib.mkEnableOption "Electrical engineering applications";

  config = lib.mkIf config.my.engineering.enable {

    environment.systemPackages = with pkgs; [
      # Electronics
      kicad
      qucs-s
      ngspice
      pulseview
      sigrok-cli

      # Mathematics
      octave
      maxima
      gnuplot

      # Digital electronics and FPGA
      logisim-evolution
      gtkwave
      iverilog
      verilator
      yosys
      ghdl

      # Documentation and notes
      rnote
      xournalpp
      drawio
      inkscape
    ];

    services.udev.packages = with pkgs; [
      libsigrok
    ];
  };
}
