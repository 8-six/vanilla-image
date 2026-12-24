if status is-interactive; and test "$MISE_FISH_AUTO_ACTIVATE" != 0
    mise activate fish | source
end
