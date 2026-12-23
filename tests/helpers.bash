#!/usr/bin/env bash
bats_require_minimum_version 1.5.0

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

    # The first word is "hold" for a held package.
    [[ "${status}" == *" ok installed" ]]
}

is_masked() {
    local unit="$1"

    [[ "$(systemctl is-enabled "${unit}" 2>/dev/null)" == "masked" ]]
}

kernel_version() {
    linux-version list | linux-version sort | tail -n 1
}

# Prints the PAM rules of a service for one type, with its included files.
pam_rules() {
    local service="$1"
    local type="$2"
    local file

    for file in "${service}" $(awk '$1 == "@include" {print $2}' "/etc/pam.d/${service}"); do
        grep "^${type}[[:space:]]" "/etc/pam.d/${file}" || true
    done
}
