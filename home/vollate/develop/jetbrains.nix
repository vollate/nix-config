{
  config,
  lib,
  pkgs,
  ...
}:

{
  home.packages = with pkgs; [
    #webstorm
    #clion
    #goland
    #pycharm
    #rust-rover
    datagrip
  ];
}
