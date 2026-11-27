{
  pkgs,
  inputs,
  ...
}:
{
  imports = [
    inputs.noctalia.nixosModules.default
    inputs.umbriel.nixosModules.default
    inputs.noctalia-greeter.nixosModules.default
  ];

  services.displayManager.sddm = {
    enable = true;
    wayland.enable = true;
  };

  programs.noctalia = {
    enable = true;

    recommendedServices.enable = true;
    systemd.enable = true;
    systemd.target = "umbriel-session.target";
  };

  programs.umbriel.enable = true;

  services.displayManager.noctalia-greeter = {
    enable = true;
    settings = {
      cursor.size = 24;
      keyboard.layout = "us";
      theme = "catppuccin-mocha-flamingo-cursors";
      path = pkgs.catppuccin-cursors;
    };
  };

  environment.systemPackages = with pkgs; [
    kdePackages.kwallet
    kdePackages.kwallet-pam
  ];

  security.pam.services.sddm.kwallet.enable = true;
  security.pam.services.sddm.kwallet.package = pkgs.kdePackages.kwallet-pam;

  nix.settings = {
    extra-substituters = [
      "https://noctalia.cachix.org"
      "https://umbriel.cachix.org"
    ];
    extra-trusted-public-keys = [
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
      "umbriel.cachix.org-1:JfNq/2yg2S6D6z4Z2dVSZrZlDPQTKtexB6GAVLD98nw="
    ];
  };
}
