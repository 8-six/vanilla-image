#!/usr/bin/env bats
load helpers

@test "the unused services are removed" {
    local package

    for package in modemmanager setserial strongswan-charon; do
        run ! is_installed "${package}"
    done
}

@test "the unused tools and fonts are removed" {
    local package

    for package in buildah fonts-lohit-deva fonts-noto-cjk fonts-noto-extra imagemagick-7.q16 malcontent-gui \
        orca speech-dispatcher vanilla-backgrounds xinit; do
        run ! is_installed "${package}"
    done
}

@test "the image can mount NFS shares and import OpenVPN profiles" {
    [[ -x /usr/sbin/mount.nfs ]]
    is_installed network-manager-openvpn
}

@test "only the essential drivers are left" {
    local package

    for package in firmware-nvidia-graphics hplip printer-driver-brlaser printer-driver-escpr; do
        run ! is_installed "${package}"
    done

    for package in amd64-microcode bluez firmware-amd-graphics firmware-atheros firmware-b43-installer \
        firmware-brcm80211 firmware-intel-graphics firmware-intel-sound firmware-iwlwifi firmware-mediatek \
        firmware-nvidia-gsp firmware-realtek firmware-sof-signed intel-microcode; do
        is_installed "${package}"
    done
}

@test "First Setup hides the accessibility button" {
    local view

    for view in "${FIRST_SETUP_SCRIPTS%/*}"/views/{welcome,welcome_update,welcome_user}.py; do
        grep -q 'btn_access.set_visible(False)' "${view}"
        python3 -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' "${view}"
    done
}

@test "apt does not update the system by itself" {
    is_masked apt-daily.timer
    is_masked apt-daily-upgrade.timer
}

@test "the scripts of the removed fonts still have a font" {
    local language

    for language in am ar bn bo gu he hi hy ka km kn lo ml my or pa si ta te th; do
        [[ -n "$(fc-list ":lang=${language}" file)" ]]
    done
}

@test "videos keep the codecs of gstreamer1.0-plugins-bad" {
    is_installed gstreamer1.0-plugins-bad
}
