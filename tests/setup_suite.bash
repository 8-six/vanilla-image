#!/usr/bin/env bash

setup_suite() {
    if command -v apt-get >/dev/null; then
        export LOCKED_AT_START=no
    else
        export LOCKED_AT_START=yes
    fi

    SYSCONF_DIFF_AT_START="$(
        diff -rq --no-dereference -x hostname -x hosts -x mtab -x resolv.conf /etc /sysconf 2>&1 || true
    )"
    export SYSCONF_DIFF_AT_START

    lpkg --unlock >/dev/null
}
