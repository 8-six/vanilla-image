fish_add_path --global ~/.local/bin ~/bin
set -q EDITOR; or set -gx EDITOR micro
set -q VISUAL; or set -gx VISUAL $EDITOR

if status is-interactive
    set -gx MANPAGER "sh -c 'col -bx | bat -l man -p'"
    set -gx MANROFFOPT -c

    function fish_greeting
        fastfetch
    end

    # The options of the replacements differ, so a command with options runs the original.
    function __replace --argument-names original
        set -l replacement $argv[2..]

        function $original --wraps=$original --inherit-variable original --inherit-variable replacement
            if string match -q -- '-*' $argv
                command $original $argv
            else
                $replacement $argv
            end
        end
    end

    __replace cat bat --style=plain --paging=never
    __replace df duf
    __replace diff delta
    __replace du dust
    __replace nano micro
    __replace top btop

    function find --wraps=find
        if string match -q -- '-*' $argv; or test -e "$argv[1]"
            command find $argv
        else
            fd $argv
        end
    end

    function grep --wraps=grep
        if string match -q -- '-*' $argv
            command grep --color=auto $argv
        else
            rg $argv
        end
    end

    # These options mean the same in eza.
    function ls --wraps=ls
        if string match -qr -- '^-[^-]*[^-aAdFhilnrR]' $argv
            command ls --color=auto $argv
        else
            eza -al --group-directories-first --icons=auto $argv
        end
    end

    alias la='eza -a --group-directories-first --icons=auto'
    alias ll='eza -l --group-directories-first --icons=auto'
    alias lt='eza -aT --group-directories-first --icons=auto'
    alias l.='eza -a | string match ".*"'

    alias lg=lazygit
    alias neofetch=fastfetch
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
