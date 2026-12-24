#!/usr/bin/env bats
load helpers

@test "tailscaled starts at boot" {
    is_enabled tailscaled.service
}

@test "ufw accepts direct connections on the port of tailscaled" {
    local port

    port="$(sed -n 's/^PORT="\?\([0-9]*\)"\?$/\1/p' /etc/default/tailscaled)"

    grep -qx -- "-A ufw-user-input -p udp --dport ${port} -j ACCEPT" /etc/ufw/user.rules
    grep -qx -- "-A ufw6-user-input -p udp --dport ${port} -j ACCEPT" /etc/ufw/user6.rules
}
