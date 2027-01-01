#!/usr/bin/env bats
load helpers

@test "apt-get update works with every repository" {
    run apt-get update --error-on=any

    [[ "${status}" -eq 0 ]]
    [[ "${output}" != *$'\nW: '* ]]
    [[ "${output}" != *$'\nE: '* ]]
}
