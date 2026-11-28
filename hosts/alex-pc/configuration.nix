# vim: set ft=nix ts=2 sw=2 sts=2 et:
# ASRock Z790 PG Lightning / Intel i7-13700K / AMD Radeon RX 7900 XT
{
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
    ./de1-soc.nix
    ../../modules/base.nix
    ../../modules/desktop.nix
    ../../modules/dev.nix
    ../../modules/hyprland.nix
    ../../modules/pipewire.nix
    ../../modules/gaming.nix
    ../../modules/bluetooth.nix
    ../../modules/syncthing.nix
    ../../modules/vial
  ];

  # UEFI / systemd-boot
  boot = {
    loader = {
      systemd-boot.enable = true;
      systemd-boot.configurationLimit = 10;
      efi.canTouchEfiVariables = true;
    };
    # Nuvoton NCT6798D Super I/O: exposes motherboard fan RPM/PWM in hwmon
    kernelModules = [ "nct6775" ];
    # Keep kernel off swap — 32 GB RAM means we never want to swap
    kernel.sysctl."vm.swappiness" = 10;
  };

  networking.hostName = "alex-pc";

  # Terminus 14x28 suits the 3440x1440 framebuffer; earlySetup applies it in
  # the initrd so early-boot output uses it too.
  console = {
    font = "ter-v28n";
    packages = [ pkgs.terminus_font ];
    earlySetup = true;
  };

  # AMD GPU — amdgpu driver, 32-bit for Wine/Steam
  services.xserver = {
    enable = true;
    videoDrivers = [ "amdgpu" ];
  };

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };
  hardware.cpu.intel.updateMicrocode = true;

  # The i40e (Intel X710 10GbE) driver hits a NULL pointer dereference in
  # i40e_clear_lan_tx_queue_context when NetworkManager re-raises the interface
  # after S3 resume, because tx_ring->desc is not yet allocated at that point.
  # Reloading the module before NM gets there avoids the race entirely.
  environment.etc."systemd/system-sleep/i40e-resume" = {
    mode = "0755";
    text = ''
      #!/bin/sh
      [ "$1" = "post" ] || exit 0
      ${pkgs.kmod}/bin/modprobe -r i40e
      ${pkgs.kmod}/bin/modprobe i40e
    '';
  };

  users = {
    # Extra groups beyond the common ones in modules/base.nix
    users.alex.extraGroups = [
      "audio"
      "video"
    ];

    # Lets xpsm1330's nix-daemon (root) offload builds here. No
    # home/shell/sudo, and the key is forced to the one command it needs,
    # so even a leaked key can't open an interactive shell. It does have to
    # be a trusted nix user (see nix.settings below) — untrusted users are
    # refused input-addressed builds.
    groups.nix-remote-builder = { };
    users.nix-remote-builder = {
      isSystemUser = true;
      group = "nix-remote-builder";
      home = "/var/empty";
      shell = pkgs.bash;
      openssh.authorizedKeys.keys = [
        ''command="nice -n15 nix-store --serve --write",no-port-forwarding,no-X11-forwarding,no-agent-forwarding,no-pty ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINMBnH5bc8hm8ltNxisdtmvhfo3Cv51/LO/a4GhapBZK nix-remote-build@xpsm1330''
      ];
    };
  };

  myConfig.vial = {
    enable = true;
    keyboards = [
      {
        name = "Corne v4";
        vendorId = "4653";
        productId = "0004";
      }
    ];
  };

  # Policy-managed extensions (read from /etc/chromium/policies). IDs are
  # Chrome Web Store IDs.
  programs.chromium = {
    enable = true;
    extraOpts = {
      NewTabPageLocation = "https://home.alex-sh.co.uk";
      # Proton Pass handles credentials and autofill instead.
      PasswordManagerEnabled = false;
      AutofillAddressEnabled = false;
      AutofillCreditCardEnabled = false;
    };
    extensions = [
      "ddkjiahejlhfcafbddmgiahcphecmpfh" # uBlock Origin Lite (MV3)
      "pkehgijcmpdhfbdbbnkijodmdjhbjlgp" # Privacy Badger
      "dbepggeogbaibhgnhhndojpepiihcmeb" # Vimium
      "ghmbeldphafepmbegfdlkpapadhbakde" # Proton Pass
      "jplgfhpmjnbigmhklmmbgecoobifkmpa" # Proton VPN
    ];
  };

  # Wayland-specific and PC-only packages
  environment.systemPackages = with pkgs; [
    # Widevine CDM is needed for DRM playback (Disney+ etc.)
    (chromium.override { enableWideVine = true; })
    ethtool
    # FindPkgLibraries.cmake runs find_library on its own already-resolved
    # absolute path on a second call and fails under CMake 4.5; pass such paths through.
    (gittyup.overrideAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        substituteInPlace cmake/FindPkgLibraries.cmake \
          --replace-fail \
            'find_library(''${LIBRARY}_RESOLVED ''${LIBRARY} PATHS ''${''${prefix}_LIBRARY_DIRS})' \
            'if(IS_ABSOLUTE "''${LIBRARY}")
          set(''${LIBRARY}_RESOLVED "''${LIBRARY}")
        else()
          find_library(''${LIBRARY}_RESOLVED ''${LIBRARY} PATHS ''${''${prefix}_LIBRARY_DIRS})
        endif()'
      '';
    }))
    nvme-cli
    obsidian
    proton-pass
    proton-pass-cli
    # Wrapper shadowing the real pass-cli binary. The linux-keyutils backend
    # stores the local encryption key in the session keyring (@s) with
    # user=view-only, so cross-thread reads fail with EACCES. Elevate to
    # user=full before each call. Check @u, @s, and @us — pass-cli uses @s.
    (lib.hiPrio (
      pkgs.writeShellApplication {
        name = "pass-cli";
        runtimeInputs = [ keyutils ];
        text = ''
          for keyring in @u @s @us; do
            keyctl list "$keyring" 2>/dev/null | while IFS= read -r line; do
              case "$line" in
                *ProtonPassCLI*)
                  id="''${line%%:*}"
                  id="''${id// /}"
                  [[ "$id" =~ ^[0-9]+$ ]] && keyctl setperm "$id" 0x3f3f0000 2>/dev/null || true
                  ;;
              esac
            done || true
          done
          exec ${proton-pass-cli}/bin/pass-cli "$@"
        '';
      }
    ))
    protonmail-desktop
    spotify
    vesktop
    vscode
  ];

  nix = {
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 90d";
    };
    # Required for xpsm1330 to offload builds here.
    settings.trusted-users = [ "nix-remote-builder" ];
  };

  fileSystems."/games" = {
    device = "/dev/disk/by-uuid/91dd4605-cdf2-4851-b6de-40639d3189a2";
    fsType = "btrfs";
    options = [
      "subvol=@games"
      "noatime"
    ];
  };

  systemd.tmpfiles.rules = [
    "d /games 0755 alex users - -"
  ];

  # /, /home, /nix, /.snapshots, and /games are all subvolumes of the same
  # physical btrfs filesystem — scrub operates per-device, so leaving
  # fileSystems unset lets the module pick one mount point and covers all of
  # them in a single scrub.
  services.btrfs.autoScrub = {
    enable = true;
    interval = "monthly";
  };

  system.stateVersion = "25.11";
}
