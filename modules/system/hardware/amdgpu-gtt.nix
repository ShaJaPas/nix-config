{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.my.hardware.amdgpu.gtt;
  inherit (lib)
    mkEnableOption
    mkOption
    types
    ;

  confPath = "/etc/modprobe.d/zz-my-amdgpu-gtt.conf";

  # Single calculator used by activation (Stage 2). GTT size is fixed at
  # amdgpu/ttm init — reboot required after the first switch that writes this.
  writeModprobe = pkgs.writeShellScript "my-amdgpu-gtt-modprobe" ''
    set -euo pipefail
    reserve_gib="$1"
    max_frac="$2"
    pool_frac="$3" # literal "none" → omit page_pool_size
    conf="$4"

    if [ "$pool_frac" = none ]; then
      pool_frac=
    fi

    # getconf lives in glibc.bin, not coreutils (that broke the first switch).
    page_size="$(${pkgs.glibc.bin}/bin/getconf PAGESIZE)"
    mem_kb="$(${pkgs.gawk}/bin/awk '/^MemTotal:/ { print $2; exit }' /proc/meminfo)"
    mem_pages=$(( mem_kb * 1024 / page_size ))
    reserve_pages="$(${pkgs.gawk}/bin/awk -v g="$reserve_gib" -v ps="$page_size" 'BEGIN { printf "%d", (g * 1024 * 1024 * 1024) / ps }')"
    frac_pages="$(${pkgs.gawk}/bin/awk -v m="$mem_pages" -v f="$max_frac" 'BEGIN { printf "%d", m * f }')"
    by_reserve=$(( mem_pages > reserve_pages ? mem_pages - reserve_pages : mem_pages / 2 ))
    pages=$frac_pages
    if [ "$by_reserve" -lt "$pages" ]; then
      pages=$by_reserve
    fi
    if [ "$pages" -lt 1 ]; then
      echo "my-amdgpu-gtt: computed pages_limit < 1, refusing" >&2
      exit 1
    fi

    {
      printf 'options ttm pages_limit=%s\n' "$pages"
      if [ -n "$pool_frac" ]; then
        pool_pages="$(${pkgs.gawk}/bin/awk -v p="$pages" -v f="$pool_frac" 'BEGIN { printf "%d", p * f }')"
        if [ "$pool_pages" -lt 1 ]; then
          echo "my-amdgpu-gtt: computed page_pool_size < 1, refusing" >&2
          exit 1
        fi
        printf 'options ttm page_pool_size=%s\n' "$pool_pages"
      fi
    } >"$conf"

    gi_bytes=$(( pages * page_size ))
    echo "my-amdgpu-gtt: MemTotal=''${mem_kb} KiB → pages_limit=''${pages} (~$(( gi_bytes / 1024 / 1024 / 1024 )) GiB) → $conf; reboot to resize GTT"
  '';

  amdgpuInitrdEnabled = lib.attrByPath [ "hardware" "amdgpu" "initrd" "enable" ] false config;
  amdgpuInInitrdModules = builtins.elem "amdgpu" config.boot.initrd.kernelModules;
in
{
  options.my.hardware.amdgpu.gtt = {
    enable = mkEnableOption ''
      Scale the AMD TTM/GTT ceiling from live MemTotal instead of the
      kernel default (~50% of RAM). Uses
      min(MemTotal × maxFraction, MemTotal − hostReserveGiB).
      Writes /etc/modprobe.d so ttm picks it up on the next module load
      (reboot). Does not work if amdgpu/ttm already load in the initrd —
      see the assertion.
    '';

    hostReserveGiB = mkOption {
      type = types.numbers.positive;
      default = 6;
      example = 8;
      description = ''
        GiB of system RAM to keep outside the GTT ceiling for the OS and
        desktop. Effective ceiling is
        min(MemTotal × maxFraction, MemTotal − hostReserveGiB).
      '';
    };

    maxFraction = mkOption {
      type = types.float;
      default = 0.90;
      example = 0.85;
      description = ''
        Hard cap as a fraction of MemTotal (0–1].
      '';
    };

    pagePoolFraction = mkOption {
      type = types.nullOr types.float;
      default = null;
      example = 0.5;
      description = ''
        If set (0–1], also write ttm.page_pool_size = pages_limit × this
        fraction (TTM keep-pool; can speed repeated large model loads).
        null (default) leaves page_pool_size untouched.
      '';
    };
  };

  config = {
    assertions = [
      {
        assertion = cfg.maxFraction > 0 && cfg.maxFraction <= 1;
        message = "my.hardware.amdgpu.gtt.maxFraction must be in (0, 1].";
      }
      {
        assertion = cfg.pagePoolFraction == null || (cfg.pagePoolFraction > 0 && cfg.pagePoolFraction <= 1);
        message = "my.hardware.amdgpu.gtt.pagePoolFraction must be null or in (0, 1].";
      }
      {
        assertion = !cfg.enable || (!amdgpuInitrdEnabled && !amdgpuInInitrdModules);
        message = ''
          my.hardware.amdgpu.gtt writes ${confPath} in Stage 2; if amdgpu/ttm
          load in the initrd (hardware.amdgpu.initrd.enable or
          boot.initrd.kernelModules), that file is ignored and GTT stays at
          ~50% RAM. Disable amdgpu in the initrd, or switch to a static
          boot.extraModprobeConfig / kernelParam (baked into the initrd).
        '';
      }
    ];

    # Always register: write when enabled, remove leftover when disabled.
    system.activationScripts.my-amdgpu-gtt = {
      deps = [ "etc" ];
      text =
        if cfg.enable then
          ''
            ${pkgs.coreutils}/bin/mkdir -p /etc/modprobe.d
            ${writeModprobe} ${toString cfg.hostReserveGiB} ${toString cfg.maxFraction} ${
              if cfg.pagePoolFraction == null then "none" else toString cfg.pagePoolFraction
            } ${confPath}
          ''
        else
          ''
            ${pkgs.coreutils}/bin/rm -f ${confPath}
          '';
    };
  };
}
