# ZSH Theme: Hybird2 (fishy jreese linuxonly)

local c0="%{$reset_color%}"
local c1="${FG[215]}"
local c2="${FG[209]}"
local c3="${FG[203]}"
local c4="${FG[4]}"
local c5="${FG[137]}"
local c6="${FG[240]}"
local c7="${FG[149]}"
local c8="${FG[126]}"
local c9="${FG[162]}"

autoload -U add-zsh-hook
autoload -Uz vcs_info

zstyle ':vcs_info:*' actionformats \
    '%{$c8%}(%f%s)%{$c7%}-%F{5}[%F{2}%b%F{3}|%F{1}%a%F{5}]%f '
zstyle ':vcs_info:*' formats \
    "%{$c8%}%s%{$c7%}:%{$c7%}(%{$c9%}%b%{$c7%})%f "
zstyle ':vcs_info:(sv[nk]|bzr):*' branchformat '%b%F{1}:%F{3}%r'
zstyle ':vcs_info:*' enable git

add-zsh-hook precmd prompt_jnrowe_precmd

_collapsed_wd() {
  echo $(pwd | perl -pe '
   BEGIN {
      binmode STDIN,  ":encoding(UTF-8)";
      binmode STDOUT, ":encoding(UTF-8)";
   }; s|^$ENV{HOME}|~|g; s|/([^/.])[^/]*(?=/)|/$1|g; s|/\.([^/])[^/]*(?=/)|/.$1|g
')
}

prompt_jnrowe_precmd () {
    vcs_info

    PROMPT='%(!.%{$fg[red]%}.%{$fg[green]%})%n%{$c1%}@%{$c4%}%m%{$c0%}:%{$c3%}%l%{$c6%}->\
%{$fg[blue]%}$(_collapsed_wd)%{$c0%} (%{$c5%}%?%{$c0%})'

    if [ "${vcs_info_msg_0_}" != "" ]; then PROMPT="${PROMPT}"' ${vcs_info_msg_0_}%{$c0%}' fi

    PROMPT="${PROMPT}"'
%{$fg_bold[red]%}%(!.$.>)%{$reset_color%} '

}
