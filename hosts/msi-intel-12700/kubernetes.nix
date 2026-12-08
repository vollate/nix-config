{ config, pkgs, ... }:
{
  services.k3s = {
    enable = true;
    role = "server";
    # This workstation already serves web traffic. Don't claim host ports 80/443.
    disable = [
      "traefik"
      "servicelb"
    ];
    extraFlags = [ "--flannel-backend=host-gw" ];
    images = [ config.services.k3s.package.airgap-images ];
    manifests.headlamp.source = ./headlamp.yaml;
  };

  # Pods need the API and metrics-server needs the kubelet; no LAN firewall hole.
  networking.firewall.interfaces.cni0.allowedTCPPorts = [
    6443
    10250
  ];

  # The backend is a ClusterIP, not a NodePort. Make the UI available locally
  # without handing an admin kubeconfig to either the UI or the socket proxy.
  systemd.sockets.headlamp = {
    wantedBy = [ "sockets.target" ];
    socketConfig.ListenStream = "127.0.0.1:4466";
  };
  systemd.services.headlamp = {
    requires = [ "headlamp.socket" ];
    after = [ "k3s.service" ];
    serviceConfig = {
      ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd 10.43.0.20:80";
      DynamicUser = true;
      NoNewPrivileges = true;
    };
  };
}
