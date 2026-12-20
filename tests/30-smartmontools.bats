#!/usr/bin/env bats
load helpers

@test "smartd is installed and starts at boot" {
    is_installed smartmontools
    is_enabled smartmontools.service
}

@test "smartd keeps its state but writes no attribute log" {
    run systemctl cat smartmontools.service

    [[ "${output}" == *'smartd_opts=--attributelog=-'* ]]
    [[ "${output}" != *'savestates'* ]]
}

@test "tmpfiles creates the smartd state directory" {
    rm -rf /var/lib/smartmontools

    systemd-tmpfiles --create /usr/lib/tmpfiles.d/smartmontools.conf

    [[ -d /var/lib/smartmontools ]]
}

@test "a warning reaches /run/disk-alert and the runner succeeds" {
    rm -f /run/disk-alert

    SMARTD_MESSAGE="test warning" SMARTD_ADDRESS=root /usr/share/smartmontools/smartd-runner

    grep -qx 'test warning' /run/disk-alert
}

@test "disk-alert is enabled for every user" {
    is_enabled_for_users disk-alert.path
    XDG_RUNTIME_DIR="${BATS_TEST_TMPDIR}" systemd-analyze --user --man=no verify /etc/systemd/user/disk-alert.path /etc/systemd/user/disk-alert.service
}

@test "the notification command exists" {
    command -v notify-send
}
