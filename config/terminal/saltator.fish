# saltator's fish setup. Your own config.fish still runs; this only adds to it.
# The colors live next to it in saltator-colors.fish, rewritten on every theme change.
status is-interactive; or return

function fish_greeting; end

fish_add_path -g ~/.local/bin ~/.cargo/bin

command -q starship; and starship init fish | source
command -q zoxide; and zoxide init fish --cmd cd | source
command -q eza; and alias ls 'eza --icons --group-directories-first -1'

# lists
abbr -a l ls
abbr -a ll 'ls -l'
abbr -a la 'ls -a'
abbr -a lla 'ls -la'
abbr -a c clear

# git
abbr -a gs 'git status'
abbr -a ga 'git add .'
abbr -a gc 'git commit -am'
abbr -a gd 'git diff'
abbr -a gl 'git log --oneline --graph'
abbr -a gp 'git push'
abbr -a gpl 'git pull'
abbr -a gsw 'git switch'
abbr -a gb 'git branch'
abbr -a gst 'git stash'
abbr -a gsp 'git stash pop'
command -q lazygit; and abbr -a lg lazygit
