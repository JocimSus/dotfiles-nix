# Emacs config
{
  pkgs,
  config,
  ...
}:
{
  programs = {
    emacs = {
      enable = true;
      package = pkgs.emacs;
    };
  };

  services.emacs = {
    enable = true;
    startWithUserSession = true;
    package = config.programs.emacs.finalPackage;
  };

  home.packages = with pkgs; [
    git
    ripgrep
    fd
    clang
    cmake
    gnumake
  ];

  home = {
    # file = {
    #   ".config/doom".source =
    #     config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.dotfiles/hosts/msi-laptop/.config/doom";
    # };
    sessionPath = [
      "${config.home.homeDirectory}/.config/emacs/bin"
    ];
  };

}
