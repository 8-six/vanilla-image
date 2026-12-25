fish_add_path --global ~/.local/bin ~/bin
set -q EDITOR; or set -gx EDITOR micro
set -q VISUAL; or set -gx VISUAL $EDITOR

if status is-interactive
    set -gx MANPAGER "sh -c 'col -bx | bat -l man -p'"
    set -gx MANROFFOPT -c

    function fish_greeting
        fastfetch
    end

    alias ls='eza -al --group-directories-first --icons=auto'
    alias la='eza -a --group-directories-first --icons=auto'
    alias ll='eza -l --group-directories-first --icons=auto'
    alias lt='eza -aT --group-directories-first --icons=auto'
    alias l.='eza -a | string match ".*"'

    alias cat='bat --style=plain --paging=never'
    alias lg=lazygit
    alias nano=micro
    alias neofetch=fastfetch
    alias top=btop

    # The options of the replacements differ, so a command with options runs the original.
    function __has_options
        string match -q -- '* -*' " $argv"
    end

    function df --wraps=df
        if __has_options $argv
            command df $argv
        else
            duf $argv
        end
    end

    function diff --wraps=diff
        if __has_options $argv
            command diff $argv
        else
            delta $argv
        end
    end

    function du --wraps=du
        if __has_options $argv
            command du $argv
        else
            dust $argv
        end
    end

    function find --wraps=find
        if __has_options $argv; or test -e "$argv[1]"
            command find $argv
        else
            fd $argv
        end
    end

    function grep --wraps=grep
        if __has_options $argv
            command grep --color=auto $argv
        else
            rg $argv
        end
    end

    alias psmem='ps aux --sort=-%mem | head'

    alias ..='cd ..'
    alias ...='cd ../..'
    alias ....='cd ../../..'

    function history --wraps=history
        builtin history --show-time='%F %T ' $argv
    end

    function backup --argument-names file
        cp -r $file $file.bak
    end

    function __last_command
        echo $history[1]
    end

    abbr --add '!!' --position anywhere --function __last_command
end
