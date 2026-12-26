#!/usr/bin/env bats
load helpers

setup() {
    export HOME="${BATS_TEST_TMPDIR}"
    export MISE_TRUSTED_CONFIG_PATHS="${HOME}"

    mkdir -p "${HOME}/project"
    echo 'env.PROJECT = "loaded"' >"${HOME}/project/mise.toml"
    cp /etc/skel/.bashrc /etc/skel/.profile "${HOME}"
}

type_in() {
    local shell="$1"

    printf '%s\n' "cd ${HOME}/project" 'echo "project=$PROJECT."' 'cd /' 'echo "outside=$PROJECT."' 'exit' |
        TERM=xterm timeout 30 script -qec "${shell}" /dev/null
}

@test "bash and fish load the environment of a project and leave it" {
    local shell

    for shell in "bash" "bash --login" "fish"; do
        run type_in "${shell}"

        [[ "${output}" == *"project=loaded."* ]]
        [[ "${output}" == *"outside=."* ]]
    done
}

@test "bash and fish load the .envrc of a project next to mise" {
    local shell

    echo 'env.FROM_MISE = "mise"' >"${HOME}/project/mise.toml"
    echo 'export PROJECT="${FROM_MISE}+direnv"' >"${HOME}/project/.envrc"
    direnv allow "${HOME}/project"

    for shell in bash fish; do
        run type_in "${shell}"

        [[ "${output}" == *"project=mise+direnv."* ]]
        [[ "${output}" == *"outside=."* ]]
    done
}

@test "a login shell without a prompt finds the tools" {
    echo 'env._.path = "/project-tools"' >"${HOME}/project/mise.toml"
    cd "${HOME}/project"

    [[ "$(bash -lic 'echo "${PATH}"' 2>/dev/null)" == *"/project-tools:"* ]]
    [[ "$(fish -lic 'string join : $PATH' 2>/dev/null)" == *"/project-tools:"* ]]
}

@test "scripts do not activate mise" {
    [[ "$(bash -c 'type -t mise')" == "file" ]]
    [[ "$(fish -c 'type -t mise')" == "file" ]]
}

@test "bash and fish complete the commands of mise" {
    bash_completes mise
    [[ "$(fish -c 'complete -C "mise activ"')" == activate* ]]
}

@test "self-update points to ABRoot" {
    run mise self-update --yes

    [[ "${status}" -ne 0 ]]
    [[ "${output}" == *"pkexec abroot upgrade"* ]]
}

@test "bat and fd have their usual names" {
    cd "${HOME}"
    echo hello >note.txt

    [[ "$(bat --plain note.txt)" == "hello" ]]
    [[ "$(fd note)" == "note.txt" ]]

    bash_completes bat
    [[ "$(fish -c 'complete -C "bat --pag"')" == *"--paging"* ]]
}

@test "git shows diffs with delta and downloads LFS files" {
    cd "${HOME}"
    git init -q .
    [[ "$(git var GIT_PAGER)" == "delta" ]]
    [[ "$(git config filter.lfs.process)" == "git-lfs filter-process" ]]
}
