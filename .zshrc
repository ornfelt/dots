#If you come from bash you might have to change your $PATH.
# export PATH=$HOME/bin:/usr/local/bin:$PATH

# https://thevaluable.dev/zsh-install-configure-mouseless/
USE_OH_MY_ZSH=false

if $USE_OH_MY_ZSH; then
    # Path to oh-my-zsh installation
    export ZSH="$HOME/.oh-my-zsh"
fi

export VISUAL=nvim
export EDITOR=nvim
# /usr/local/share/tessdata doesn't exist (tesseract warns and uses its own):
#export TESSDATA_PREFIX=/usr/local/share/tessdata

# Set name of the theme to load --- if set to "random", it will
# load a random theme each time oh-my-zsh is loaded, in which case,
# to know which specific one was loaded, run: echo $RANDOM_THEME
# See https://github.com/ohmyzsh/ohmyzsh/wiki/Themes
if $USE_OH_MY_ZSH; then
    ZSH_THEME="clean"
fi

# Set list of themes to pick from when loading at random
# Setting this variable when ZSH_THEME=random will cause zsh to load
# a theme from this variable instead of looking in $ZSH/themes/
# If set to an empty array, this variable will have no effect.
# ZSH_THEME_RANDOM_CANDIDATES=( "robbyrussell" "agnoster" )

# Uncomment the following line to use case-sensitive completion.
# CASE_SENSITIVE="true"

# Uncomment the following line to use hyphen-insensitive completion.
# Case-sensitive completion must be off. _ and - will be interchangeable.
# HYPHEN_INSENSITIVE="true"

# Uncomment the following line to disable bi-weekly auto-update checks.
# DISABLE_AUTO_UPDATE="true"

# Uncomment the following line to automatically update without prompting.
# DISABLE_UPDATE_PROMPT="true"

# Uncomment the following line to change how often to auto-update (in days).
# export UPDATE_ZSH_DAYS=13

# Uncomment the following line if pasting URLs and other text is messed up.
# DISABLE_MAGIC_FUNCTIONS="true"

# Uncomment the following line to disable colors in ls.
# DISABLE_LS_COLORS="true"

# Uncomment the following line to disable auto-setting terminal title.
# DISABLE_AUTO_TITLE="true"

# Uncomment the following line to enable command auto-correction.
# ENABLE_CORRECTION="true"

# Uncomment the following line to display red dots whilst waiting for completion.
# Caution: this setting can cause issues with multiline prompts (zsh 5.7.1 and newer seem to work)
# See https://github.com/ohmyzsh/ohmyzsh/issues/5765
# COMPLETION_WAITING_DOTS="true"

# Uncomment the following line if you want to disable marking untracked files
# under VCS as dirty. This makes repository status check for large repositories
# much, much faster.
# DISABLE_UNTRACKED_FILES_DIRTY="true"

# Uncomment the following line if you want to change the command execution time
# stamp shown in the history command output.
# You can set one of the optional three formats:
# "mm/dd/yyyy"|"dd.mm.yyyy"|"yyyy-mm-dd"
# or set a custom format using the strftime function format specifications,
# see 'man strftime' for details.
# HIST_STAMPS="mm/dd/yyyy"

# Would you like to use another custom folder than $ZSH/custom?
# ZSH_CUSTOM=/path/to/new-custom-folder

# Which plugins would you like to load?
# Standard plugins can be found in $ZSH/plugins/
# Custom plugins may be added to $ZSH_CUSTOM/plugins/
# Example format: plugins=(rails git textmate ruby lighthouse)
# Add wisely, as too many plugins slow down shell startup.
plugins=(
	git
	archlinux
	extract
	z
	vi-mode
	colorize
	zsh-syntax-highlighting
	zsh-autosuggestions
	)

if $USE_OH_MY_ZSH; then
    source $ZSH/oh-my-zsh.sh
else
    # setup zsh without dependencies
    setopt AUTO_CD                  # Go to dir path without using cd.
    setopt AUTO_PUSHD               # Push the old directory onto the stack on cd.
    setopt PUSHD_IGNORE_DUPS        # Do not store duplicates in the stack.
    setopt PUSHD_SILENT             # Do not print the directory stack after pushd or popd.
    setopt CORRECT                  # Spelling correction
    setopt CDABLE_VARS              # Change directory to a path stored in a variable.
    setopt EXTENDED_GLOB            # Use extended globbing syntax.

    # History settings
    HISTFILE=$HOME/.zsh_history
    # How many commands to keep in memory and on disk
    HISTSIZE=100000
    SAVEHIST=100000

    setopt APPEND_HISTORY          # append to the history file, don't overwrite
    setopt SHARE_HISTORY           # share history across all sessions
    setopt INC_APPEND_HISTORY      # write each command to $HISTFILE as it's run
    #setopt INC_APPEND_HISTORY_TIME # store timestamps
    setopt EXTENDED_HISTORY         # Write the history file in the ':start:elapsed;command' format.
    setopt HIST_EXPIRE_DUPS_FIRST   # Expire a duplicate event first when trimming history.
    setopt HIST_IGNORE_DUPS         # Do not record an event that was just recorded again.
    setopt HIST_IGNORE_ALL_DUPS     # Delete an old recorded event if a new event is a duplicate.
    #setopt HIST_REDUCE_BLANKS       # trim extra spaces
    setopt HIST_FIND_NO_DUPS        # Do not display a previously found event.
    setopt HIST_IGNORE_SPACE        # Do not record an event starting with a space.
    setopt HIST_SAVE_NO_DUPS        # Do not write a duplicate event to the history file.
    setopt HIST_VERIFY              # Do not execute immediately upon history expansion.

    if [ -f ~/.zsh/zsh-autosuggestions/zsh-autosuggestions.zsh ]; then
        source ~/.zsh/zsh-autosuggestions/zsh-autosuggestions.zsh
    fi

    ZSH_AUTOSUGGEST_STRATEGY=(history completion)

    if [ -f ~/.zsh/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]; then
        source ~/.zsh/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
    fi

    #autoload -Uz vcs_info
    #precmd() { vcs_info }
    #
    ## Setup vcs_info to display branch info
    #zstyle ':vcs_info:*' enable git
    #zstyle ':vcs_info:git:*' branchformat '(%b)'
    #
    #setopt PROMPT_SUBST
    # custom prompt
    # display with time
    #PROMPT='%F{green}%*%f %F{blue}%~%f %F{red}${vcs_info_msg_0_}%f$ '
    # display without time
    #PROMPT='%F{cyan}%~%f %F{red}${vcs_info_msg_0_}%f$ '
    # use color 12 and display current dir name instead of entire path
    #PROMPT='%F{12}%1~%f $ '
    # display name, cwd, and git branch if any
    #PROMPT='%F{12}%n:%1~%f ${vcs_info_msg_0_} $ '

    # new prompt
    fpath=($HOME/.config/zsh $fpath)
    source $HOME/.config/zsh/prompt
    #source $HOME/.config/zsh/prompt_alt

    alias d='dirs -v'
    for index ({1..9}) alias "$index"="cd +${index}"; unset index

    source $HOME/.config/zsh/completion.zsh

    # Enable predictive typing suggestions
    autoload -U compinit
    compinit

    USE_VIM_PLUGIN=false
    #USE_VIM_PLUGIN=true

    if $USE_VIM_PLUGIN; then
        # https://github.com/jeffreytse/zsh-vi-mode
        ZVM_SYSTEM_CLIPBOARD_ENABLED=true
        ZVM_CLIPBOARD_COPY_CMD='xclip -selection clipboard'
        ZVM_CLIPBOARD_PASTE_CMD='xclip -selection clipboard -o'
        source $HOME/.zsh/zsh-vi-mode/zsh-vi-mode.plugin.zsh
    else
        # Vi mode
        bindkey -v
        export KEYTIMEOUT=1

        # Add Vi text-objects for brackets and quotes
        autoload -Uz select-bracketed select-quoted
        zle -N select-quoted
        zle -N select-bracketed
        for km in viopp visual; do
            bindkey -M $km -- '-' vi-up-line-or-history
            for c in {a,i}${(s..)^:-\'\"\`\|,./:;=+@}; do
                bindkey -M $km $c select-quoted
            done
            for c in {a,i}${(s..)^:-'()[]{}<>bB'}; do
                bindkey -M $km $c select-bracketed
            done
        done

        # edit current command line with vim (vim-mode, then CTRL-v)
        autoload -Uz edit-command-line
        zle -N edit-command-line
        bindkey -M vicmd '^v' edit-command-line
    fi

    export ZSH_SYSTEM_CLIPBOARD_METHOD=xsc
    #export ZSH_SYSTEM_CLIPBOARD_METHOD=xsp
    source $HOME/.zsh/zsh-system-clipboard/zsh-system-clipboard.zsh

    # Increment a number
    autoload -Uz incarg
    zle -N incarg
    bindkey -M vicmd '^a' incarg

    # Safer pasting (handles multi-line paste better)
    autoload -Uz bracketed-paste-magic url-quote-magic
    zle -N bracketed-paste bracketed-paste-magic
    zle -N self-insert url-quote-magic

    # If the command line starts with cd or mkdir
    # then typing '#' will insert '\#' instead.
    #function _hash_escape_after_cmd() {
    #    if [[ $LBUFFER == (cd|mkdir)(|[[:space:]]*) ]]; then
    #        LBUFFER+='\#'
    #    else
    #        LBUFFER+='#'
    #    fi
    #}
    # If previous char is c (case insensitive)
    # then typing '#' will insert '\#' instead.
    function _hash_escape_after_cmd() {
        local prev="${LBUFFER[-1]}"
        if [[ -n "$prev" && "$prev" == [cC] ]]; then
            LBUFFER+='\#'
        else
            LBUFFER+='#'
        fi
    }

    zle -N _hash_escape_after_cmd
    bindkey '#' _hash_escape_after_cmd

    if [ $(command -v "fzf") ]; then
        source $HOME/.config/zsh/scripts_fzf.zsh
    fi

    ...() { cd ../..; }
fi

# Custom tab completions per project / exe: every ~/.config/zsh/completions/*.zsh
# (completions/_lib.zsh describes the shape; a new file there is loaded by the next shell).
# CUSTOM_COMPLETION_AUTO=false: Tab completes files as usual and only the key
# (CUSTOM_COMPLETION_KEY, Alt+s) uses them. The key is always on
CUSTOM_COMPLETION_AUTO=true
CUSTOM_COMPLETION_KEY='^[s'
[ -f $HOME/.config/zsh/completions/_lib.zsh ] && source $HOME/.config/zsh/completions/_lib.zsh

# User configuration

# export MANPATH="/usr/local/man:$MANPATH"

# Preferred editor for local and remote sessions
# if [[ -n $SSH_CONNECTION ]]; then
#   export EDITOR='vim'
# else
#   export EDITOR='mvim'
# fi

# Compilation flags
# export ARCHFLAGS="-arch x86_64"

# Set personal aliases, overriding those provided by oh-my-zsh libs,
# plugins, and themes. Aliases can be placed here, though oh-my-zsh
# users are encouraged to define aliases within the ZSH_CUSTOM folder.
# For a full list of active aliases, run `alias`.
#
# Example aliases
# alias zshconfig="mate $HOME/.zshrc"
# alias ohmyzsh="mate $HOME/.oh-my-zsh"

#dotfiles
#alias config='/usr/bin/git --git-dir=$HOME/.cfg/ --work-tree=$HOME'

#Config aliases
alias zshconf='nvim $HOME/.zshrc'
alias i3conf='nvim $HOME/.config/i3/config'

#General Aliases
alias jnb='jupyter notebook $HOME/Dev/Notebooks'
alias dev='cd $HOME/Dev'
#alias cat='bat'
#alias emacs='emacsclient -nw'
alias neofetch='neofetch --color_blocks off'
alias grootfetch='neofetch --w3m $HOME/.config/neofetch/groot.jpg'
alias tuxfetch='neofetch --ascii_distro tux'
alias diskspace='ncdu'
alias cb='clipboard'
alias tb='nc termbin.com 9999'
alias doomsync='$HOME/.emacs.d/bin/doom sync && systemctl restart emacs --user'
alias vim='nvim'
alias vi='nvim'
alias lua='lua5.4'
alias python='python3'
alias xup='xrdb $HOME/.Xresources'
# alias grep='grep -rin --color'
alias grep='grep --color=auto'
alias vd='python -m visidata'
alias lf='$HOME/.local/bin/lfub'
alias .tmux >/dev/null 2>&1 || alias .tmux='$HOME/.local/bin/my_scripts/tmux_sessions.py'
alias .tmuxk >/dev/null 2>&1 || alias .tmuxk='$HOME/.local/bin/my_scripts/tmux_kill.py'
alias .scripts='cd $HOME/.local/bin/my_scripts; ls'
alias .cnf='cd $HOME/.config; ls'
alias .cnfa='cd $HOME/.config/awesome; ls'
alias .cnfd='cd $HOME/.config/dwm; ls'
alias .cnfdb='cd $HOME/.config/dwmblocks; ls'
alias .cnfh='cd $HOME/.config/hypr; ls'
alias .cnfi='cd $HOME/.config/i3; ls'
alias .cnfp='cd $HOME/.config/picom; ls'
alias .cnfn='cd $HOME/.config/nvim; ls'
alias .cnfw='cd $HOME/.config/wezterm; ls'
alias .cnfl='cd $HOME/.config/lf; ls'
alias .cnfr='cd $HOME/.config/ranger; ls'
alias .cnfs='cd $HOME/.config/st; ls'
alias .cnfy='cd $HOME/.config/yazi; ls'
alias .pics='cd $HOME/Pictures; ls'
alias .docs='cd $HOME/Documents; ls'
alias .down='cd $HOME/Downloads; ls'
alias .cdh='cd $HOME; ls'
alias .cdc='cd $code_root_dir; ls'
alias .cdn='cd $HOME/Documents/my_notes; ls'
alias .cdp='cd $code_root_dir/dev/x/windows_dots; ls'
alias .dots='cd $HOME/Downloads/dotfiles; ls'
#alias .ioq3='$HOME/dev/c/ioq3/build/release-linux-x86_64/ioquake3.x86_64 +set sv_pure 0 +set vm_game 0 +set vm_cgame 0 +set vm_ui 0'
#alias .ioq32='$HOME/dev/c/ioq3/build/release-linux-x86_64_golden/ioquake3.x86_64 +set sv_pure 0 +set vm_game 0 +set vm_cgame 0 +set vm_ui 0'
# A bare call sources the script (it cds into the repo and prints how to run it); with args it runs
_source_or_run() { local script="$1"; shift; if (( $# )); then "$script" "$@"; else source "$script"; fi }
alias .ioq3="_source_or_run $HOME/.local/bin/my_scripts/2025/ioq3.sh"
alias .ioq3rs="_source_or_run $HOME/.local/bin/my_scripts/2025/ioq3rs.sh"
alias .benilla="_source_or_run $HOME/.local/bin/my_scripts/2025/benilla.sh"
alias .cenilla="_source_or_run $HOME/.local/bin/my_scripts/2025/cenilla.sh"
alias .stk="_source_or_run $HOME/.local/bin/my_scripts/2025/stk.sh"
# .openjk run [mp | sp | jo | ded] [japp] ... (the old .openjk_sp / .openjo_sp / .japp: run sp / run jo / run japp)
alias .openjk="_source_or_run $HOME/.local/bin/my_scripts/2025/openjk.sh"
# .openjk_rs run [mp | sp | jo | ded] [japp] ... - the same args for openjk-rs (the Rust port, from its target/dist/release)
alias .openjk_rs="_source_or_run $HOME/.local/bin/my_scripts/2025/openjk_rs.sh"
alias .acore='cd $HOME/acore/bin; pwd; ls'
#alias .acore_update='cd $HOME/dev/cpp/AzerothCore-wotlk-with-NPCBots && git pull && cd modules/mod-eluna && git pull && cd ../..'
alias .acore_update_old='cd $HOME/dev/cpp/AzerothCore-wotlk-with-NPCBots && git pull && cd modules/mod-eluna && git pull https://github.com/azerothcore/mod-eluna master && cd ../..'
alias .acore_update='$HOME/.local/bin/my_scripts/2025/acore_update.sh && cd $HOME/dev/cpp/AzerothCore-wotlk-with-NPCBots'
alias .tcore='cd $HOME/tcore/bin; pwd; ls'
alias .tcore_update='cd $HOME/dev/cpp/TrinityCore-3.3.5-with-NPCBots && git pull'
alias .cmangos='cd $HOME/cmangos/run/bin; ls'
alias .cmangos_update_old='cd $HOME/dev/cpp/mangos-classic && git pull && cd src/modules/PlayerBots && git pull && cd ../../..'
alias .cmangos_update='$HOME/.local/bin/my_scripts/2025/mangos_update.sh && cd $HOME/dev/cpp/mangos-classic'
alias .cmangos_tbc='cd $HOME/cmangos-tbc/run/bin; pwd; ls'
alias .cmangos_tbc_update_old='cd $HOME/dev/cpp/mangos-tbc && git pull && cd src/modules/PlayerBots && git pull && cd ../../..'
alias .cmangos_tbc_update='$HOME/.local/bin/my_scripts/2025/mangos_update.sh tbc && cd $HOME/dev/cpp/mangos-tbc'
alias .vmangos='cd $HOME/vmangos/bin; pwd; ls'
alias .vmangos_update='cd $HOME/dev/cpp/core && git pull; pwd; ls'
alias .mangoszero='cd $HOME/mangoszero/run/bin; pwd; ls'
alias .mangoszero_update='cd $HOME/dev/cpp/server && git pull; pwd; ls'
alias .mangos='source "$HOME/.local/bin/my_scripts/mangos.sh"'
alias .wow='bash $HOME/.local/bin/my_scripts/wow.sh'
alias .wc='cd $HOME/dev/wow/wc && echo -e "./wow -h\n./wow -p \$wow_tbc_dir -w x11 -s FrameXML\n./wow -p \$wow_tbc_dir -x vk -s GlueXML -m 0\n./wow -p \$wow_tbc_dir -x gl4"'
alias .wc_clean='cd $HOME/dev/wow/my_wow/c/wc_clean/build/bin && echo -e "./client -h\n./client -p \$wow_tbc_dir -w x11 -s FrameXML\n./client -p \$wow_tbc_dir -x vk -s GlueXML -m 0\n./client -p \$wow_tbc_dir -x gl4"'
alias .llama="$HOME/.local/bin/my_scripts/llama.sh"
alias .git_push="$HOME/.local/bin/my_scripts/git_push.sh"
alias .git_pull="$HOME/.local/bin/my_scripts/git_pull.sh"
alias .git_ignore="$HOME/.local/bin/my_scripts/git_ignore.sh"
alias .git_status="$HOME/.local/bin/my_scripts/git_status.sh"
alias .git_check="$HOME/.local/bin/my_scripts/git_check.sh"
alias .check_installs="$HOME/.local/bin/my_scripts/check_installs.sh"
alias .cmake="$HOME/.local/bin/my_scripts/2025/cmake.sh"
alias .cmake_py="$HOME/.local/bin/my_scripts/2025/cmake_py.sh"
alias .cmake_old="$HOME/.local/bin/my_scripts/2025/cmake_old.sh"
alias .cmake_build="$HOME/.local/bin/my_scripts/2025/cmake_build.sh"
alias .build="$HOME/.local/bin/my_scripts/2025/build.sh"
#alias .build_py="python $HOME/Documents/my_notes/scripts/build.py"
alias .build_py="$HOME/.local/bin/my_scripts/2025/build_py.sh"
alias .fr="$HOME/.local/bin/my_scripts/2025/fr.sh"
alias .fr_py="$HOME/.local/bin/my_scripts/2025/fr_py.sh"
alias .fr_cs="$HOME/.local/bin/my_scripts/2025/fr_cs.sh"
alias .pkg="$HOME/.local/bin/my_scripts/2025/pkg.sh"
alias .proc="$HOME/.local/bin/my_scripts/2025/proc.sh"
alias .space_disks="$HOME/.local/bin/my_scripts/2025/space_disks.sh"
alias .space_repos="$HOME/.local/bin/my_scripts/2025/space_repos.sh"
alias .space_home="$HOME/.local/bin/my_scripts/2025/space_home.sh"
alias .space_all="$HOME/.local/bin/my_scripts/2025/space_all.sh"
alias .health_check="$HOME/Documents/my_notes/scripts/health_check.sh"
# function instead of alias: the script's final cd only affects its own bash process
# (drop a leftover alias first, else re-sourcing in an old shell alias-expands the name: parse error)
(( ${+aliases[.wow_wtf_update]} )) && unalias .wow_wtf_update
.wow_wtf_update() {
  "$HOME/.local/bin/my_scripts/2025/wow_wtf_update.sh" "$@" || return
  local arg client debug ver="${1:-wotlk}"
  for arg in "${(@L)@}"; do
    case "$arg" in
      help|--help|-h) return ;;
      benilla|cenilla) client=$arg; ver=classic ;; # the script copies these into classic's WTF
      --debug|-debug|debug) debug=1 ;;
    esac
  done
  [[ -n "$client" && -n "$debug" ]] && return # only printed the commands
  cd "${code_root_dir:-$HOME}/dev/wow/wow_addons/${ver:l}/WTF"
}
alias .wow_wtf_fix="$HOME/.local/bin/my_scripts/2025/wow_wtf_fix.sh"
alias .wow_wtf_sync="$HOME/.local/bin/my_scripts/2025/wow_wtf_sync.sh"
alias .re3="$HOME/.local/bin/my_scripts/2025/run_re3.sh"
alias .re3_vice="$HOME/.local/bin/my_scripts/2025/run_re3_vice.sh"
alias .openjkdf2="$HOME/.local/bin/my_scripts/2025/run_openjkdf2.sh"
alias .jkg="$HOME/.local/bin/my_scripts/2025/run_jkg.sh"
alias .jk2mv="$HOME/.local/bin/my_scripts/2025/run_jk2mv.sh"
alias .unvanq="$HOME/code/cpp/Unvanquished/build && ./daemon"
alias .birdgame="$HOME/dev/cpp/small_games/BirdGame && ./main"
alias .fightgame="$HOME/dev/cpp/small_games/CPP_FightingGame/FightingGameProject && ./CPPFightingGame"
alias .craft="$HOME/dev/cpp/small_games/Craft && ./craft"
alias .pacman="$HOME/dev/cpp/small_games/pacman/build && ./pacman"
alias .space_shooter="$HOME/dev/cpp/small_games/space-shooter/build && ./space-shooter"
alias .devx="$HOME/dev/cpp/devilutionX/build && ./devilutionx"
alias .crispy="$HOME/.local/bin/my_scripts/2025/run_crispy_doom.sh"
alias .dhewm3="$HOME/.local/bin/my_scripts/2025/run_dhewm3.sh"
alias .simc="cd $HOME/dev/cpp/simc/build && ls"
alias .wotlk_sim="cd $HOME/dev/go/wotlk-sim && ./wowsimwotlk"
#alias .opend2="cd $HOME/dev/go/OpenDiablo2 && ./OpenDiablo2"
alias .opend2="cd $HOME/dev/go/OpenDiablo2 && $HOME/.local/bin/my_scripts/2025/opend2.sh"
alias .d2x="cd $HOME/dev/c/d2x && $HOME/.local/bin/my_scripts/2025/d2x.sh"
alias .help="$HOME/.local/bin/my_scripts/help.sh"
alias .help_old="$HOME/.local/bin/my_scripts/help_old.sh"
alias .search="$HOME/.local/bin/my_scripts/2025/search.sh"
alias .search_conf="$HOME/.local/bin/my_scripts/2025/search_conf.sh"
alias .search_env="$HOME/.local/bin/my_scripts/2025/search_env.sh"
alias .dump_files="$HOME/.local/bin/my_scripts/2025/dump_files.sh"
alias .diff_shader_git="python $HOME/dev/x/gfx/wc_compiler_test/diff_shader_git.py"
alias .copy_git_msg="$HOME/.local/bin/my_scripts/2025/copy_git_msg.sh"
alias .gs="$HOME/.local/bin/my_scripts/2025/gs.sh"
alias .clean="$HOME/.local/bin/my_scripts/2025/clean.sh"
alias .proj_summarize="$HOME/.local/bin/my_scripts/2025/proj_summarize.sh"
alias .find_files="$HOME/Documents/my_notes/scripts/files/find_files.sh"
alias .dir_sizes="$HOME/Documents/my_notes/scripts/files/dir_sizes.sh"
alias .gb="$HOME/.local/bin/my_scripts/2025/gb.sh"
alias .git_diff="$HOME/.local/bin/my_scripts/2025/git_diff.sh"
alias .go_flags="python $HOME/Documents/my_notes/scripts/files/go_flags/go_flags.py"
alias .rs_flags="python $HOME/Documents/my_notes/scripts/files/rs_flags/rs_flags.py"
alias .geo="cd $HOME/dev/js/my_js/geo-quiz && echo 'Usage examples:\nnpm run dev'"
alias .map="cd $HOME/Documents/my_notes/scripts/random/maps_data && echo 'Usage examples:\npython app.py'"
alias .trans="cd $HOME/dev/py/my_py/transaction-dashboard && echo 'Usage examples:\npython app.py'"
alias .mov="cd $HOME/Documents/my_notes/scripts/files/mov && echo 'Usage examples:\nnpm run start'"
alias .mov_py="cd $HOME/Documents/my_notes/scripts/files/mov_py && echo 'Usage examples:\npython app.py'"
alias .book="cd $HOME/dev/py/my_py/bookshelf && echo 'Usage examples:\npython app.py'"
alias .gfx="cd $HOME/dev/x/gfx"
alias .sql="cd $HOME/dev/sql/my_sql"
alias .utils="cd $HOME/dev/x/utils"
alias .srclist="$HOME/.local/bin/my_scripts/2025/srclist.sh"
alias .arg_tests="$HOME/.local/bin/my_scripts/2025/arg_tests.sh"
alias .gr="$HOME/.local/bin/my_scripts/2025/restore_ws_only.sh"
alias .gp="$HOME/.local/bin/my_scripts/2025/git_pick.sh"
alias nvcs="$HOME/.local/bin/my_scripts/2025/nvcs.sh"
alias .lsh="$HOME/.local/bin/my_scripts/2025/lsh.sh"
alias .audio_helper="$HOME/.local/bin/my_scripts/audio_helper.sh"
alias .audit_diff_commit_info="$HOME/.local/bin/my_scripts/2025/audit_diff_commit_info.sh"
alias .audit_diff_restore="$HOME/.local/bin/my_scripts/2025/audit_diff_restore.sh"
alias .gen_commit_msg="$HOME/.local/bin/my_scripts/2025/gen_commit_msg.sh"
alias .kill_nvim_servers="$HOME/.local/bin/my_scripts/2025/kill_nvim_servers.sh"
alias .gc="$HOME/.local/bin/my_scripts/2025/gc.sh"
alias .gcp="$HOME/.local/bin/my_scripts/2025/gcp.sh"
alias .gd="$HOME/.local/bin/my_scripts/2025/gd.sh"
alias .do_the_thing="$HOME/.local/bin/my_scripts/2025/do_the_thing.sh"
alias .keycast="$HOME/.local/bin/my_scripts/2025/keycast.sh"
alias .ccs="$HOME/.local/bin/my_scripts/2025/ccs.sh"
alias .cci="$HOME/.local/bin/my_scripts/2025/cci.sh"
alias .cos="$HOME/.local/bin/my_scripts/2025/cos.sh"
alias .coi="$HOME/.local/bin/my_scripts/2025/coi.sh"
alias .pc_info="$HOME/.local/bin/my_scripts/2025/pc_info.sh"
alias .display_info="$HOME/.local/bin/my_scripts/2025/display_info.sh"
alias .cmake_helper="$HOME/.local/bin/my_scripts/2025/cmake_helper.sh"
alias .db_helper="$HOME/.local/bin/my_scripts/2025/db_helper.sh"
alias .script_helper="$HOME/.local/bin/my_scripts/2025/script_helper.sh"
alias .xxx="xset q && xset s off && xset -dpms"

# ---------------------------------------------------------------------------
# Which nvim `vim` / `vi` run: my fork or the installed one, with or without
# the servers further down
#
# Three switches; 0/off/false/no (any case) means off, anything else on.
# ~/.config/wezterm/lua/wezconf/nvim reads them too:
#   NVIM_USE_FORK     on: the build of my fork ($code_root_dir/dev/c/neovim), or
#                     plain `nvim` when it is not built; off: plain `nvim`, which
#                     is what nvimswitch picked. Unset: the same as NVIM_FAST_START
#   WEZ_NVIM_SERVERS  on: attach to a warm server, which runs that same nvim;
#                     off: start it directly
#   NVIM_FAST_START   the faster start of the fork; the fork itself and the nvim
#                     config read it. Made for Windows, where starting nvim with
#                     this config is slow: unset means on there and off here
#
# Build the fork first: ./run-custom-nvim.sh --build --no-run there (needs zig 0.17).
#
# ~/.xinitrc exports them for the X session, where wezterm sees them too; this
# covers shells from a tty or ssh.
# ---------------------------------------------------------------------------
export NVIM_FAST_START=${NVIM_FAST_START:-0}

VIM_USE_FORK=false
# What `vim` / `vi` start, and the servers and their clients run
VIM_NVIM=(env nvim)
case ${${NVIM_USE_FORK:-$NVIM_FAST_START}:l} in
    0|off|false|no) ;;
    *)
        if [[ -x ${code_root_dir:-$HOME}/dev/c/neovim/build/bin/nvim ]]; then
            VIM_USE_FORK=true
            # through the nvimswitch wrapper, which gives the fork its own runtime
            VIM_NVIM=(env NVIM_VARIANT=fork nvim)
        fi
        ;;
esac

# ---------------------------------------------------------------------------
# Headless nvim servers (wezterm)
#
# ~/.config/wezterm/lua/wezconf/nvim keeps `nvim --headless --listen ...` servers warm
# and tells every pane about them through WEZ_NVIM_*, so nothing has to be
# configured twice here. Attaching a UI to a warm server costs ~60ms instead of
# the ~2.4s a cold nvim costs with this config.
#
#   vim                 attach to a free server, started first when there is none
#   vim file1 file2     the same, opening those files first
#   nvim                always a plain nvim, never a server
#
# Falls back to a plain nvim whenever no server can be reached.
#
# The fork and the installed nvim have servers of their own, as a client should
# not attach to another version. After a new build of the fork, kill_nvim_servers
# ends the ones that still run the old build.
# ---------------------------------------------------------------------------

# Hard-coded switch: let `vim` attach to a headless server. With this off,
# `vim` starts $VIM_NVIM itself.
VIM_USE_NVIM_SERVER=false
#VIM_USE_NVIM_SERVER=true

# One switch for all three sides: WEZ_NVIM_SERVERS overrides the switch above,
# and ~/.config/wezterm/lua/wezconf/nvim and the PowerShell profile read the same
# variable. Unset means "use the switch above"; 0/off/false/no (any case) means
# off, anything else means on. Export it from ~/.zshenv or ~/.profile rather
# than here: wezterm is started by the desktop and never sources ~/.zshrc, so a
# value set here reaches this function but not the wezterm config.
if [[ -n $WEZ_NVIM_SERVERS ]]; then
    case ${WEZ_NVIM_SERVERS:l} in
        0|off|false|no) VIM_USE_NVIM_SERVER=false ;;
        *)              VIM_USE_NVIM_SERVER=true  ;;
    esac
fi

# Ask the server to :cd here before attaching. Off, so a reused pool server is
# left exactly as its previous user left it; file arguments are passed as
# absolute paths either way.
#NVIM_SERVER_SYNC_CWD=false
NVIM_SERVER_SYNC_CWD=true

# How long to wait for a server that is still starting up
NVIM_SERVER_WAIT_MS=8000

# How the servers' names begin; what looks for servers of either nvim (wezterm,
# kill_nvim_servers, the background worker) finds both by the first
NVIM_POOL_PREFIX=nvim-wez-pool-
NVIM_FORK_POOL_PREFIX=${NVIM_POOL_PREFIX}fork-

nvim_server_address() {
    print -r -- "$WEZ_NVIM_DIR/$1.sock"
}

nvim_server_names() {
    local prefix=$1 f
    for f in "$WEZ_NVIM_DIR"/${prefix}*.sock(N); do
        f=${f:t}
        print -r -- "${f%.sock}"
    done
}

# The servers that run the nvim `vim` uses
nvim_server_pool_names() {
    local name
    for name in ${(f)"$(nvim_server_names $NVIM_POOL_PREFIX)"}; do
        if [[ $name == ${NVIM_FORK_POOL_PREFIX}* ]]; then
            $VIM_USE_FORK && print -r -- "$name"
        else
            $VIM_USE_FORK || print -r -- "$name"
        fi
    done
}

nvim_server_ready() {
    [[ -S $(nvim_server_address "$1") ]]
}

nvim_server_wait() {
    local name=$1 timeout_ms=$2
    local -i i tries=$(( timeout_ms / 50 ))
    for (( i = 0; i < tries; i++ )); do
        nvim_server_ready "$name" && return 0
        sleep 0.05
    done
    return 1
}

nvim_server_new_name() {
    local id prefix=$NVIM_POOL_PREFIX
    $VIM_USE_FORK && prefix=$NVIM_FORK_POOL_PREFIX
    if [[ -r /proc/sys/kernel/random/uuid ]]; then
        id=${$(</proc/sys/kernel/random/uuid)//-/}
        id=${id[1,12]}
    else
        id=$(printf '%04x%04x%04x' $RANDOM $RANDOM $RANDOM)
    fi
    print -r -- "$prefix$id"
}

nvim_server_start() {
    local name=$1
    local dir=$WEZ_NVIM_DIR
    local addr=$(nvim_server_address "$name")
    local pid_file="$dir/$name.pid"
    # Same bootstrap as in ~/.config/wezterm/lua/wezconf/nvim/servers.lua: the server records its
    # own pid so wezterm can find and kill it later, and removes it on exit
    local boot="lua local d=[[$dir]] local p=[[$pid_file]] vim.fn.mkdir(d,[[p]]) vim.fn.writefile({tostring(vim.fn.getpid())},p) vim.api.nvim_create_autocmd('VimLeavePre',{callback=function() vim.fn.delete(p) end})"
    $VIM_NVIM --headless --listen "$addr" --cmd "$boot" >/dev/null 2>&1 &!
}

nvim_server_ui_count() {
    # --headless matters here: without it the client starts a whole TUI
    local out rc
    out=$($VIM_NVIM --headless --server "$(nvim_server_address "$1")" \
        --remote-expr 'len(nvim_list_uis())' 2>/dev/null)
    rc=$?

    if (( rc != 0 )); then
        print -r -- -1
        return
    fi

    out=${out//[[:space:]]/}
    if [[ $out == <-> ]]; then
        print -r -- "$out"
    else
        print -r -- -1
    fi
}

nvim_server_lease_create() {
    # O_EXCL via noclobber is atomic, so two panes cannot claim the same server
    ( set -o noclobber
      print -r -- "pid=$$ pane=$WEZTERM_PANE" > "$1" ) 2>/dev/null
}

# Sets NVIM_CLAIM_NAME / NVIM_CLAIM_LEASE on success
nvim_server_claim_from_pool() {
    local dir=$WEZ_NVIM_DIR name lease
    NVIM_CLAIM_NAME=""
    NVIM_CLAIM_LEASE=""
    [[ -d $dir ]] || mkdir -p "$dir"

    local -a pool_names
    pool_names=(${(f)"$(nvim_server_pool_names)"})

    # A server with no lease file is free without having to ask it
    for name in $pool_names; do
        lease="$dir/$name.lease"
        [[ -e $lease ]] && continue

        # A socket can survive a hard-killed nvim process. Verify that the server
        # actually accepts RPC connections before leasing it.
        if [[ $(nvim_server_ui_count "$name") == -1 ]]; then
            rm -f "$dir/$name.sock" "$dir/$name.pid" "$lease" 2>/dev/null
            continue
        fi

        if nvim_server_lease_create "$lease"; then
            NVIM_CLAIM_NAME=$name
            NVIM_CLAIM_LEASE=$lease
            break
        fi
    done

    # Otherwise look for a lease left behind by a pane that was killed: the
    # server is still running but nothing is attached to it any more
    if [[ -z $NVIM_CLAIM_NAME ]]; then
        for name in $pool_names; do
            [[ $(nvim_server_ui_count "$name") == 0 ]] || continue
            lease="$dir/$name.lease"
            rm -f "$lease" 2>/dev/null
            if nvim_server_lease_create "$lease"; then
                NVIM_CLAIM_NAME=$name; NVIM_CLAIM_LEASE=$lease; break
            fi
        done
    fi

    # Pool exhausted, so grow it
    if [[ -z $NVIM_CLAIM_NAME ]]; then
        name=$(nvim_server_new_name)
        nvim_server_start "$name"
        if nvim_server_wait "$name" "$NVIM_SERVER_WAIT_MS"; then
            lease="$dir/$name.lease"
            if nvim_server_lease_create "$lease"; then
                NVIM_CLAIM_NAME=$name; NVIM_CLAIM_LEASE=$lease
            fi
        fi
    fi

    # Keep a spare ready, but only start one once the pool is nearly empty.
    # Topping straight back up to the prefill size would mean starting an nvim
    # on every single edit and holding that many idle servers forever.
    # One at a time, so a burst of edits does not start a swarm of them.
    local -i min_free=${WEZ_NVIM_POOL_MIN_FREE:-1} free=0
    for name in ${(f)"$(nvim_server_pool_names)"}; do
        [[ -e "$dir/$name.lease" ]] || (( free++ ))
    done
    (( free <= min_free )) && nvim_server_start "$(nvim_server_new_name)"

    [[ -n $NVIM_CLAIM_NAME ]]
}

invoke_nvim_server() {
    local -a files
    files=("$@")

    # wezterm keeps no servers
    if [[ -z $WEZ_NVIM_DIR ]]; then
        $VIM_NVIM "${files[@]}"
        return
    fi

    local name="" lease=""

    if nvim_server_claim_from_pool; then
        name=$NVIM_CLAIM_NAME
        lease=$NVIM_CLAIM_LEASE
    fi

    if [[ -z $name ]]; then
        print -P "%F{yellow}vim: no nvim server available, starting a normal nvim%f"
        $VIM_NVIM "${files[@]}"
        return
    fi

    local addr=$(nvim_server_address "$name")
    {
        if $NVIM_SERVER_SYNC_CWD; then
            local cwd=${PWD//\'/\'\'}
            $VIM_NVIM --headless --server "$addr" \
                --remote-expr "chdir('$cwd')" >/dev/null 2>&1
        fi
        if (( ${#files} > 0 )); then
            # Made absolute here so they do not depend on the server's own cwd
            local -a paths
            paths=(${^files:a})
            $VIM_NVIM --headless --server "$addr" --remote "${paths[@]}" >/dev/null 2>&1
        fi
        $VIM_NVIM --server "$addr" --remote-ui
    } always {
        [[ -n $lease ]] && rm -f "$lease" 2>/dev/null
    }
}

# Overrides the plain `vim` alias set further up; `nvim` is left alone, so
# there is always a way to start an editor without a server
if $VIM_USE_NVIM_SERVER; then
    alias vim='invoke_nvim_server'
    alias vi='invoke_nvim_server'
elif $VIM_USE_FORK; then
    alias vim='NVIM_VARIANT=fork nvim'
    alias vi='NVIM_VARIANT=fork nvim'
fi

function .cc {
    unset ANTHROPIC_API_KEY
    export CLAUDE_CODE_DISABLE_BG_SHELL_PRESSURE_REAP=1
    claude --permission-mode auto "$@"
}

# The Copilot CLI takes GH_TOKEN/GITHUB_TOKEN over your own login, and GITHUB_TOKEN can
# hold a classic PAT (which it rejects), so start it without those two
function copilot {
    env -u GH_TOKEN -u GITHUB_TOKEN copilot "$@"
}

# Model, effort and theme come from ~/.copilot/settings.json
function .co {
    copilot --allow-all "$@"
}

# .co with the other context tier than contextTier in the Copilot settings (default <-> long_context),
# for this session only; the settings file is not changed. Reads it with jq, or python3 without jq
function .cox {
    local default_tier="default" long_tier="long_context"
    local settings="${COPILOT_HOME:-$HOME/.copilot}/settings.json"
    local tier=""
    if [[ -f "$settings" ]]; then
        if command -v jq >/dev/null 2>&1; then
            tier="$(jq -r '.contextTier // empty' "$settings")"
        else
            tier="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("contextTier") or "")' "$settings")"
        fi || {
            echo "Could not read contextTier from $settings" >&2
            return 1
        }
    fi
    [[ -n "$tier" ]] || tier="$default_tier"

    local other_tier="$long_tier"
    [[ "$tier" == "$long_tier" ]] && other_tier="$default_tier"
    echo "contextTier in settings: $tier, starting with --context $other_tier"
    .co --context "$other_tier" "$@"
}

run_edex() {
  local f="$HOME/Downloads/eDEX-UI-Linux-x86_64.AppImage"

  if [[ ! -f "$f" ]]; then
    printf '[err] eDEX-UI AppImage not found: %s\n' "$f" >&2
    return 1
  fi

  if [[ ! -x "$f" ]]; then
    printf '[warn] Not executable, running: chmod +x %s\n' "$f" >&2
    chmod +x -- "$f" || {
      printf '[err] Failed to chmod +x: %s\n' "$f" >&2
      return 1
    }
  fi

  printf '[i] Launching: %s\n' "$f"
  "$f" "$@"
}

alias .edex="run_edex"

mw_cd() {
  local output target
  # Capture *all* output while still printing it
  # tee /dev/tty duplicates stdout: one copy goes to terminal and the other
  # into output
  output="$("$HOME/dev/wow/my_wow/cd_and_print.sh" "$@" | tee /dev/tty)"
  #target="$(printf '%s\n' "$output" | head -n 1)"
  # strip prefix used in print
  target="$(printf '%s\n' "$output" | head -n 1 | sed 's/^cd into:[[:space:]]*//')"
  # If script printed nothing or failed -> bail
  [[ -z "$target" ]] && return 1
  # Actually cd in *this* shell
  cd "$target" || return
  #printf '\e[34m%s\e[0m\n' "pwd -> $(pwd)"
  printf "pwd -> %s\n" "$(pwd)"
}
alias .mw="mw_cd"
alias .mwr="cd $HOME/dev/wow/my_wow && $HOME/dev/wow/my_wow/c++/tbc/run_with_args.sh 1"
alias .mww="cd $HOME/dev/wow/my_wow && echo TODO..."

# colors
RESET=$'\033[0m'
RED=$'\033[31m'
CYAN=$'\033[36m'
mw_cd_docs() {
  local base

  if [[ -n "$code_root_dir" ]]; then
    base="$code_root_dir/dev/wow/my_wow_docs"
  else
    base="$HOME/dev/wow/my_wow_docs"
  fi

  if [[ -d "$base" ]]; then
    cd -- "$base" || return 1
    printf "%bcd -> %s%b\n" "$CYAN" "$base" "$RESET"
  else
    printf "%b[missing] %s%b\n" "$RED" "$base" "$RESET"
    return 1
  fi
}

alias .mwd='mw_cd_docs'

playermap ()
{
    if [ -n "$1" ]; then
        echo "Launching tcore playermap: php -S localhost:8000"
        #cd $HOME/dev/py/wander_nodes_util/tcore_map/playermap && php -S localhost:8000;
        cd $HOME/dev/py/wander_nodes_util/tcore_map/playermap && php -S $(ip addr show | grep -v 'inet6' | grep -v 'inet 127' | grep 'inet' | head -n 1 | awk '{print $2}' | cut -d/ -f1):8000;
    else
        echo "Launching acore playermap: php -S localhost:8000"
        cd $HOME/dev/py/wander_nodes_util/acore_map/playermap && php -S $(ip addr show | grep -v 'inet6' | grep -v 'inet 127' | grep 'inet' | head -n 1 | awk '{print $2}' | cut -d/ -f1):8000;
    fi
}
alias .playermap_old='playermap'
alias .playermap="$HOME/.local/bin/my_scripts/playermap.sh"
alias .mpq_server="$HOME/.local/bin/my_scripts/mpq_server.sh"

# use the vi navigation keys in menu completion
#bindkey -M menuselect 'h' vi-backward-char
#bindkey -M menuselect 'k' vi-up-line-or-history
#bindkey -M menuselect 'l' vi-forward-char
#bindkey -M menuselect 'j' vi-down-line-or-history

#neofetch --color_blocks off
#curl wttr.in/Skopje\?0 2> /dev/null
unsetopt BEEP

#nvm 
lazynvm() {
  unset -f nvm node npm npx
  export NVM_DIR=$HOME/.nvm
  [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh" # This loads nvm
  if [ -f "$NVM_DIR/bash_completion" ]; then
    [ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion" # This loads nvm bash_completion
  fi
}

nvm() {
  lazynvm 
  nvm $@
}
 
node() {
  lazynvm
  node $@
}
 
npm() {
  lazynvm
  npm $@
}

npx() {
  lazynvm
  npx $@
}

fuzzyfind(){
	# If in tmux
	if [ -z "$TMUX" ]; then
		fzf
	else
		fzf-tmux -p
	fi
}

mkcdir ()
{
    mkdir -p -- "$1" &&
       cd -P -- "$1"
}

# fzf
if command -v fzf >/dev/null 2>&1; then
    fzf_version=$(fzf --version | awk '{print $1}')
    fzf_major_version=$(echo "$fzf_version" | awk -F. '{print $1}')
    fzf_minor_version=$(echo "$fzf_version" | awk -F. '{print $2}')

    if [ "$fzf_minor_version" -lt 48 ]; then
        [ -f /usr/share/doc/fzf/examples/completion.zsh ] && source /usr/share/doc/fzf/examples/completion.zsh
        [ -f /usr/share/doc/fzf/examples/key-bindings.zsh ] && source /usr/share/doc/fzf/examples/key-bindings.zsh
    else
        [ -f $HOME/.fzf.zsh ] && source $HOME/.fzf.zsh
    fi
else
    echo "fzf is not installed"
fi
export FZF_DEFAULT_COMMAND='ag --hidden --ignore .git -g ""'
export FZF_CTRL_T_COMMAND='find . -type f -name ".*" -o -type f -name "*"'

precmd() { eval "$PROMPT_COMMAND" }
export PROMPT_COMMAND="pwd > /tmp/whereami"
export PATH=$PATH:/usr/local/go/bin
export PATH=$PATH:/usr/local/bin
export GOPATH=$HOME/go
export PATH=$PATH:$GOPATH/bin
export PATH="${PATH}:${HOME}/.local/bin/"
export PATH="${PATH}:${HOME}/.local/bin/my_scripts"
export PATH="${PATH}:${HOME}/Documents/my_notes/scripts/files/media_scripts"
#export PATH="${PATH}:${HOME}/.local/lib/"
export PATH="${PATH}:/sbin"
export PATH="${PATH}:${HOME}/code/fs/FsAutoComplete/src/FsAutoComplete/bin/Release/net6.0"
export PATH="${PATH}:$HOME/Downloads/lsp/jdtls/bin"
export PATH="${PATH}:$HOME/Downloads/lsp/lua/bin"
# nvimswitch: its `nvim` wrapper must come before /usr/local/bin/nvim, so a
# plain `nvim` (the vim/vi aliases, EDITOR, git) runs the variant picked with
# `nvimswitch system|fork|rim` (see ~/.local/bin/nvimswitch/). ~/.xinitrc
# prepends it for the X session; this covers shells from a tty or ssh.
if [[ -x "$HOME/.local/bin/nvimswitch/nvim" && ":$PATH:" != *":$HOME/.local/bin/nvimswitch:"* ]]; then
  export PATH="$HOME/.local/bin/nvimswitch:$PATH"
fi
export OMNISHARP_PATH="/usr/lib/omnisharp-roslyn/"
export my_notes_path="$HOME/Documents/my_notes"
export code_root_dir="$HOME"

# `wez` / `wec` run the custom wezterm launcher from the wezterm checkout and the
# WecTerm (C port) launcher from its checkout; `wez help` / `wec help` print
# their usage. `rim` runs rim (the Rust port of Neovim) from its checkout,
# building the release layout first when there is none; other arguments go to
# rim, and `rim help` prints the launcher's usage. Kept right after
# code_root_dir is exported, which they need.
if [[ -n "$code_root_dir" ]]; then
  if [[ -f "$code_root_dir/dev/rs/wezterm/run-custom-wezterm.sh" ]]; then
    alias wez="${(q)code_root_dir}/dev/rs/wezterm/run-custom-wezterm.sh"
  fi
  if [[ -f "$code_root_dir/dev/c/WecTerm/run-custom-wecterm.sh" ]]; then
    alias wec="${(q)code_root_dir}/dev/c/WecTerm/run-custom-wecterm.sh"
  fi
  if [[ -f "$code_root_dir/dev/rs/rim/run-rim.sh" ]]; then
    alias rim="${(q)code_root_dir}/dev/rs/rim/run-rim.sh"
  fi
fi
#export PATH="${PATH}:$HOME/.fzf/bin"

if [ -d "/mnt/new/wow" ]; then
    export wow_dir="/mnt/new/wow"
    export wow_classic_dir="/mnt/new/wow_classic"
    export wow_tbc_dir="/mnt/new/wow_tbc"
    export wow_cata_dir="/mnt/new/cata"
    export wow_mpq_dir="/mnt/new/my_files/mpq/Export"
    export wow_classic_mpq_dir="/mnt/new/my_files/mpq_classic"
    export wow_tbc_mpq_dir="/mnt/new/my_files/mpq_tbc"
    export wow_cata_mpq_dir="/mnt/new/my_files/mpq_cata"
else
    export wow_dir="$HOME/Downloads/wow"
    export wow_classic_dir="$HOME/Downloads/wow_classic"
    export wow_tbc_dir="$HOME/Downloads/wow_tbc"
    export wow_cata_dir="$HOME/Downloads/cata"
    export wow_mpq_dir="$HOME/Documents/local/mpq/Export"
    export wow_classic_mpq_dir="$HOME/Documents/local/mpq_classic/Work"
    export wow_tbc_mpq_dir="$HOME/Documents/local/mpq_tbc"
    export wow_cata_mpq_dir="$HOME/Documents/local/mpq_cata"
fi

export LANG=en_US.UTF-8
export LANGUAGE=en
export LC_ALL=en_US.UTF-8 

export CMAKE_POLICY_VERSION_MINIMUM=3.5

alias f='fuzzyfind'

is_wsl() {
  # alt 1:
  grep -qi microsoft /proc/version 2>/dev/null
  # alt 2:
  #case "$(uname -r)" in
  #  *Microsoft*|*microsoft*) return 0 ;;
  #  *) return 1 ;;
  #esac
  # alt 3:
  # Mounted Windows drive is a good wsl indicator
  #[[ -d /mnt/c/Windows/System32 ]] && return 0
  #return 1
}

# Ctrl-Space
bindkey '^ ' autosuggest-accept
# Silly fix for alacritty->wsl:
if is_wsl; then
  bindkey '^[[1;5P' autosuggest-accept
fi

bindkey '^H' backward-kill-word 
#bindkey '^H' backward-delete-char
bindkey '^?' backward-delete-char
# or add this to ~/.inputrc
#"\C-h": backward-kill-word

# unbind ctrl+l
bindkey -r '^L'

#LS_COLORS+=':ow=01;33'
#LS_COLORS+=':ow=01;34'
# Reset LS_COLORS to default
eval "$(dircolors -b)"
# Strip background colors from LS_COLORS (anything ;4x or ;10x)
export LS_COLORS="$(printf '%s' "$LS_COLORS" | sed -E 's/;4[0-9]//g; s/;10[0-7]//g')"

$HOME/.local/bin/my_scripts/hello.sh

source $HOME/.bash_profile

#if [ -f "$HOME/.cargo/env" ]; then
#    source "$HOME/.cargo/env"
#fi

[ -f ~/.fzf.zsh ] && source ~/.fzf.zsh
