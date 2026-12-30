#!/usr/bin/env bats
load helpers

@test "the documentation has only the copyright files" {
    [[ -z "$(find /usr/share/doc -mindepth 2 -type f ! -name copyright ! -path '*/1password/examples/*')" ]]
    [[ -s /usr/share/doc/fish/copyright ]]
}

@test "the translations are English and Portuguese" {
    [[ -z "$(find /usr/share/locale -mindepth 2 -type f ! -path '*/locale/en[/_]*' ! -path '*/locale/pt[/_]*')" ]]
    [[ -n "$(find /usr/share/locale/pt_BR -name '*.mo' -print -quit)" ]]
}
