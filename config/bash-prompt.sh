# myshell: interactive bash defaults (sourced from /etc/bash.bashrc).
# Prompt:  ~/src/project  main ❯     (❯ turns red after a failed command)
# Set via PROMPT_COMMAND so the PS1 from ~/.bashrc doesn't override it.
[ -z "$PS1" ] && return

__myshell_prompt() {
    local status=$?
    local dir="\[\e[38;2;159;180;255m\]\w\[\e[0m\]"
    local branch=""
    if command -v git >/dev/null 2>&1; then
        branch=$(git symbolic-ref --short HEAD 2>/dev/null || git rev-parse --short HEAD 2>/dev/null)
        [ -n "$branch" ] && branch="  \[\e[38;2;199;155;242m\]$branch\[\e[0m\]"
    fi
    local arrow="\[\e[38;2;143;214;160m\]❯\[\e[0m\]"
    [ $status -ne 0 ] && arrow="\[\e[38;2;242;120;142m\]❯\[\e[0m\]"
    local host=""
    [ -n "$SSH_CONNECTION" ] && host="\[\e[2m\]\u@\h\[\e[0m\] "
    PS1="\[\e]0;\w\a\]${host}${dir}${branch} ${arrow} "
}
case ";$PROMPT_COMMAND;" in
    *";__myshell_prompt;"*) ;;
    *) PROMPT_COMMAND="__myshell_prompt${PROMPT_COMMAND:+;$PROMPT_COMMAND}" ;;
esac

# History: big, shared across terminals, no duplicates.
HISTSIZE=50000
HISTFILESIZE=100000
HISTCONTROL=ignoreboth:erasedups
shopt -s histappend checkwinsize
PROMPT_COMMAND="$PROMPT_COMMAND;history -a"

# Terminal power tools (pre-installed):
#   Ctrl+R  fuzzy history     Ctrl+T  fuzzy file picker     Alt+C  fuzzy cd
#   z <part of a folder name>  jump to a folder you've visited (zoxide)
[ -r /usr/share/doc/fzf/examples/key-bindings.bash ] && . /usr/share/doc/fzf/examples/key-bindings.bash
command -v fd >/dev/null && export FZF_DEFAULT_COMMAND='fd --type f --hidden --exclude .git' FZF_CTRL_T_COMMAND='fd --type f --hidden --exclude .git'
export FZF_DEFAULT_OPTS='--height 40% --layout reverse --border rounded --color bg+:#1b1f33,hl:#9fb4ff,hl+:#9fb4ff,pointer:#c79bf2,prompt:#8fd6a0'
command -v zoxide >/dev/null && eval "$(zoxide init bash)"

# Small conveniences. ~/.bashrc runs after this file and sets its own `ls`
# alias, so ours are applied on the first prompt (only where the user hasn't
# defined something other than Debian's default).
__myshell_aliases() {
    [ -n "$__myshell_aliases_done" ] && return
    __myshell_aliases_done=1
    if command -v eza >/dev/null; then
        case "$(alias ls 2>/dev/null)" in ""|"alias ls='ls --color=auto'") alias ls='eza --group-directories-first' ;; esac
        alias ll >/dev/null 2>&1 || alias ll='eza -l --git --group-directories-first'
        alias la >/dev/null 2>&1 || alias la='eza -la --git --group-directories-first'
        alias tree >/dev/null 2>&1 || alias tree='eza --tree'
    else
        alias ll >/dev/null 2>&1 || alias ll='ls -lh'
        alias la >/dev/null 2>&1 || alias la='ls -lAh'
    fi
    # Debian renames these (name clashes): use the usual names.
    command -v bat >/dev/null || ! command -v batcat >/dev/null || alias bat='batcat'
    command -v fd >/dev/null || ! command -v fdfind >/dev/null || alias fd='fdfind'
}
PROMPT_COMMAND="__myshell_aliases;$PROMPT_COMMAND"
alias grep='grep --color=auto'
alias open='xdg-open'
