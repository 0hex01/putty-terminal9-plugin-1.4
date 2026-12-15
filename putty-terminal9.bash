# putty-terminal9: real PuTTY program embedded in Terminal9 panes via XEmbed.
[[ ${BASH_VERSION-} ]] || return 0

_terminal9_putty_plugin_source=${BASH_SOURCE[0]}
_terminal9_putty_plugin_dir=${_terminal9_putty_plugin_source%/*}
[[ $_terminal9_putty_plugin_dir == "$_terminal9_putty_plugin_source" ]] &&
    _terminal9_putty_plugin_dir=.
_terminal9_putty_plugin_dir=$(
    cd -- "$_terminal9_putty_plugin_dir" 2>/dev/null && pwd -P
)
[[ -n $_terminal9_putty_plugin_dir ]] ||
    _terminal9_putty_plugin_dir=$HOME/CascadeProjects/putty-terminal9-plugin-1.4
unset _terminal9_putty_plugin_source

_terminal9_putty_resolve_root() {
    local candidate
    for candidate in \
        "${PUTTY_TERMINAL_PLUGIN_ROOT:-}" \
        "$_terminal9_putty_plugin_dir" \
        $(ls -d "$HOME"/CascadeProjects/putty-terminal9-plugin* \
              2>/dev/null | sort -rV); do
        [[ -n $candidate ]] || continue
        if [[ -f $candidate/putty-terminal9.c &&
              -f $candidate/Makefile.t9 ]]; then
            (cd -- "$candidate" 2>/dev/null && pwd -P)
            return
        fi
    done
}

_terminal9_putty_resolve_putty_dir() {
    local candidate
    for candidate in \
        "${PUTTY_DIR:-}" \
        "$1/../putty" \
        "$HOME/CascadeProjects/putty" \
        "$1/putty"; do
        [[ -n $candidate ]] || continue
        if [[ -x $candidate/build/putty ]]; then
            (cd -- "$candidate" 2>/dev/null && pwd -P)
            return
        fi
    done
}

_terminal9_putty_resolve_terminal9() {
    if [[ ${TERMINAL9_NATIVE_PLUGIN_SUPPORTED:-} == 1 &&
            -n ${TERMINAL9_BIN:-} && -x $TERMINAL9_BIN ]]; then
        printf '%s\n' "$TERMINAL9_BIN"
    elif [[ -x $HOME/CascadeProjects/terminal9-2.8.17/terminal9 ]]; then
        printf '%s\n' "$HOME/CascadeProjects/terminal9-2.8.17/terminal9"
    elif [[ -x $HOME/CascadeProjects/terminal9-2.8.10/terminal9 ]]; then
        printf '%s\n' "$HOME/CascadeProjects/terminal9-2.8.10/terminal9"
    elif [[ -n ${TERMINAL9_BINARY:-} && -x $TERMINAL9_BINARY ]]; then
        printf '%s\n' "$TERMINAL9_BINARY"
    elif [[ -n ${TERMINAL9_PANE_SOCKET:-} ]]; then
        return 0
    fi
}

_terminal9_putty_write_cleanup_manifest() {
    local plugin_dir=${XDG_CONFIG_HOME:-$HOME/.config}/terminal9/plugins
    local manifest=$plugin_dir/putty-terminal9.bash.manifest temporary
    [[ -d $plugin_dir && ! -L $plugin_dir ]] || return 0
    if [[ -e $manifest && ( ! -f $manifest || ! -w $manifest ||
          -L $manifest || -d $manifest ) ]]; then
        printf 'PuTTY Terminal: unsafe plugin cleanup manifest path: %s\n' \
            "$manifest" >&2
        return 1
    fi
    temporary=$(mktemp "$plugin_dir/.putty-terminal-cleanup.XXXXXX") || return 1
    {
        printf 'terminal9-plugin-cleanup-v1\n'
        printf '# version 1.4\n'
        printf 'file putty-terminal9.so\n'
        printf 'file putty-terminal9-app\n'
        printf 'file putty\n'
        printf 'file test-server.py\n'
        printf 'data putty-terminal9\n'
    } > "$temporary" &&
        mv -f -- "$temporary" "$manifest" || {
            rm -f -- "$temporary"
            printf 'PuTTY Terminal: could not register the plugin cleanup manifest.\n' >&2
            return 1
        }
}

_terminal9_putty_prepare_module() {
    local root putty_dir module plugin_dir installed_module
    plugin_dir=${XDG_CONFIG_HOME:-$HOME/.config}/terminal9/plugins
    installed_module=$plugin_dir/putty-terminal9.so
    root=$(_terminal9_putty_resolve_root)
    if [[ -z $root ]]; then
        # no source checkout reachable — run the installed module as-is
        if [[ -f $installed_module ]]; then
            _terminal9_putty_write_cleanup_manifest
            return 0
        fi
        printf 'PuTTY Terminal: plugin source not found; set PUTTY_TERMINAL_PLUGIN_ROOT.\n' >&2
        return 127
    fi
    module=$root/putty-terminal9.so
    if [[ ! -f $module ||
          $root/putty-terminal9.c -nt $module ||
          $root/putty-terminal9-app.c -nt $module ||
          $root/Makefile.t9 -nt $module ]]; then
        if ! make -C "$root" -f Makefile.t9; then
            printf 'PuTTY Terminal: could not build the native plugin.\n' >&2
            return 1
        fi
    fi
    [[ -f $module ]] || {
        printf 'PuTTY Terminal: plugin build did not produce %s.\n' \
            "$module" >&2
        return 1
    }
    if [[ ! -f $installed_module ]] || ! cmp -s "$module" "$installed_module"; then
        printf 'PuTTY Terminal: installing plugin files requires authentication.\n'
        if ! sudo -v; then
            printf 'PuTTY Terminal: plugin installation cancelled.\n' >&2
            return 1
        fi
        if ! install -Dm755 "$module" "$installed_module"; then
            printf 'PuTTY Terminal: could not install the native plugin to %s.\n' \
                "$plugin_dir" >&2
            return 1
        fi
    fi
    # standalone binary alongside the module (like clientweb's helper)
    local app=$root/putty-terminal9-app installed_app=$plugin_dir/putty-terminal9-app
    if [[ -f $app ]] && ! cmp -s "$app" "$installed_app" 2>/dev/null; then
        printf 'PuTTY Terminal: installing plugin files requires authentication.\n'
        if ! sudo -v; then
            printf 'PuTTY Terminal: plugin installation cancelled.\n' >&2
            return 1
        fi
        install -Dm755 "$app" "$installed_app" ||
            printf 'PuTTY Terminal: could not update %s.\n' \
                "$installed_app" >&2
    fi
    # the patched real putty binary the plugin embeds; find_putty_bin()
    # falls back to this exact path inside the plugin
    putty_dir=$(_terminal9_putty_resolve_putty_dir "$root")
    local installed_putty=$plugin_dir/putty
    if [[ -n $putty_dir && -x $putty_dir/build/putty ]] &&
       ! cmp -s "$putty_dir/build/putty" "$installed_putty" 2>/dev/null; then
        printf 'PuTTY Terminal: installing plugin files requires authentication.\n'
        if ! sudo -v; then
            printf 'PuTTY Terminal: plugin installation cancelled.\n' >&2
            return 1
        fi
        install -Dm755 "$putty_dir/build/putty" "$installed_putty" ||
            printf 'PuTTY Terminal: could not update %s.\n' \
                "$installed_putty" >&2
    fi
    # keep the pane-side command file (9help/putty) current too
    local installed_bash=$plugin_dir/putty-terminal9.bash
    if [[ -f $root/putty-terminal9.bash ]] && ! cmp -s -- \
            "$root/putty-terminal9.bash" "$installed_bash" 2>/dev/null; then
        printf 'PuTTY Terminal: installing plugin files requires authentication.\n'
        if ! sudo -v; then
            printf 'PuTTY Terminal: plugin installation cancelled.\n' >&2
            return 1
        fi
        install -Dm600 "$root/putty-terminal9.bash" "$installed_bash" ||
            printf 'PuTTY Terminal: could not update %s.\n' \
                "$installed_bash" >&2
    fi
    # example server for trying a Raw connection (localhost:2323)
    if [[ -f $root/test-server.py ]] && ! cmp -s -- \
            "$root/test-server.py" "$plugin_dir/test-server.py" \
            2>/dev/null; then
        printf 'PuTTY Terminal: installing plugin files requires authentication.\n'
        if ! sudo -v; then
            printf 'PuTTY Terminal: plugin installation cancelled.\n' >&2
            return 1
        fi
        install -Dm755 "$root/test-server.py" \
            "$plugin_dir/test-server.py" ||
            printf 'PuTTY Terminal: could not update %s/test-server.py.\n' \
                "$plugin_dir" >&2
    fi
    # bundled demo session → PuTTY's own session store (never
    # overwrites an existing saved session)
    if [[ -f $root/sessions/localdemo && \
          ! -f $HOME/.putty/sessions/localdemo ]]; then
        mkdir -p "$HOME/.putty/sessions" &&
            cp "$root/sessions/localdemo" \
                "$HOME/.putty/sessions/localdemo" ||
            printf 'PuTTY Terminal: could not seed %s.\n' \
                "$HOME/.putty/sessions/localdemo" >&2
    fi
    _terminal9_putty_write_cleanup_manifest
}

putty() {
    local target="" terminal9_bin native_plugin_dir
    while (($#)); do
        case $1 in
            -*) printf 'Usage: putty [[user@]host[:port]]\n' >&2
                return 2 ;;
            *) target=$1 ;;
        esac
        shift
    done
    _terminal9_putty_prepare_module || return
    terminal9_bin=$(_terminal9_putty_resolve_terminal9)
    if [[ -z $terminal9_bin ]]; then
        printf 'PuTTY Terminal: native plugins require Terminal9 2.8.5 or newer. Set TERMINAL9_BINARY to its executable.\n' >&2
        return 127
    fi
    native_plugin_dir=${XDG_CONFIG_HOME:-$HOME/.config}/terminal9/plugins
    # Inherit the spawning pane's privacy: env marks a private plugin pane;
    # 9private status covers a regular pane toggled private after spawn.
    if [[ $TERMINAL9_PANE_PRIVATE != 1 &&
          $(9private status 2>/dev/null) == *": on" ]]; then
        TERMINAL9_PANE_PRIVATE=1
    fi
    # Self-owned window: drop the inherited TERM9_OWNER so an ancestor
    # window's close-child-windows cannot reach the plugin window. The
    # plugin window's own pane stamps TERM9_OWNER=<this pid> instead.
    env -u TERM9_OWNER \
        TERMINAL9_WINDOW_PLUGIN=putty-terminal9 \
        TERMINAL9_PANE_PRIVATE="${TERMINAL9_PANE_PRIVATE:-}" \
        TERMINAL9_NATIVE_PLUGIN_DIR="$native_plugin_dir" \
        TERMINAL9_WINDOW_TARGET="$target" \
        CLIENTWEB_INITIAL_URL="$target" \
        "$terminal9_bin"
}

# Backwards-compatible alias.
puttyterm() { putty "$@"; }

# Extend 9help while this plugin is loaded: register a help section and
# install the shared dispatcher — it prints the stock 9help output followed
# by every registered plugin section. Registering and redefining are
# idempotent, so plugin load/reload order can never drop or duplicate a
# section.
_terminal9_putty_help_section() {
    printf '\n'
    printf '%s\n' "PuTTY Terminal (putty)"
    cat <<'HELP'
  putty [[user@]host[:port]]
      Open the PuTTY+Terminal9 window: a Terminal9 pane on top (all 9*
      commands work) and the real PuTTY program embedded in tabs below —
      the Configuration box in the first tab, each session in its own tab.
      Inside that pane, `putty help` / `9help` lists every command.
HELP
}
# Regular Terminal9 panes get plain 9help; only the plugin's own pane
# (identified by its control socket) registers the extra section.
if [[ -n ${PUTTY9_SOCKET:-} ]]; then
    case " ${TERMINAL9_9HELP_SECTIONS[*]-} " in
        *" _terminal9_putty_help_section "*) ;;
        *) TERMINAL9_9HELP_SECTIONS+=(_terminal9_putty_help_section) ;;
    esac
fi
9help() {
    command 9help "$@"
    local fn
    for fn in ${TERMINAL9_9HELP_SECTIONS[@]-}; do
        declare -F "$fn" >/dev/null 2>&1 && "$fn"
    done
}

# Executed directly (not sourced): install the plugin into Terminal9.
if [[ ${BASH_SOURCE[0]} == "${0}" ]]; then
    if _terminal9_putty_prepare_module; then
        # keep the loader file itself inside the plugins dir
        printf 'PuTTY Terminal: installing the plugin requires authentication.\n'
        sudo -v || exit 1
        install -Dm600 "$0" \
            "${XDG_CONFIG_HOME:-$HOME/.config}/terminal9/plugins/putty-terminal9.bash" ||
            printf 'PuTTY Terminal: could not update the plugin loader.\n' >&2
        printf 'PuTTY Terminal installed into Terminal9.\n'
        printf 'Run `putty` inside a Terminal9 pane to open it.\n'
    fi
fi
