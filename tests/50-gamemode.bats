#!/usr/bin/env bats
load helpers

@test "gamemode is installed" {
    is_installed gamemode
}

@test "systemd-sysusers creates the gamemode group at boot" {
    run systemd-sysusers --dry-run

    [[ "${output}" == *"group 'gamemode'"* ]]
}

@test "First Setup adds new users to the gamemode group" {
    grep -q 'usermod -a -G sudo,adm,lpadmin,gamemode ' /usr/share/org.vanillaos.FirstSetup/vanilla_first_setup/scripts/user
}
