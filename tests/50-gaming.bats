#!/usr/bin/env bats
load helpers

@test "the gamemode group exists" {
    getent group gamemode
}

@test "the kernel has ntsync" {
    modinfo -k "$(kernel_version)" ntsync >/dev/null
}
