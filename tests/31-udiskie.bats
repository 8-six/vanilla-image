#!/usr/bin/env bats
load helpers

@test "the udiskie unit parses and accepts its options" {
    XDG_RUNTIME_DIR="${BATS_TEST_TMPDIR}" systemd-analyze --user --man=no verify /usr/lib/systemd/user/udiskie.service

    run udiskie --help
    [[ "${output}" == *"--no-file-manager"* && "${output}" == *"--no-tray"* ]]
}

@test "udiskie is installed and starts with every session" {
    is_installed udiskie
    is_enabled_for_users udiskie.service
}
