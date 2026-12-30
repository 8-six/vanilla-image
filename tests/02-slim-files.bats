#!/usr/bin/env bats
load helpers

@test "the documentation has only the copyright files" {
    [[ -z "$(find /usr/share/doc -mindepth 2 -type f ! -name copyright)" ]]
    [[ -s /usr/share/doc/bash/copyright ]]
}

@test "the translations are English and Portuguese" {
    [[ -z "$(find /usr/share/locale -mindepth 1 -maxdepth 1 -type d ! -name 'en*' ! -name 'pt*')" ]]
    [[ -n "$(find /usr/share/locale/pt_BR -name '*.mo' -print -quit)" ]]
}
