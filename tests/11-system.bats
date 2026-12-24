#!/usr/bin/env bats
load helpers

@test "ABRoot updates from this image" {
    jq -e '.name == "8-six/vanilla-image"' /usr/share/abroot/abroot.json
}

@test "no other sysctl file changes the zram settings" {
    local files

    files="$(grep -rlE '^\s*vm\.(swappiness|page-cluster)' /usr/lib/sysctl.d /etc/sysctl.d)"

    [[ "${files}" == "/usr/lib/sysctl.d/70-zram.conf" ]]
}

@test "Podman can use the native overlay diff" {
    local config

    config="/boot/config-$(kernel_version)"

    grep -qx '# CONFIG_OVERLAY_FS_METACOPY is not set' "${config}"
    grep -qx '# CONFIG_OVERLAY_FS_REDIRECT_DIR is not set' "${config}"
    run ! grep -rqs '^[[:space:]]*mount_program' /etc/containers /usr/share/containers
}

@test "systemd configs parse" {
    run systemd-analyze cat-config systemd/journald.conf
    [[ "${output}" == *"SystemMaxUse=500M"* ]]

    run systemd-analyze cat-config systemd/system.conf
    [[ "${output}" == *"DefaultTimeoutStopSec=15s"* ]]
}

@test "the image ships with apt and dpkg locked" {
    [[ "${LOCKED_AT_START}" == "yes" ]]
}

@test "the kernel has the modules that the rules load" {
    modinfo -k "$(kernel_version)" bfq >/dev/null
    modinfo -k "$(kernel_version)" ntsync >/dev/null
}

@test "the services that run after an update see a new /usr" {
    [[ ! /var/lib/dpkg/status -nt /usr ]]
}

@test "the session gets the NVIDIA shader cache settings" {
    run /usr/lib/systemd/user-environment-generators/30-systemd-environment-d-generator

    [[ "${output}" == *"__GL_SHADER_DISK_CACHE_SIZE=12000000000"* ]]
    [[ "${output}" == *"__GL_SHADER_DISK_CACHE_SKIP_CLEANUP=1"* ]]
}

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

@test "zram swap starts at boot" {
    is_enabled zramswap.service
}
