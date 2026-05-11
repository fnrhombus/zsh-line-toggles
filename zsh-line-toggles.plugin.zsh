# zsh-line-toggles — keybinds that insert/toggle command-line modifiers.
# https://github.com/fnrhombus/zsh-line-toggles
#
# Default binds (emacs + viins modes):
#
#   Alt-2  toggle  2>&1         (merge stderr into stdout)
#   Alt-1  toggle  >/dev/null   (silence stdout)
#   Alt-0  toggle  2>/dev/null  (silence stderr)
#   Alt-9  toggle  &>/dev/null  (silence both)
#   Alt-L  toggle  | less       (pipe to pager)
#   Alt-&  toggle  &            (run in background)
#   Alt-t  toggle  time         (prefix)
#   Alt-g  toggle  noglob       (prefix)
#   Alt-w  toggle  watch '...'  (wrap whole line; auto-quotes)
#
# Suffix and prefix toggles are *cursor-aware*: they operate on the segment
# of the command line containing the cursor, where segments are separated by
# unquoted top-level |, ||, &&, ;, or ). Move the cursor to the very end of
# the line for old-school whole-line append.
#
# Mutual exclusion: pressing one of the four redirect binds clears any other
# redirect already at the segment end before applying the new one. Pressing
# the same bind twice toggles off.
#
# To rebind: override the ZLT_KEY_* variables before sourcing, e.g.
#   ZLT_KEY_STDERR_TO_STDOUT='^[r'  zgenom load fnrhombus/zsh-line-toggles

# ---- segment boundary helpers ----

# Walk $BUFFER forward from $1 (1-indexed) tracking quote state and $(...) /
# ${...} nesting. Set REPLY to the 1-indexed position of the last char of the
# current segment (i.e. the char before the next top-level separator, or the
# last char of the buffer if none).
_zlt_segment_end() {
  local s="$BUFFER" i="$1" len="${#BUFFER}"
  local in_sq=0 in_dq=0 par=0 brc=0 ch
  while (( i <= len )); do
    ch="${s[i]}"
    if (( in_sq )); then
      [[ "$ch" == "'" ]] && in_sq=0
    elif (( in_dq )); then
      if   [[ "$ch" == '\' ]]; then ((i++))
      elif [[ "$ch" == '"' ]]; then in_dq=0
      fi
    elif [[ "$ch" == '\' ]]; then
      ((i++))
    elif [[ "$ch" == "'" ]]; then
      in_sq=1
    elif [[ "$ch" == '"' ]]; then
      in_dq=1
    elif [[ "$ch" == '$' && "${s[i+1]}" == '(' ]]; then
      (( par++ )); ((i++))
    elif [[ "$ch" == '$' && "${s[i+1]}" == '{' ]]; then
      (( brc++ )); ((i++))
    elif (( par > 0 )); then
      [[ "$ch" == ')' ]] && (( par-- ))
    elif (( brc > 0 )); then
      [[ "$ch" == '}' ]] && (( brc-- ))
    else
      case "$ch" in
        '|'|';'|')')
          REPLY=$(( i - 1 )); return ;;
        '&')
          [[ "${s[i+1]}" == '&' ]] && { REPLY=$(( i - 1 )); return; } ;;
      esac
    fi
    ((i++))
  done
  REPLY=$len
}

# Walk $BUFFER forward from 1 to $1 (1-indexed, the cursor) tracking the same
# state; remember the position of the most recent top-level separator. Set
# REPLY to the 1-indexed position of the first char of the current segment
# (i.e. just after that separator + any whitespace, or 1 if no separator).
_zlt_segment_start() {
  local s="$BUFFER" target="$1" len="${#BUFFER}"
  local i=1 last_sep=0
  local in_sq=0 in_dq=0 par=0 brc=0 ch
  while (( i < target )); do
    ch="${s[i]}"
    if (( in_sq )); then
      [[ "$ch" == "'" ]] && in_sq=0
    elif (( in_dq )); then
      if   [[ "$ch" == '\' ]]; then ((i++))
      elif [[ "$ch" == '"' ]]; then in_dq=0
      fi
    elif [[ "$ch" == '\' ]]; then
      ((i++))
    elif [[ "$ch" == "'" ]]; then
      in_sq=1
    elif [[ "$ch" == '"' ]]; then
      in_dq=1
    elif [[ "$ch" == '$' && "${s[i+1]}" == '(' ]]; then
      (( par++ )); ((i++))
    elif [[ "$ch" == '$' && "${s[i+1]}" == '{' ]]; then
      (( brc++ )); ((i++))
    elif (( par > 0 )); then
      [[ "$ch" == ')' ]] && (( par-- ))
    elif (( brc > 0 )); then
      [[ "$ch" == '}' ]] && (( brc-- ))
    else
      case "$ch" in
        '|'|';'|'(')  last_sep=$i ;;
        '&')          [[ "${s[i+1]}" == '&' ]] && last_sep=$((i+1)) ;;
      esac
    fi
    ((i++))
  done
  local start=$(( last_sep + 1 ))
  while (( start <= len )) && [[ "${s[start]}" == ' ' ]]; do
    ((start++))
  done
  REPLY=$start
}

# ---- core toggles ----

# _zlt_toggle_suffix <target>  <mutually-exclusive>...
# Toggle <target> at the end of the segment containing the cursor.
# If any of the mutually-exclusive suffixes is present there, strip it first.
_zlt_toggle_suffix() {
  local target="$1"; shift
  _zlt_segment_end $(( CURSOR + 1 ))
  local end=$REPLY
  local left="${BUFFER[1,end]}"
  local right="${BUFFER[end+1,-1]}"
  local m
  for m in "$@"; do
    left="${left%$m}"
  done
  if [[ "$left" == *"$target" ]]; then
    left="${left%$target}"
  else
    left="${left%[[:space:]]}$target"
  fi
  BUFFER="$left$right"
  CURSOR=${#left}
}

# _zlt_toggle_prefix <target> <mutually-exclusive>...
# Toggle <target> at the start of the segment containing the cursor.
_zlt_toggle_prefix() {
  local target="$1"; shift
  _zlt_segment_start $(( CURSOR + 1 ))
  local start=$REPLY
  local before="${BUFFER[1,start-1]}"
  local seg="${BUFFER[start,-1]}"
  local m
  for m in "$@"; do
    seg="${seg#$m}"
  done
  if [[ "$seg" == "$target"* ]]; then
    seg="${seg#$target}"
    BUFFER="$before$seg"
    CURSOR=${#before}
  else
    BUFFER="$before$target$seg"
    CURSOR=$(( ${#before} + ${#target} ))
  fi
}

# Watch is always whole-line; it wraps in single quotes (escaping nested
# quotes) so pipes/redirects inside the command work correctly.
_zlt_toggle_watch() {
  if [[ "$BUFFER" == "watch '"*"'" ]]; then
    local inner="${BUFFER#watch \'}"
    inner="${inner%\'}"
    # Reverse the '\'' escape pattern back into a literal quote.
    BUFFER="${inner//\'\\\'\'/\'}"
  else
    BUFFER="watch '${BUFFER//\'/\'\\\'\'}'"
  fi
  CURSOR=${#BUFFER}
}

# ---- widget definitions ----

# Redirects: each one strips the other three before applying itself, so the
# segment ends up with at most one redirect at a time.
_zlt_stderr_to_stdout() { _zlt_toggle_suffix ' 2>&1'        ' >/dev/null' ' 2>/dev/null' ' &>/dev/null'; }
_zlt_silence_stdout()   { _zlt_toggle_suffix ' >/dev/null'  ' 2>&1'       ' 2>/dev/null' ' &>/dev/null'; }
_zlt_silence_stderr()   { _zlt_toggle_suffix ' 2>/dev/null' ' 2>&1'       ' >/dev/null'  ' &>/dev/null'; }
_zlt_silence_all()      { _zlt_toggle_suffix ' &>/dev/null' ' 2>&1'       ' >/dev/null'  ' 2>/dev/null'; }
_zlt_pipe_less()        { _zlt_toggle_suffix ' | less'; }
_zlt_background()       { _zlt_toggle_suffix ' &'; }
_zlt_time_prefix()      { _zlt_toggle_prefix 'time '   'noglob '; }
_zlt_noglob_prefix()    { _zlt_toggle_prefix 'noglob ' 'time '; }

# Register all widgets with ZLE.
local _w
for _w in \
  _zlt_stderr_to_stdout _zlt_silence_stdout _zlt_silence_stderr _zlt_silence_all \
  _zlt_pipe_less _zlt_background _zlt_time_prefix _zlt_noglob_prefix _zlt_toggle_watch
do
  zle -N $_w
done
unset _w

# ---- key bindings ----

# Override these before sourcing the plugin to remap.
: ${ZLT_KEY_STDERR_TO_STDOUT:='^[2'}
: ${ZLT_KEY_SILENCE_STDOUT:='^[1'}
: ${ZLT_KEY_SILENCE_STDERR:='^[0'}
: ${ZLT_KEY_SILENCE_ALL:='^[9'}
: ${ZLT_KEY_PIPE_LESS:='^[L'}
: ${ZLT_KEY_BACKGROUND:='^[&'}
: ${ZLT_KEY_TIME_PREFIX:='^[t'}
: ${ZLT_KEY_NOGLOB_PREFIX:='^[g'}
: ${ZLT_KEY_WATCH:='^[w'}

local _km
for _km in emacs viins; do
  bindkey -M $_km "$ZLT_KEY_STDERR_TO_STDOUT" _zlt_stderr_to_stdout
  bindkey -M $_km "$ZLT_KEY_SILENCE_STDOUT"   _zlt_silence_stdout
  bindkey -M $_km "$ZLT_KEY_SILENCE_STDERR"   _zlt_silence_stderr
  bindkey -M $_km "$ZLT_KEY_SILENCE_ALL"      _zlt_silence_all
  bindkey -M $_km "$ZLT_KEY_PIPE_LESS"        _zlt_pipe_less
  bindkey -M $_km "$ZLT_KEY_BACKGROUND"       _zlt_background
  bindkey -M $_km "$ZLT_KEY_TIME_PREFIX"      _zlt_time_prefix
  bindkey -M $_km "$ZLT_KEY_NOGLOB_PREFIX"    _zlt_noglob_prefix
  bindkey -M $_km "$ZLT_KEY_WATCH"            _zlt_toggle_watch
done
unset _km
