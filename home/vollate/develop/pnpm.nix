{ config, lib, ... }:

let
  pnpmHome = "${config.xdg.dataHome}/pnpm";
in
{
  home.sessionVariables.PNPM_HOME = pnpmHome;
  home.sessionPath = [
    "${pnpmHome}/bin"
    pnpmHome
  ];

  # Existing desktop sessions can inherit an old PATH after a rebuild.
  programs.zsh.initContent = lib.mkBefore ''
    export PNPM_HOME=${lib.escapeShellArg pnpmHome}
    path=("$PNPM_HOME/bin" "''${(@)path:#$PNPM_HOME/bin}")
  '';
}
