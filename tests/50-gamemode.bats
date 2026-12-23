#!/usr/bin/env bats
load helpers

@test "First Setup adds new users to the gamemode group" {
    grep -q 'usermod -a -G sudo,adm,lpadmin,gamemode ' /usr/share/org.vanillaos.FirstSetup/vanilla_first_setup/scripts/user
}

@test "gamemode is installed" {
    is_installed gamemode
}

# /etc/group is local to each machine.
@test "systemd-sysusers creates the gamemode group at boot" {
    grep -q '^g gamemode ' /usr/lib/sysusers.d/gamemode.conf
}

@test "the gamemode group exists" {
    getent group gamemode
}
