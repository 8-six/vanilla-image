#!/usr/bin/env bats
load helpers

@test "First Setup adds new users to the gamemode group" {
    grep -q 'usermod -a -G sudo,adm,lpadmin,gamemode ' "${FIRST_SETUP_SCRIPTS}/user"
}

@test "First Setup creates users with fish" {
    grep -q '^adduser .* --gecos ' "${FIRST_SETUP_SCRIPTS}/user"
    run ! grep -q '/bin/bash ' "${FIRST_SETUP_SCRIPTS}/user"

    adduser --quiet --disabled-password --gecos "" shelltest
    [[ "$(getent passwd shelltest)" == *":/usr/bin/fish" ]]
    deluser --quiet --remove-home shelltest
}
