#!/usr/bin/env bats
load helpers

@test "ABRoot updates from this image" {
    jq -e '.name == "8-six/custom-image"' /usr/share/abroot/abroot.json
}

@test "cups-browsed is disabled" {
    run ! is_enabled cups-browsed.service
}

@test "no other sysctl file changes the zram settings" {
    local files

    files="$(grep -rlE '^\s*vm\.(swappiness|page-cluster)' /usr/lib/sysctl.d /etc/sysctl.d)"

    [[ "${files}" == "/usr/lib/sysctl.d/70-zram.conf" ]]
}

@test "ntsync loads at boot" {
    grep -qx ntsync /usr/lib/modules-load.d/ntsync.conf
}

# Without native overlay diff, each image layer that Podman commits costs a scan of the whole image.
@test "Podman can use the native overlay diff" {
    local kernels=(/usr/lib/modules/*)
    local config="/boot/config-${kernels[0]##*/}"

    grep -qx '# CONFIG_OVERLAY_FS_METACOPY is not set' "${config}"
    grep -qx '# CONFIG_OVERLAY_FS_REDIRECT_DIR is not set' "${config}"
    run ! grep -rqs '^[[:space:]]*mount_program' /etc/containers /usr/share/containers
}

@test "system packages are installed" {
    local package

    for package in fish nvidia-vaapi-driver lm-sensors nvtop vainfo vulkan-tools; do
        is_installed "${package}"
    done
}

@test "systemd configs parse" {
    run systemd-analyze cat-config systemd/journald.conf
    [[ "${output}" == *"SystemMaxUse=500M"* ]]

    run systemd-analyze cat-config systemd/system.conf
    [[ "${output}" == *"DefaultTimeoutStopSec=15s"* ]]
}

@test "the first boot enables no extra units" {
    grep -qx 'ignore \*' /usr/lib/systemd/system-preset/00-vanilla-image.preset
}

@test "the image has no Go caches of the base image" {
    [[ ! -e /root/.cache/go-build && ! -e /root/go ]]
}

@test "the image ships with apt and dpkg locked" {
    [[ "${LOCKED_AT_START}" == "yes" ]]
}

@test "the kernel has the modules that the rules load" {
    local kernel

    kernel="$(find /usr/lib/modules -mindepth 1 -maxdepth 1 -printf '%f\n' | head -n 1)"

    modinfo -k "${kernel}" bfq >/dev/null
    modinfo -k "${kernel}" ntsync >/dev/null
}

# ConditionNeedsUpdate compares /usr with /etc/.updated. An old date there skips systemd-sysusers and ldconfig.
@test "the services that run after an update see a new /usr" {
    [[ ! /var/lib/dpkg/status -nt /usr ]]
}

@test "the session gets the NVIDIA shader cache settings" {
    run /usr/lib/systemd/user-environment-generators/30-systemd-environment-d-generator

    [[ "${output}" == *"__GL_SHADER_DISK_CACHE_SIZE=12000000000"* ]]
    [[ "${output}" == *"__GL_SHADER_DISK_CACHE_SKIP_CLEANUP=1"* ]]
}

# ABRoot replaces /opt with a link to /var/opt, so only links that tmpfiles.d recreates can stay.
@test "tmpfiles.d recreates everything in /opt" {
    local entry

    shopt -s nullglob
    for entry in /opt/*; do
        [[ -L "${entry}" ]]
        grep -q "^L+\? ${entry} " /usr/lib/tmpfiles.d/*.conf
    done
}

@test "udev rules parse" {
    udevadm verify /usr/lib/udev/rules.d/60-io-scheduler.rules /usr/lib/udev/rules.d/61-writeback-limits.rules
}

@test "zram swap uses zstd and has priority over disk swap" {
    is_enabled zramswap.service
    grep -qx 'ALGO=zstd' /etc/default/zramswap
    grep -qx 'PRIORITY=100' /etc/default/zramswap
    grep -qx 'vm.swappiness = 150' /usr/lib/sysctl.d/70-zram.conf
}
