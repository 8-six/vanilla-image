#!/usr/bin/env bats
load helpers

@test "the udiskie unit parses and accepts its options" {
    verify_user_units udiskie.service

    run udiskie --help
    [[ "${output}" == *"--no-file-manager"* && "${output}" == *"--no-tray"* ]]
}

@test "udiskie starts with every session" {
    is_enabled_for_users udiskie.service
}
