{
  config,
  lib,
  pkgs,
  username,
  ...
}:

let
  hasRcloneConfig = config.sops.secrets ? rclone_config;
  rcloneConfigPath = config.sops.secrets.rclone_config.path;

  mergeRcloneConfig = pkgs.writeText "merge-rclone-config.py" ''
    import os
    import re
    import sys

    src_path, dst_path = sys.argv[1], sys.argv[2]


    def parse_sections(text):
        sections = []
        current_name = None
        current_lines = []
        for line in text.splitlines(keepends=True):
            match = re.match(r"^\s*\[([^\]]+)\]\s*$", line)
            if match:
                if current_name is not None:
                    sections.append((current_name, "".join(current_lines)))
                current_name = match.group(1)
                current_lines = [line]
            elif current_name is not None:
                current_lines.append(line)
        if current_name is not None:
            sections.append((current_name, "".join(current_lines)))
        return sections


    with open(src_path, "r", encoding="utf-8") as f:
        src_sections = parse_sections(f.read())

    with open(dst_path, "r", encoding="utf-8") as f:
        dst_text = f.read()

    existing_names = {name for name, _ in parse_sections(dst_text)}
    missing = [block for name, block in src_sections if name not in existing_names]

    if missing:
        prefix = (
            ""
            if (not dst_text or dst_text.endswith("\n\n"))
            else ("\n" if dst_text.endswith("\n") else "\n\n")
        )
        new_text = dst_text + prefix + "\n\n".join(b.strip("\n") for b in missing) + "\n"
        tmp_path = f"{dst_path}.tmp.{os.getpid()}"
        fd = os.open(tmp_path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(new_text)
        os.replace(tmp_path, dst_path)
  '';
in
{
  environment.systemPackages = with pkgs; [
    rclone
  ];

  home-manager.users.${username} =
    { config, lib, ... }:
    let
      rcloneConfigFile = "${config.xdg.configHome}/rclone/rclone.conf";
    in
    lib.mkIf hasRcloneConfig {
      home.activation.installRcloneConfig =
        lib.hm.dag.entryBetween [ "reloadSystemd" ] [ "writeBoundary" ]
          ''
            target=${lib.escapeShellArg rcloneConfigFile}
            source=${lib.escapeShellArg rcloneConfigPath}

            if [[ -L "$target" ]]; then
              run rm -f "$target"
            fi

            if [[ ! -e "$target" ]]; then
              run install -D -m 600 "$source" "$target"
            else
              run chmod 600 "$target"
              run ${pkgs.python3}/bin/python3 ${mergeRcloneConfig} "$source" "$target"
            fi
          '';

      home.sessionVariables.RCLONE_CONFIG = rcloneConfigFile;
    };
}
