#!/usr/bin/env bats
load helpers

@test "incoming traffic is denied by default" {
    grep -qx 'DEFAULT_INPUT_POLICY="DROP"' /etc/default/ufw
}

@test "cups-browsed and rpcbind are masked" {
    is_masked cups-browsed.service
    is_masked rpcbind.service
    is_masked rpcbind.socket
}

@test "ufw starts at boot" {
    is_enabled ufw.service
    grep -qx 'ENABLED=yes' /etc/ufw/ufw.conf
}
