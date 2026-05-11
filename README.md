# zsh-line-toggles

Keybinds that insert and toggle common command-line modifiers — `2>&1`, `2>/dev/null`, `| less`, `&`, `time`, `noglob`, `watch '…'`, and friends — without re-typing.

Modeled on the [`sudo` plugin](https://github.com/ohmyzsh/ohmyzsh/blob/master/plugins/sudo/sudo.plugin.zsh) pattern: a small ZLE widget that mutates `$BUFFER` on a keypress, plus a `bindkey` to wire it up.

## Default binds

| Key | Toggles | Notes |
|---|---|---|
| `Alt-2` | ` 2>&1` | merge stderr into stdout |
| `Alt-1` | ` >/dev/null` | silence stdout |
| `Alt-0` | ` 2>/dev/null` | silence stderr |
| `Alt-9` | ` &>/dev/null` | silence both |
| `Alt-L` | ` \| less` | pipe to pager |
| `Alt-&` | ` &` | run in background |
| `Alt-t` | `time ` (prefix) | benchmark the command |
| `Alt-g` | `noglob ` (prefix) | disable wildcard expansion (URLs with `?`, etc.) |
| `Alt-w` | `watch '…'` (wrap whole line) | poll every 2s; auto-quotes |

Press the same bind a second time to toggle off. The four redirects are mutually exclusive — pressing one when another is at the end of the current segment replaces it.

## Cursor-awareness — works on the segment, not the whole line

For pipelines and other compound commands, the toggle operates on the **pipeline segment containing the cursor**, not the whole line. Examples:

```
make | grep error
^cursor here, press Alt-2
make 2>&1 | grep error      ← inserted before the |, not at end of line
```

```
ls && cd /tmp; echo done
            ^cursor here, press Alt-0
ls && cd /tmp 2>/dev/null; echo done
```

Segment boundaries are unquoted, top-level `|`, `||`, `&&`, `;`, or `)`. Quoted text (`'…'`, `"…"`) and command substitutions (`$(…)`, `${…}`) are skipped correctly.

To force whole-line behavior, move the cursor to the very end with `^E` first.

`watch` is always whole-line — `watch` per-segment doesn't make sense.

## Install

### zgenom
```zsh
zgenom load fnrhombus/zsh-line-toggles
```

### zinit
```zsh
zinit light fnrhombus/zsh-line-toggles
```

### antidote / antigen / Oh My Zsh (custom plugin)
```zsh
antidote bundle fnrhombus/zsh-line-toggles
```

### Manual
```zsh
git clone https://github.com/fnrhombus/zsh-line-toggles \
  ~/.config/zsh/plugins/zsh-line-toggles
source ~/.config/zsh/plugins/zsh-line-toggles/zsh-line-toggles.plugin.zsh
```

## Customize keys

Override any of the `ZLT_KEY_*` variables **before** sourcing the plugin:

```zsh
ZLT_KEY_STDERR_TO_STDOUT='^[r'   # bind to Alt-r instead of Alt-2
ZLT_KEY_PIPE_LESS='^[p'          # bind to Alt-p instead of Alt-L
zgenom load fnrhombus/zsh-line-toggles
```

Bindable variables: `ZLT_KEY_STDERR_TO_STDOUT`, `ZLT_KEY_SILENCE_STDOUT`, `ZLT_KEY_SILENCE_STDERR`, `ZLT_KEY_SILENCE_ALL`, `ZLT_KEY_PIPE_LESS`, `ZLT_KEY_BACKGROUND`, `ZLT_KEY_TIME_PREFIX`, `ZLT_KEY_NOGLOB_PREFIX`, `ZLT_KEY_WATCH`.

## Default-bind conflicts

The plugin's default binds override these emacs/viins defaults; most are rarely used, but if you rely on one, rebind via the env var above.

| Bind | Default it overrides | Used often? |
|---|---|---|
| `Alt-0..9` | `digit-argument` (e.g. `Alt-5 ^D` deletes 5 chars) | rarely |
| `Alt-L` | `down-case-word` (lowercases the next word) | occasionally |
| `Alt-t` | `transpose-words` | occasionally |
| `Alt-g` | unbound by default in emacs mode | — |
| `Alt-w` | `copy-region-as-kill` | rarely |
| `Alt-&` | `tilde-expand` | rarely |

## How it works

Each bind invokes a ZLE widget that mutates `$BUFFER` (the current command line) and updates `$CURSOR`. Suffix toggles call a shared `_zlt_toggle_suffix` helper; prefix toggles call `_zlt_toggle_prefix`; `watch` has its own logic for the whole-line wrap.

The cursor-aware segment finder walks the buffer character-by-character tracking quote state (`'…'`, `"…"`) and `$(…)` / `${…}` nesting, then returns the position of the next top-level separator. It's heuristic, not a full shell parser — extremely-nested or unusual constructs might surprise you. If you find a case that misbehaves, [open an issue](https://github.com/fnrhombus/zsh-line-toggles/issues).

## License

MIT. See [LICENSE](LICENSE).
