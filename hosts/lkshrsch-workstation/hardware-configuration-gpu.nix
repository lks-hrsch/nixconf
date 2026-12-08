# GPU: Gigabyte RTX 4090, PCI 0000:01:00.0
{ inputs, ... }:
{
  configurations.nixos."lkshrsch-workstation".module =
    { pkgs, config, ... }:
    let
      # NVML limits: mem offset -2000..+6000 MHz, power 10..600 W (600 = hardware max).
      nvMemOffset = 1000;
      nvPowerLimitWatts = 600;
      nvFanPercent = 55;

      nvScript =
        name:
        pkgs.writers.writePython3Bin name {
          libraries = [ pkgs.python3Packages.nvidia-ml-py ];
          flakeIgnore = [
            "E501"
            "E305"
            "E722"
            "W293"
          ];
        };

      nv-fan-control = nvScript "nv-fan-control" ''
        import sys
        import pynvml


        def set_fan_speed(speed):
            try:
                pynvml.nvmlInit()
                count = pynvml.nvmlDeviceGetCount()
                if count == 0:
                    print("No NVIDIA GPUs found.")
                    return

                # Target GPU 0 (usually the main one)
                handle = pynvml.nvmlDeviceGetHandleByIndex(0)
                name = pynvml.nvmlDeviceGetName(handle)
                print(f"Targeting GPU 0: {name}")

                try:
                    fan_count = pynvml.nvmlDeviceGetNumFans(handle)
                except Exception:
                    fan_count = 1

                print(f"Found {fan_count} fans")

                for i in range(fan_count):
                    # NVML_FAN_POLICY_MANUAL = 1
                    try:
                        pynvml.nvmlDeviceSetFanControlPolicy(handle, i, 1)
                        print(f"Set policy to Manual for Fan {i}")
                    except pynvml.NVMLError as e:
                        # Some drivers might not support policy
                        print(f"Note: Fan policy not set: {e}")

                    print(f"Setting fan {i} to {speed}%")
                    pynvml.nvmlDeviceSetFanSpeed_v2(handle, i, int(speed))

            except pynvml.NVMLError as e:
                print(f"NVML Error: {e}")
            finally:
                try:
                    pynvml.nvmlShutdown()
                except Exception:
                    pass


        if __name__ == "__main__":
            if len(sys.argv) < 2:
                print("Usage: sudo nv-fan-control <speed_percent>")
                print("       sudo nv-fan-control auto")
                sys.exit(1)

            if sys.argv[1] == "auto":
                # Reset to auto
                try:
                    pynvml.nvmlInit()
                    handle = pynvml.nvmlDeviceGetHandleByIndex(0)
                    # NVML_FAN_POLICY_TEMPERATURE_CONTINUOUS_SW = 0 (Auto)
                    try:
                        fan_count = pynvml.nvmlDeviceGetNumFans(handle)
                    except Exception:
                        fan_count = 1

                    for i in range(fan_count):
                        pynvml.nvmlDeviceSetFanControlPolicy(handle, i, 0)
                        pynvml.nvmlDeviceSetDefaultFanSpeed_v2(handle, i)
                    print("Reset to Auto")
                except Exception as e:
                    print(e)
            else:
                set_fan_speed(int(sys.argv[1]))
      '';

      nv-oc = nvScript "nv-oc" ''
        import sys
        import pynvml


        def get_handle():
            pynvml.nvmlInit()
            handle = pynvml.nvmlDeviceGetHandleByIndex(0)
            print(f"Targeting GPU 0: {pynvml.nvmlDeviceGetName(handle)}")
            return handle


        def apply_oc(mem_offset, power_limit_watts):
            handle = get_handle()

            mem_min, mem_max = pynvml.nvmlDeviceGetMemClkMinMaxVfOffset(handle)
            if not (mem_min <= mem_offset <= mem_max):
                sys.exit(f"Memory offset {mem_offset} out of range [{mem_min}, {mem_max}]")

            pl_min, pl_max = pynvml.nvmlDeviceGetPowerManagementLimitConstraints(handle)
            power_limit_mw = power_limit_watts * 1000
            if not (pl_min <= power_limit_mw <= pl_max):
                sys.exit(f"Power limit {power_limit_watts}W out of range [{pl_min / 1000}, {pl_max / 1000}]W")

            pynvml.nvmlDeviceSetPowerManagementLimit(handle, power_limit_mw)
            pynvml.nvmlDeviceSetMemClkVfOffset(handle, mem_offset)

            cur_offset = pynvml.nvmlDeviceGetMemClkVfOffset(handle)
            cur_power = pynvml.nvmlDeviceGetPowerManagementLimit(handle)
            print(f"Memory offset now: {cur_offset} MHz")
            print(f"Power limit now: {cur_power / 1000} W")

            pynvml.nvmlShutdown()


        def reset():
            handle = get_handle()
            pynvml.nvmlDeviceSetMemClkVfOffset(handle, 0)
            default_power = pynvml.nvmlDeviceGetPowerManagementDefaultLimit(handle)
            pynvml.nvmlDeviceSetPowerManagementLimit(handle, default_power)
            print(f"Reset: memory offset 0 MHz, power limit {default_power / 1000} W")
            pynvml.nvmlShutdown()


        if __name__ == "__main__":
            try:
                if len(sys.argv) == 2 and sys.argv[1] == "reset":
                    reset()
                elif len(sys.argv) == 3:
                    apply_oc(int(sys.argv[1]), int(sys.argv[2]))
                else:
                    sys.exit("Usage: sudo nv-oc <mem_offset_mhz> <power_limit_watts>\n       sudo nv-oc reset")
            except pynvml.NVMLError as e:
                sys.exit(f"NVML Error: {e}")
      '';
    in
    {
      imports = [ "${inputs.nixos-hardware}/common/gpu/nvidia/ada-lovelace" ];

      nixpkgs.config.cudaSupport = true;

      hardware = {
        nvidia-container-toolkit.enable = true;

        # gpu-unlock, see below
        firmware = [ config.boot.kernelPackages.gpu-unlock.firmware ];

        graphics = {
          enable = true;
          enable32Bit = true;
          extraPackages = with pkgs; [
            nvidia-vaapi-driver
            libva
            vulkan-loader
          ];
        };

        nvidia = {
          modesetting.enable = true;
          powerManagement.enable = true; # saves full VRAM across suspend
          open = true; # NVIDIA open kernel module
        };
      };

      environment.systemPackages = with pkgs; [
        libva-utils # vainfo
        vulkan-tools # vulkaninfo, vkcube
        nv-fan-control
        nv-oc
      ];

      systemd.services = {
        # Session freeze before sleep can deadlock nvidia-suspend (nixpkgs#371058).
        # TODO: try removing once suspend is stable; drop when that issue is fixed.
        systemd-suspend.environment.SYSTEMD_SLEEP_FREEZE_USER_SESSIONS = "false";

        # Boot only; fan and OC may revert after suspend.
        nvidia-tune = {
          description = "Set NVIDIA fan speed, memory overclock and power limit";
          after = [ "multi-user.target" ];
          wantedBy = [ "multi-user.target" ];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = [
              "${nv-fan-control}/bin/nv-fan-control ${toString nvFanPercent}"
              "${nv-oc}/bin/nv-oc ${toString nvMemOffset} ${toString nvPowerLimitWatts}"
            ];
          };
        };
      };

      # gpu-unlock: full-rate FP16/BF16/TF32 tensor cores (nixpkgs #cuda-gpu-unlock).
      # Benchmarks: docs/benchmarks/gpu-unlock-4090/. Remove the kernel param to disable.
      boot = {
        extraModulePackages = [ config.boot.kernelPackages.gpu-unlock ];
        initrd.availableKernelModules = [
          "nvidia"
          "nvidia_modeset"
          "nvidia_uvm"
          "nvidia_drm"
          "gpu_unlock"
        ];
        kernelParams = [
          "nvidia_drm.modeset=1"
          "nvidia.NVreg_TemporaryFilePath=/var/tmp" # suspend VRAM dump on disk, not tmpfs
          "gpu_unlock.targets=0000:01:00.0"
        ];

        # Must run before nvidia binds the card in the initrd.
        initrd.systemd.services.gpu-unlock = {
          description = "Unlock NVIDIA GPU tensor core throughput";
          wantedBy = [ "sysinit.target" ];
          before = [
            "sysinit.target"
            "systemd-modules-load.service"
            "systemd-udevd.service"
            "systemd-udev-trigger.service"
          ];
          unitConfig.DefaultDependencies = false;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "/bin/modprobe gpu_unlock";
          };
        };
      };
    };
}
