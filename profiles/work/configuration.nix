{
  pkgs,
  lib,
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
    };
  };

  imports = [
    ../../system/hardware-configuration.nix
    ../../system/hardware/systemd.nix # systemd config
    ../../system/hardware/power.nix # Power management
    ../../system/hardware/time.nix # Network time sync
    ../../system/hardware/opengl.nix
    ../../system/hardware/amdgpu-gtt.nix
    ../../system/hardware/printing.nix
    ../../system/hardware/bluetooth.nix
    (./. + "../../../system/wm" + ("/" + systemSettings.wm) + ("/" + systemSettings.wm) + ".nix") # My window manager
    ../../system/app/virtualization.nix
    (import ../../system/app/docker.nix {
      storageDriver = null;
      inherit pkgs lib;
    })
    ../../system/security/gpg.nix
    ../../system/security/automount.nix
  ];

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
    kernelPackages = inputs.chaotic.legacyPackages.x86_64-linux.linuxPackages_cachyos;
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
