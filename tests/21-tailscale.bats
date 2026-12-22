#!/usr/bin/env bats
load helpers

@test "tailscale is installed and starts at boot" {
    is_installed tailscale
    is_enabled tailscaled.service
}

@test "the repository uses the installed key" {
    grep -qx 'Signed-By: /usr/share/keyrings/tailscale-archive-keyring.gpg' /etc/apt/sources.list.d/tailscale.sources
    [[ -s /usr/share/keyrings/tailscale-archive-keyring.gpg ]]
}

@test "ufw accepts direct connections on the port of tailscaled" {
    local port

    port="$(sed -n 's/^PORT="\?\([0-9]*\)"\?$/\1/p' /etc/default/tailscaled)"

    grep -qx -- "-A ufw-user-input -p udp --dport ${port} -j ACCEPT" /etc/ufw/user.rules
    grep -qx -- "-A ufw6-user-input -p udp --dport ${port} -j ACCEPT" /etc/ufw/user6.rules
}
