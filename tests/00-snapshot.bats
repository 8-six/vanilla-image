#!/usr/bin/env bats
load helpers

@test "apt-get update works with every repository" {
    run apt-get update --error-on=any

    [[ "${status}" -eq 0 ]]
    [[ "${output}" != *$'\nW: '* ]]
    [[ "${output}" != *$'\nE: '* ]]
}

@test "every package is at the version of the pinned snapshot" {
    run apt-get -s -o Dir::Etc::SourceList=/etc/apt/sources.list.d/vanilla-base.sources \
        -o Dir::Etc::SourceParts=/nonexistent full-upgrade

    [[ "${output}" == *"0 upgraded, 0 newly installed, 0 to remove"* ]]
}
