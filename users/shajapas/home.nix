{
  config,
  pkgs,
  ...
}:

{
  # Home Manager needs a bit of information about you and the paths it should
  # manage.
  home = {
    stateVersion = "25.11"; # Please read the comment before changing.

    packages = with pkgs; [
      # Core packages come from users/konstantin/home.nix
      # Other
      #yandex-music
      steam
      #discord
      lutris
    ];
  };

  programs.home-manager.enable = true;

  imports = [
    ../konstantin/home.nix # Personal is essentially work system
  ];

  xdg.enable = true;
  xdg.userDirs = {
    extraConfig = {
      GAME = "${config.home.homeDirectory}/Media/Games";
      GAME_SAVE = "${config.home.homeDirectory}/Media/Game Saves";
    };
  };

}
