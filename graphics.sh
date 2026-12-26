#!/usr/bin/env bash
# Finds the graphics cards and says which driver packages they need. Changes nothing itself.
# Lines: "package NAME" (safe to add), "driver NAME..." (NVIDIA's own driver), "note TEXT".
pci=${PCI:-/sys/bus/pci/devices} modules=${MODULES:-/usr/lib/modules} loaded=${LOADED:-/proc/driver/nvidia/version}
seen=" "
for card in "$pci"/*; do
    [[ $(cat "$card/class" 2>/dev/null) == 0x03* ]] || continue        # screens and 3D only
    vendor=$(< "$card/vendor") id=$(< "$card/device")
    [[ $seen == *" $vendor "* ]] && [ "$vendor" != 0x10de ] && continue
    seen+="$vendor "
    case $vendor in
    0x8086) echo "package vulkan-intel"; echo "package intel-media-driver" ;;
    0x1002) echo "package vulkan-radeon" ;;
    0x10de)
        if [ -e "$loaded" ]; then
            echo "package egl-wayland"; echo "package libva-nvidia-driver"
        elif ((id >= 0x1e00)); then                                    # GTX 16, RTX 20 and newer
            kernels=$(cat "$modules"/*/pkgbase 2>/dev/null | sort -u)
            if [ "$kernels" = linux ]; then echo "driver nvidia-open nvidia-utils egl-wayland libva-nvidia-driver"
            else echo "driver nvidia-open-dkms $(sed 's/$/-headers/' <<< "$kernels" | paste -sd' ') nvidia-utils egl-wayland libva-nvidia-driver"; fi
        else
            echo "package vulkan-nouveau"
            echo "note This NVIDIA card is too old for the current driver. The open one that comes with Linux is used; it works, but is slower. For NVIDIA's older drivers, see https://wiki.archlinux.org/title/NVIDIA"
        fi ;;
    0x1af4 | 0x1b36 | 0x1234 | 0x15ad | 0x80ee | 0x1414)
        echo "note This looks like a virtual machine. Turn on 3D acceleration in its settings, or Hyprland may not start." ;;
    esac
done | awk '!said[$0]++'
