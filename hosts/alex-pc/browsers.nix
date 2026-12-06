# Brave is the default browser (Mod+W, mime handlers); chromium is kept alongside.
{ lib, pkgs, ... }:
{
  # Policy-managed extensions (read from /etc/chromium/policies). IDs are
  # Chrome Web Store IDs.
  programs.chromium = {
    enable = true;
    extraOpts = {
      NewTabPageLocation = "https://home.alex-sh.co.uk";
      # Proton Pass handles credentials and autofill instead.
      PasswordManagerEnabled = false;
      # Replaces AutofillAddressEnabled/AutofillCreditCardEnabled (deprecated
      # in M156). deals_and_rewards takes effect from M161; older versions ignore it.
      AutofillSettings = [
        {
          url_pattern = "*";
          blocked_types = [
            "contact_info"
            "identity_docs"
            "travel"
            "payments"
            "deals_and_rewards"
          ];
        }
      ];
    };
    extensions = [
      "ddkjiahejlhfcafbddmgiahcphecmpfh" # uBlock Origin Lite (MV3)
      "pkehgijcmpdhfbdbbnkijodmdjhbjlgp" # Privacy Badger
      "dbepggeogbaibhgnhhndojpepiihcmeb" # Vimium
      "ghmbeldphafepmbegfdlkpapadhbakde" # Proton Pass
      "jplgfhpmjnbigmhklmmbgecoobifkmpa" # Proton VPN
    ];
  };

  # Default browser. Shields replaces uBO, so no ad blocker in the list.
  programs.brave.enable = true;

  environment = {
    # Widevine CDM is needed for DRM playback (Disney+ etc.)
    systemPackages = [ (pkgs.chromium.override { enableWideVine = true; }) ];

    # programs.chromium also writes its extension list to
    # /etc/brave/policies, and two definitions concatenate into invalid JSON.
    # Brave still takes extra.json (password manager off, new tab page) from
    # programs.chromium.extraOpts.
    etc."brave/policies/managed/default.json".text = lib.mkForce (
      builtins.toJSON {
        ExtensionInstallForcelist = [
          "pkehgijcmpdhfbdbbnkijodmdjhbjlgp" # Privacy Badger
          "dbepggeogbaibhgnhhndojpepiihcmeb" # Vimium
          "ghmbeldphafepmbegfdlkpapadhbakde" # Proton Pass
          "jplgfhpmjnbigmhklmmbgecoobifkmpa" # Proton VPN
        ];
      }
    );
  };
}
