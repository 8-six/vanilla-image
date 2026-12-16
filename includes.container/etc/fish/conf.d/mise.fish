set -l shims $HOME/.local/share/mise/shims

if status is-interactive
    mise activate fish | source
else if not contains $shims $PATH
    set -gx PATH $PATH $shims
end
