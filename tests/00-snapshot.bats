#!/usr/bin/env bats
load helpers

@test "apt-get update works with every repository" {
    run apt-get update --error-on=any

    [[ "${status}" -eq 0 ]]
    [[ "${output}" != *$'\nW: '* ]]
    [[ "${output}" != *$'\nE: '* ]]
}

# Only the Debian repository has snapshots.
@test "every package is at the version of the pinned snapshot" {
    run apt-get -s -o Dir::Etc::SourceList=/etc/apt/sources.list.d/vanilla-base.sources \
        -o Dir::Etc::SourceParts=/nonexistent full-upgrade

    [[ "${output}" == *"0 upgraded, 0 newly installed, 0 to remove"* ]]
}

@test "the Debian repository is a snapshot" {
    grep -qxE 'URIs: https://repo3\.vanillaos\.org/[0-9]{8}T[0-9]{6}Z' /etc/apt/sources.list.d/vanilla-base.sources
}

# A held package is not in the list of upgrades, so the test of the snapshot does not see an old kernel.
