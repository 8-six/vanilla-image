#!/usr/bin/env bats
load helpers

@test "apt-get update works with every repository" {
    run apt-get update --error-on=any

    [[ "${status}" -eq 0 ]]
    [[ "${output}" != *$'\nW: '* ]]
    [[ "${output}" != *$'\nE: '* ]]
}

@test "the third-party repositories cannot replace a Debian package" {
    local host

    for host in $(sed -n 's#^URIs: https://\([^/]*\).*#\1#p' \
        /etc/apt/sources.list.d/{1password,noctalia,sunshine,tailscale}.sources); do
        apt-cache policy | grep -B2 "origin ${host}$" | grep -q '^ 100 '
    done
}
