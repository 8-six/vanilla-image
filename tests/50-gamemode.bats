#!/usr/bin/env bats
load helpers

@test "First Setup adds new users to the gamemode group" {
    grep -q 'usermod -a -G sudo,adm,lpadmin,gamemode ' /usr/share/org.vanillaos.FirstSetup/vanilla_first_setup/scripts/user
}

@test "the gamemode group exists" {
    getent group gamemode
}
