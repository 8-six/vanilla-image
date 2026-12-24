#!/usr/bin/env bats
load helpers

@test "GNOME, ibus and Nautilus are removed" {
    local package

    for package in gdm3 gnome-shell gnome-session mutter gnome-control-center gnome-browser-connector \
        xdg-desktop-portal-gnome ibus im-config nautilus gnome-sushi ptyxis yelp; do
        run ! is_installed "${package}"
    done
}

@test "systemd-oomd stays installed" {
    is_installed systemd-oomd
    [[ "$(apt-mark showmanual systemd-oomd)" == "systemd-oomd" ]]
}
