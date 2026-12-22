#!/usr/bin/env bats
load helpers

@test "dpkg has no broken or half-removed packages" {
    [[ -z "$(dpkg --audit)" ]]
    [[ -z "$(dpkg -l | awk '/^rc/')" ]]
    apt-get check
}

@test "GNOME, ibus and Nautilus are removed" {
    local package

    for package in gdm3 gnome-shell gnome-session mutter gnome-control-center gnome-browser-connector \
        xdg-desktop-portal-gnome ibus im-config nautilus gnome-sushi ptyxis yelp; do
        run ! is_installed "${package}"
    done
}

@test "no unit link points to a missing unit" {
    [[ -z "$(find /etc/systemd -xtype l)" ]]
}

@test "systemd-oomd stays installed" {
    is_installed systemd-oomd
    [[ "$(apt-mark showmanual systemd-oomd)" == "systemd-oomd" ]]
}

@test "the files that the base image added without a package are gone" {
    local file

    for file in /etc/gdm3/custom.conf \
        /usr/share/nautilus-python/extensions/nautilus_open_any_terminal.py \
        /usr/share/glib-2.0/schemas/90-nautilus-terminal-rightclick.gschema.override \
        /etc/opt/chrome/native-messaging-hosts/org.gnome.chrome_gnome_shell.json; do
        [[ ! -e "${file}" && ! -L "${file}" ]]
    done
}

@test "the GNOME apps and services without use in Noctalia are removed" {
    local package

    for package in gnome-disk-utility gnome-color-manager gnome-online-accounts gnome-user-share rygel \
        localsearch tinysparql gnome-pkg-tools ssh-askpass-gnome vanilla-gnome-default-settings; do
        run ! is_installed "${package}"
    done
}

@test "the GNOME session of First Setup is gone" {
    [[ ! -e /usr/lib/systemd/user/gnome-session@firstsetup.target.d ]]
}

@test "the GSettings schemas compile" {
    glib-compile-schemas --dry-run --strict /usr/share/glib-2.0/schemas
}
