#!/usr/bin/env bats
load helpers

@test "the unused services are removed" {
    local package

    for package in modemmanager network-manager-openvpn nfs-common openvpn rpcbind setserial strongswan-charon; do
        run ! is_installed "${package}"
    done
}

@test "the unused tools and fonts are removed" {
    local package

    for package in buildah fonts-lohit-deva fonts-noto-extra imagemagick-7.q16 malcontent-gui xinit; do
        run ! is_installed "${package}"
    done
}

@test "apt does not update the system by itself" {
    is_masked apt-daily.timer
    is_masked apt-daily-upgrade.timer
}

@test "the scripts of the removed fonts still have a font" {
    local language

    for language in am ar bn bo gu he hi hy ja ka km kn ko lo ml my or pa si ta te th zh-cn; do
        [[ -n "$(fc-list ":lang=${language}" file)" ]]
    done
}

@test "videos keep the codecs of gstreamer1.0-plugins-bad" {
    is_installed gstreamer1.0-plugins-bad
}
