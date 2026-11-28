# Привітання fish: fastfetch у новому вікні терміналу (не в терміналі Neovim/VSCodium і не по SSH)
function fish_greeting
    if status is-interactive; and test -z "$NVIM"; and test -z "$SSH_TTY"; and test "$TERM_PROGRAM" != vscode
        fastfetch
    end
end
