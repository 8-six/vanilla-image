#!/usr/bin/env bats
load helpers

@test "English and Portuguese work" {
    local language

    for language in en_US pt_BR; do
        [[ "$(LC_ALL="${language}.UTF-8" locale charmap 2>&1)" == "UTF-8" ]]
    done

    [[ "$(LC_ALL=pt_BR.UTF-8 date -d 2026-02-01 +%B)" == "fevereiro" ]]
}

@test "First Setup offers only the installed languages" {
    local languages

    languages="$(cd "${FIRST_SETUP_SCRIPTS%/*/*}" &&
        python3 -c 'import builtins; builtins._ = str; import vanilla_first_setup.core.languages as l; print(*sorted(l.all_locales))')"

    [[ "${languages}" == "en_US.UTF-8 pt_BR.UTF-8" ]]
}
