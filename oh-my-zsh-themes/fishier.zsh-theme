# FISHY: ZSH Theme emulating the Fish shell's default prompt.

_fishy_collapsed_wd() {
  echo $(pwd | perl -pe '
   BEGIN {
      binmode STDIN,  ":encoding(UTF-8)";
      binmode STDOUT, ":encoding(UTF-8)";
   }; s|^$ENV{HOME}|~|g; s|/([^/.])[^/]*(?=/)|/$1|g; s|/\.([^/])[^/]*(?=/)|/.$1|g
')
}

local _color='green'; [ $UID -eq 0 ] && _color='red'
local _usr='%{$fg[$_color]%}%n%{$reset_color%}@%m'
local _cwd='%{$fg[$_color]%}$(_fishy_collapsed_wd)%{$reset_color%}'
local _git='$(git_prompt_info)$(git_prompt_status)%{$reset_color%}'
local _status='%{$fg_bold[red]%}%(?.. [%?])%{$reset_color%}'

PROMPT="$_usr $_cwd$_git$_status%(!.#.>) "

ZSH_THEME_GIT_PROMPT_PREFIX=" ("
ZSH_THEME_GIT_PROMPT_SUFFIX=")"
ZSH_THEME_GIT_PROMPT_DIRTY=""
ZSH_THEME_GIT_PROMPT_CLEAN=""
