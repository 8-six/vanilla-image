#!/usr/bin/env bash

# The image hides dpkg and apt until lpkg unlocks them.
setup_suite() {
    if command -v apt-get >/dev/null; then
        export LOCKED_AT_START=no
    else
        export LOCKED_AT_START=yes
    fi

    lpkg --unlock >/dev/null
}
