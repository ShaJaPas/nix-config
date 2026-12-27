{
  pkgs,
  lib,
  pkgs-stable,
  systemSettings,
  workSettings,
  personalSettings,
  inputs,
  ...
}:
{
  nix = {
    nixPath = [ "nixpkgs=${inputs.nixpkgs}" ];

    extraOptions = ''
      experimental-features = nix-command flakes
    '';

    settings = {
      trusted-users = [
        "root"
        "@wheel"
      ];
      accept-flake-config = true;
      auto-optimise-store = true;

      substituters = [
        "https://cache.nixos.org/"
        "https://nyx-cache.chaotic.cx/"
      ];
      trusted-public-keys = [
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
        "nyx-cache.chaotic.cx:dJxTrgMC3V3cFfyIiBQDQorG6k1LsqurH/srpMSq7qk="
      ];

      connect-timeout = 5;
      stalled-download-timeout = 10;
      download-attempts = 1;
      fallback = true;
    };
  };

  imports = [
    ./hardware-configuration.nix
    ../../modules/system/hardware/systemd.nix # systemd config
    ../../modules/system/hardware/power.nix # Power management
    ../../modules/system/hardware/time.nix # Network time sync
    ../../modules/system/hardware/opengl.nix
    ../../modules/system/hardware/amdgpu-gtt.nix
    ../../modules/system/hardware/printing.nix
    ../../modules/system/hardware/bluetooth.nix
    (
      ./. + "../../../modules/system/wm" + ("/" + systemSettings.wm) + ("/" + systemSettings.wm) + ".nix"
    ) # My window manager
    ../../modules/system/app/virtualization.nix
    (import ../../modules/system/app/docker.nix {
      storageDriver = null;
      inherit pkgs lib;
    })
    ../../modules/system/security/gpg.nix
    ../../modules/system/security/automount.nix
  ];

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "hm-backup";

    extraSpecialArgs = {
      inherit inputs pkgs-stable systemSettings;
    };

    sharedModules = [
      inputs.sops-nix.homeManagerModules.sops
      inputs.dms.homeModules.default
      inputs.dms-plugin-registry.homeModules.default
      inputs.nix-craftapps.homeManagerModules.default
    ];

    users = {
      ${workSettings.username} = {
        imports = [
          ../../users/konstantin/home.nix
          (./. + "../../../modules/home/app/browser" + ("/" + workSettings.browser) + ".nix")
        ];
        _module.args.userSettings = workSettings;
      };
      ${personalSettings.username} = {
        imports = [
          ../../users/shajapas/home.nix
          (./. + "../../../modules/home/app/browser" + ("/" + personalSettings.browser) + ".nix")
        ];
        _module.args.userSettings = personalSettings;
      };
    };
  };

  my.hardware.amdgpu.gtt = {
    enable = true;
    hostReserveGiB = 6;
    maxFraction = 0.90;
  };

  boot = {
    # Kernel modules
    kernelModules = [
      "cpufreq_powersave"
      "i2c-dev"
      "v4l2loopback"
    ];
    kernelParams = [
      "tsc=reliable"
      "clocksource=tsc"
      "tsc=nowatchdog"
      "amd_pstate=active"
      "amdgpu.modeset=1"
    ];
    kernelPackages = inputs.chaotic.legacyPackages.${systemSettings.system}.linuxPackages_cachyos;
    #kernelPackages = pkgs.linuxPackages_latest;
    kernel.sysctl = {
      "net.core.default_qdisc" = "fq";
      "net.ipv4.tcp_congestion_control" = "bbr";
      "vm.swappiness" = 180;
      "vm.vfs_cache_pressure" = 50;
      "vm.dirty_background_ratio" = 5;
      "vm.dirty_ratio" = 10;
    };
    # Bootloader
    loader = {
      timeout = 5;

      systemd-boot.enable = false;
      efi = {
        efiSysMountPoint = "/boot";
        canTouchEfiVariables = false;
      };
      grub = {
        enable = true;

        efiSupport = true;
        efiInstallAsRemovable = true; # Otherwise /boot/EFI/BOOT/BOOTX64.EFI isn't generated
        device = systemSettings.grubDevice;
        extraEntriesBeforeNixOS = false;
        copyKernels = false;
        useOSProber = false;
      };
    };
  };

  # Networking
  networking = {
    hostName = systemSettings.hostname; # Define your hostname.
    networkmanager = {
      # Use networkmanager
      enable = true;
      plugins = with pkgs; [
        networkmanager-libreswan
        networkmanager-openconnect
      ];
      wifi.powersave = false;
    };
    firewall.enable = false;
  };

  # Timezone and locale
  time.timeZone = systemSettings.timezone; # time zone
  i18n = {
    defaultLocale = systemSettings.locale;
    extraLocaleSettings = {
      LC_ADDRESS = "ru_RU.UTF-8";
      LC_IDENTIFICATION = "ru_RU.UTF-8";
      LC_MEASUREMENT = "ru_RU.UTF-8";
      LC_MONETARY = "ru_RU.UTF-8";
      LC_NAME = "ru_RU.UTF-8";
      LC_NUMERIC = "ru_RU.UTF-8";
      LC_PAPER = "ru_RU.UTF-8";
      LC_TELEPHONE = "ru_RU.UTF-8";
      LC_TIME = "ru_RU.UTF-8";
    };
  };

  # User account
  users = {
    users.${workSettings.username} = {
      isNormalUser = true;
      initialPassword = "root";
      description = workSettings.name;
      extraGroups = [
        "networkmanager"
        "wheel"
        "docker"
        "audio"
        "gamemode"
        "video"
        "i2c"
        "input"
      ];
      packages = [ ];
    };
    users.${personalSettings.username} = {
      isNormalUser = true;
      initialPassword = "root";
      description = personalSettings.name;
      extraGroups = [
        "networkmanager"
        "wheel"
        "docker"
        "audio"
        "gamemode"
        "video"
        "i2c"
        "input"
      ];
      packages = [ ];
    };
    defaultUserShell = pkgs.fish;
  };

  programs = {
    nix-ld = {
      enable = true;
      libraries = with pkgs; [
        stdenv.cc.cc.lib
        zlib
        openssl
        glib
        util-linux
        curl
      ];
    };
    fish.enable = true;
    gamemode.enable = true;
  };

  # System packages
  environment = {
    systemPackages = with pkgs; [
      wget
      fish
      git
      home-manager
      wpa_supplicant
      gparted
      perf
      kdiskmark
      qdiskinfo
    ];
    shells = with pkgs; [ fish ];
  };

  hardware = {
    enableRedistributableFirmware = true;
    cpu.amd.updateMicrocode = true;
    i2c.enable = true;
  };

  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 50;
  };

  xdg.portal = {
    enable = true;
    extraPortals = with pkgs; [
      xdg-desktop-portal-gtk
    ];
    config = {
      common = {
        default = [ "gtk" ];
        "org.freedesktop.impl.portal.FileChooser" = [ "gtk" ];
      };
    };
  };

  # It is ok to leave this unchanged for compatibility purposes
  system.stateVersion = "22.11";
}
