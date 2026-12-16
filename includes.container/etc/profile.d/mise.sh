# Graphical apps inherit this PATH. The shims come last, so a Python from mise does not replace the one of the system.
case ":$PATH:" in
    *":$HOME/.local/share/mise/shims:"*) ;;
    *) export PATH="$PATH:$HOME/.local/share/mise/shims" ;;
esac
