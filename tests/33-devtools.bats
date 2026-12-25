#!/usr/bin/env bats
load helpers

setup() {
    export HOME="${BATS_TEST_TMPDIR}"
    export MISE_TRUSTED_CONFIG_PATHS="${HOME}"

    mkdir -p "${HOME}/project"
    echo 'env.PROJECT = "loaded"' > "${HOME}/project/mise.toml"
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
    echo 'env._.path = "/project-tools"' > "${HOME}/project/mise.toml"
    cd "${HOME}/project"

    [[ "$(bash -lic 'echo "${PATH}"' 2>/dev/null)" == *"/project-tools:"* ]]
    [[ "$(fish -lic 'string join : $PATH' 2>/dev/null)" == *"/project-tools:"* ]]
}

@test "scripts do not activate mise" {
    [[ "$(bash -c 'type -t mise')" == "file" ]]
    [[ "$(fish -c 'type -t mise')" == "file" ]]
}

@test "bash and fish complete the commands of mise" {
    bash -ic 'source /usr/share/bash-completion/bash_completion; _comp_load mise; complete -p mise' 2>/dev/null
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
}

@test "git shows diffs with delta and downloads LFS files" {
    cd "${HOME}"
    git init -q .
    [[ "$(git var GIT_PAGER)" == "delta" ]]
    [[ "$(git config filter.lfs.process)" == "git-lfs filter-process" ]]
}

@test "First Setup creates users with fish" {
    grep -q '^adduser .* --gecos ' /usr/share/org.vanillaos.FirstSetup/vanilla_first_setup/scripts/user
    run ! grep -q '/bin/bash ' /usr/share/org.vanillaos.FirstSetup/vanilla_first_setup/scripts/user

    adduser --quiet --disabled-password --gecos "" shelltest
    [[ "$(getent passwd shelltest)" == *":/usr/bin/fish" ]]
    deluser --quiet --remove-home shelltest
}

@test "fish loads without errors and finds the programs of the user" {
    mkdir -p "${HOME}/.local/bin"

    run fish -lic true
    [[ "${status}" -eq 0 && -z "${output}" ]]
    [[ "$(fish -lc 'string join : $PATH')" == *"${HOME}/.local/bin"* ]]
}

# eza reads the paths from stdin when it is not a terminal.
in_terminal() {
    TERM=xterm timeout 30 script -qec "fish -ic '$1'" /dev/null | tr -d '\r'
}

@test "the fish aliases run the developer tools, and scripts keep the originals" {
    cd "${HOME}"
    echo hello >.note
    mkdir folder

    [[ "$(in_terminal 'l.')" == *".note"* ]]
    [[ "$(in_terminal 'ls')" == *"folder"*".note"* ]]
    [[ "$(in_terminal 'cat .note')" == *"hello"* ]]
    [[ "$(in_terminal 'du')" == *"┌"* ]]
    [[ "$(in_terminal 'df')" == *"MOUNTED ON"* ]]
    [[ "$(in_terminal 'find fold')" == *"folder"* ]]
    [[ "$(in_terminal 'grep "h\w+o" .note')" == *"hello"* ]]

    [[ "$(fish -ic 'du -s .note')" == "$(du -s .note)" ]]
    [[ "$(fish -ic 'df -h /')" == Filesystem* ]]
    [[ "$(fish -ic 'find . -name .note')" == "./.note" ]]
    [[ "$(fish -ic 'grep -c "h.*o" .note')" == "1" ]]
    [[ "$(fish -c 'type -t cat df du find' | sort -u)" == "file" ]]
}

@test "micro is the editor unless the user chose one" {
    [[ "$(env -u EDITOR -u VISUAL fish -c 'echo $EDITOR $VISUAL')" == "micro micro" ]]
    [[ "$(env -u VISUAL EDITOR=nano fish -c 'echo $EDITOR $VISUAL')" == "nano nano" ]]
}
