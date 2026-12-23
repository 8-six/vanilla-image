#!/usr/bin/env bash

# Saves the state of the image before the tests change it.
setup_suite() {
    # The image hides dpkg and apt until lpkg unlocks them.
    if command -v apt-get >/dev/null; then
        export LOCKED_AT_START=no
    else
        export LOCKED_AT_START=yes
    fi

    # The tests change files in /etc. The container runtime replaces the excluded files.
    SYSCONF_DIFF_AT_START="$(
        diff -rq --no-dereference -x hostname -x hosts -x mtab -x resolv.conf /etc /sysconf 2>&1 || true
    )"
    export SYSCONF_DIFF_AT_START

    lpkg --unlock >/dev/null
}
