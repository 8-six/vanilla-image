#!/usr/bin/env bash
bats_require_minimum_version 1.5.0

readonly FIRST_SETUP_SCRIPTS="/usr/share/org.vanillaos.FirstSetup/vanilla_first_setup/scripts"

bash_completes() {
    local command="$1"

    bash -ic "source /usr/share/bash-completion/bash_completion; _comp_load ${command}; complete -p ${command}" 2>/dev/null
}

candidate_version() {
    local package="$1"

    apt-cache policy "${package}" | awk '/Candidate:/ {print $2}'
}

installed_version() {
    local package="$1"

    dpkg-query -W -f='${Version}' "${package}"
}

is_enabled() {
    local unit="$1"

    [[ "$(systemctl is-enabled "${unit}" 2>/dev/null)" == "enabled" ]]
}

is_enabled_for_users() {
    local unit="$1"

    [[ "$(systemctl --global is-enabled "${unit}" 2>/dev/null)" == "enabled" ]]
}

is_installed() {
    local package="$1"
    local status

    status="$(dpkg-query -W -f='${Status}' "${package}" 2>/dev/null)"

    [[ "${status}" == *" ok installed" ]]
}

is_masked() {
    local unit="$1"

    [[ "$(systemctl is-enabled "${unit}" 2>/dev/null)" == "masked" ]]
}

kernel_version() {
    linux-version list | linux-version sort | tail -n 1
}

pam_rules() {
    local service="$1"
    local type="$2"
    local file

    for file in "${service}" $(awk '$1 == "@include" {print $2}' "/etc/pam.d/${service}"); do
        grep "^${type}[[:space:]]" "/etc/pam.d/${file}" || true
    done
}

verify_user_units() {
    XDG_RUNTIME_DIR="${BATS_TEST_TMPDIR}" systemd-analyze --user --man=no verify "${@/#//usr/lib/systemd/user/}"
}
