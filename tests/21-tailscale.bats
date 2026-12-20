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

@test "apt-get update works with every repository" {
    run apt-get update

    [[ "${status}" -eq 0 ]]
    [[ "${output}" != *$'\nW: '* ]]
    [[ "${output}" != *$'\nE: '* ]]
}
