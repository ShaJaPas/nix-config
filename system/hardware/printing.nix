{ pkgs, ... }:

let
  hplipWithPlugin = pkgs.hplipWithPlugin.overrideAttrs (old: {
    srcs = [
      (builtins.elemAt old.srcs 0)
      (pkgs.fetchurl {
        name = "hplip-3.26.6-plugin.run";
        url = "https://www.openprinting.org/download/printdriver/auxfiles/HP/plugins/hplip-3.26.6-plugin.run";
        hash = "sha256-u4MHEr+sxFZ+hxRSLxNZp0nfNEeGJWyFE+3t8+lFUyU=";
      })
    ];
  });
in
{
  # Enable printing
  services = {
    printing = {
      enable = true;
      drivers = [ hplipWithPlugin ];
    };
    avahi = {
      enable = true;
      nssmdns4 = true;
      # openFirewall = true;
    };
  };
}
