#!/usr/bin/env bats
load helpers

@test "First Setup adds new users to the gamemode group" {
    grep -q 'usermod -a -G sudo,adm,lpadmin,gamemode ' "${FIRST_SETUP_SCRIPTS}/user"
}

@test "the gamemode group exists" {
    getent group gamemode
}

@test "the kernel has ntsync" {
    modinfo -k "$(kernel_version)" ntsync >/dev/null
}
