#!/usr/bin/env bats
load helpers

@test "GNOME, ibus and Nautilus are removed" {
    local package

    for package in gdm3 gnome-shell gnome-session mutter gnome-control-center gnome-browser-connector \
        xdg-desktop-portal-gnome ibus im-config nautilus gnome-sushi ptyxis yelp; do
        run ! is_installed "${package}"
    done
}

@test "GNOME leaves no files" {
    local path

    for path in /etc/gnome-remote-desktop /usr/lib/systemd/system/fix-gdm-permissions.service \
        /usr/lib/x86_64-linux-gnu/gnome-software /usr/share/gnome-shell/extensions \
        /usr/share/glib-2.0/schemas/90-vanilla-gnome-vso-extension.gschema.override \
        /var/lib/gnome-remote-desktop; do
        [[ ! -e "${path}" ]]
    done
}

@test "systemd-oomd stays installed" {
    is_installed systemd-oomd
    [[ "$(apt-mark showmanual systemd-oomd)" == "systemd-oomd" ]]
}

@test "vso can set up its container without Ptyxis" {
    run ! is_installed ptyxis
    setup-vso-terminal --non-interactive
}
