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

@test "the image has one kernel, with every file that ABRoot moves" {
    local file

    [[ "$(find /usr/lib/modules -mindepth 1 -maxdepth 1)" == "/usr/lib/modules/$(kernel_version)" ]]

    for file in System.map config initrd.img vmlinuz; do
        [[ "$(find /boot -maxdepth 1 -name "${file}-*")" == "/boot/${file}-$(kernel_version)" ]]
    done

    [[ "$(cat /usr/share/vanilla/kernel-version)" == "$(kernel_version)" ]]
}

@test "the kernel has the I/O scheduler that the udev rule sets" {
    modinfo -k "$(kernel_version)" bfq >/dev/null
}

@test "the services that run after an update see a new /usr" {
    [[ ! /var/lib/dpkg/status -nt /usr ]]
}

@test "the image has no files in /opt, which ABRoot replaces" {
    [[ -z "$(ls -A /opt)" ]]
}

@test "udev rules parse" {
    udevadm verify /usr/lib/udev/rules.d/60-io-scheduler.rules /usr/lib/udev/rules.d/61-writeback-limits.rules
}

@test "zram swap starts at boot" {
    is_enabled zramswap.service
}
