{
  config,
  pkgs,
  ...
}:

let
  # Add the NVIDIA driver runpath so btop can load NVML for GPU usage and watts.
  # Check videoDrivers as well: hybrid hosts may use Intel as their primary GPU.
  btopPackage = pkgs.btop.override {
    cudaSupport =
      builtins.elem "nvidia" config.services.xserver.videoDrivers
      || config.nixosVollate.graphicsVendor == "nvidia";
  };
in
{
  security.wrappers.btop = {
    source = "${btopPackage}/bin/btop";
    capabilities = "cap_sys_admin,cap_sys_rawio=eip";
    owner = "root";
    group = "root";
  };
  environment.systemPackages = with pkgs; [
    btopPackage
    nvtop
    iotop
    nethogs
    smartmontools
  ];
}
