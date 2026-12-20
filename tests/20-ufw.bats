#!/usr/bin/env bats
load helpers

@test "ufw is installed and starts at boot" {
    is_installed ufw
    is_enabled ufw.service
    grep -qx 'ENABLED=yes' /etc/ufw/ufw.conf
}

@test "incoming traffic is denied by default" {
    grep -qx 'DEFAULT_INPUT_POLICY="DROP"' /etc/default/ufw
}

@test "rpcbind is masked" {
    is_masked rpcbind.service
    is_masked rpcbind.socket
}
