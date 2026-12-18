# yazi を起動し、終了時のディレクトリへ移動する（alias y / yazi、Ctrl-e のウィジェット）
function yazi-launch() {
    local tmp cwd

    tmp=$(mktemp -t yazi-cwd.XXXXXX) || return 1

    # ウィジェット（Ctrl-e）から呼ばれたときは ZLE の表示を退避し、端末を yazi に渡す
    [[ -n "$WIDGET" ]] && zle -I
    # alias yazi=yazi-launch に引っかからないよう command で本体を呼ぶ
    command yazi --cwd-file="$tmp" </dev/tty >/dev/tty 2>&1

    cwd=$(<"$tmp")
    rm -f -- "$tmp"
    # 空（Q で終了など）や移動なしなら何もしない。空白入りパスも 1 引数として渡す。
    # zoxide の --cmd cd で置き換わった cd ではなく builtin cd を使う（zoxide の記録は chpwd フックで行われる）
    if [[ -n "$cwd" && "$cwd" != "$PWD" ]]; then
        builtin cd -- "$cwd"
    fi

    [[ -n "$WIDGET" ]] && zle reset-prompt
    return 0
}

zle -N yazi-launch
bindkey '^e' yazi-launch
