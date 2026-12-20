#!/usr/bin/env bash
bats_require_minimum_version 1.5.0

is_installed() {
    local package="$1"
    local status

    status="$(dpkg-query -W -f='${Status}' "${package}" 2>/dev/null)"

    [[ "${status}" == "install ok installed" ]]
}

is_enabled() {
    local unit="$1"

    [[ "$(systemctl is-enabled "${unit}" 2>/dev/null)" == "enabled" ]]
}

is_enabled_for_users() {
    local unit="$1"

    [[ "$(systemctl --global is-enabled "${unit}" 2>/dev/null)" == "enabled" ]]
}

is_masked() {
    local unit="$1"

    [[ "$(systemctl is-enabled "${unit}" 2>/dev/null)" == "masked" ]]
}
