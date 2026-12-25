#!/usr/bin/env bats
load helpers

setup() {
    export HOME="${BATS_TEST_TMPDIR}"
    cd "${BATS_TEST_TMPDIR}"
}

@test "bat and fd have their usual names" {
    echo hello >note.txt

    [[ "$(bat --plain note.txt)" == "hello" ]]
    [[ "$(fd note)" == "note.txt" ]]
}

@test "direnv and mise load the variables of a project in bash and fish" {
    local shell

    mkdir project
    echo 'export FROM_DIRENV=yes' >project/.envrc
    printf '[env]\nFROM_MISE = "yes"\n' >project/mise.toml
    direnv allow project
    mise trust project/mise.toml

    for shell in bash fish; do
        run timeout 30 script -qec "${shell} -i" /dev/null <<<'cd project
echo "result: $FROM_DIRENV $FROM_MISE"
exit'
        [[ "${output}" == *"result: yes yes"* ]]
    done
}

@test "git shows diffs with delta and downloads LFS files" {
    git init -q .
    [[ "$(git var GIT_PAGER)" == "delta" ]]
    [[ "$(git config filter.lfs.process)" == "git-lfs filter-process" ]]
}
