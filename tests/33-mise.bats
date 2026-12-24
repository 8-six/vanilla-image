#!/usr/bin/env bats
load helpers

setup() {
    export HOME="${BATS_TEST_TMPDIR}"
    export MISE_TRUSTED_CONFIG_PATHS="${HOME}"

    mkdir -p "${HOME}/project"
    echo 'env.PROJECT = "loaded"' > "${HOME}/project/mise.toml"
    cp /etc/skel/.bashrc /etc/skel/.profile "${HOME}"
}

# Types the commands in a terminal, because the hooks need a prompt.
type_in() {
    local shell="$1"

    printf '%s\n' "cd ${HOME}/project" 'echo "project=$PROJECT."' 'cd /' 'echo "outside=$PROJECT."' 'exit' |
        TERM=xterm timeout 30 script -qec "${shell}" /dev/null
}

@test "mise is installed from its repository" {
    is_installed mise
    grep -qx 'Signed-By: /usr/share/keyrings/mise-archive-keyring.asc' /etc/apt/sources.list.d/mise.sources
    [[ -s /usr/share/keyrings/mise-archive-keyring.asc ]]
}

@test "bash and fish load the environment of a project and leave it" {
    local shell

    for shell in "bash" "bash --login" "fish"; do
        run type_in "${shell}"

        [[ "${output}" == *"project=loaded."* ]]
        [[ "${output}" == *"outside=."* ]]
    done
}

# Editors read the environment of the user this way.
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
