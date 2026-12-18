#!/bin/sh
# preview.sh v1.4.1 - Autonomous crawler/bot preview router & middleware injector (POSIX sh)
# Guard against sourced execution (`. ./preview.sh`) mutating or exiting the caller's interactive shell:
if [ "${_PREVIEW_SH_SUBSHELL:-0}" != "1" ]; then
    _is_sourced=0
    if [ -n "${BASH_SOURCE:-}" ] && [ "${BASH_SOURCE}" != "$0" ]; then
        _is_sourced=1; _src_script="${BASH_SOURCE}"
    elif [ -n "${ZSH_EVAL_CONTEXT:-}" ]; then
        case "$ZSH_EVAL_CONTEXT" in *:file*) _is_sourced=1; _src_script="${0}" ;; esac
    else
        case "${0##*/}" in
            sh|-sh|dash|-dash|ash|-ash|bash|-bash|zsh|-zsh|ksh|-ksh)
                _is_sourced=1; _src_script="./preview.sh" ;;
        esac
    fi
    if [ "$_is_sourced" = "1" ]; then
        unset _is_sourced
        if [ -f "${_src_script:-}" ]; then
            printf '\033[1;33m[WARN]\033[0m Sourced execution detected; isolating in subshell to protect terminal session...\n' >&2
            _PREVIEW_SH_SUBSHELL=1 /bin/sh "$_src_script" "$@"
            _rc=$?; unset _src_script; return "$_rc"
        else
            printf '\033[1;31m[ERR ]\033[0m Cannot resolve script path when sourced from another directory; run /path/to/preview.sh directly.\n' >&2
            unset _src_script; return 1
        fi
    fi
    unset _is_sourced
fi
set -eu

# [0] Global Configuration & Runtime State
SCRIPT_NAME="${0##*/}"
SCRIPT_VERSION="1.4.1"

CFG_ACTION="apply"
CFG_URL="${PREVIEW_URL:-${PREVIEW_UPSTREAM:-}}"
CFG_URL_MODE="${PREVIEW_URL_MODE:-auto}"
CFG_BOT_PROFILE="${PREVIEW_BOT_PROFILE:-all}"
CFG_BOT_REGEX="${PREVIEW_BOT_REGEX:-}"
CFG_STRATEGY="${PREVIEW_STRATEGY:-auto}"
CFG_WORKSPACE="${PREVIEW_WORKSPACE:-}"
CFG_APP_PORT="${PREVIEW_APP_PORT:-auto}"
CFG_GATEWAY_PORT="${PREVIEW_GATEWAY_PORT:-auto}"
CFG_TIMEOUT="${PREVIEW_TIMEOUT:-4}"
CFG_WATCHDOG="${PREVIEW_WATCHDOG:-auto}"
CFG_SKIP_SELFTEST="${PREVIEW_SKIP_SELFTEST:-0}"
CFG_SAVE_ENV="${PREVIEW_SAVE_ENV:-1}"
CFG_STOP_ALL="0"
CFG_REVERT="0"
CFG_DEBUG="${DEBUG:-0}"

STATE_UNPRIVILEGED="0"
STATE_RUNTIME_DIR="/tmp"
STATE_ENV_CACHE=""
STATE_MANIFEST_FILE=""
STATE_WATCHDOG_PID_FILE=""
STATE_WATCHDOG_SCRIPT=""
STATE_SIDECAR_PID_FILE=""

# Actuation & Patch Tracking State
STATE_PATCH_TARGET=""
STATE_PATCH_BACKUP=""
STATE_AUX_FILES=""
STATE_PATCH_STATUS=""
STATE_NODE_ENV_FILE=""
STATE_RELOAD_CMD=""
STATE_SIDECAR_SCRIPT=""
STATE_SIDECAR_LOG=""
STATE_SIDECAR_PID=""
STATE_WATCHDOG_PID=""
STATE_SELFTEST_STATUS="SKIPPED"

# Telemetry & Topology State
STATE_STRATEGY_ID=""
STATE_STRATEGY_DESC=""
STATE_URL_SCHEME=""
STATE_URL_HOST=""
STATE_URL_PATH=""
STATE_RESOLVED_URL_MODE=""
STATE_RESOLVED_BOT_REGEX=""
STATE_WORKSPACE_DIR=""
STATE_WORKSPACE_SOURCE="default"

STATE_NGINX_PID=""
STATE_NGINX_CONF=""
STATE_NGINX_VHOST=""
STATE_NGINX_PORT=""
STATE_CADDY_PID=""
STATE_CADDY_CONF=""
STATE_CADDY_PORT=""
STATE_VITE_PID=""
STATE_VITE_CWD=""
STATE_VITE_PORT=""
STATE_VITE_CONFIG=""
STATE_NODE_PID=""
STATE_NODE_CWD=""
STATE_NODE_PORT=""
STATE_NODE_ENTRY=""
STATE_PHP_PID=""
STATE_PHP_PORT=""
STATE_PHP_DOCROOT=""
STATE_PHP_ROUTER=""
STATE_TUNNEL_INFO=""
CLEANUP_FILES=""

# [1] Core Utilities & Logging
# Print ANSI status messages to stderr and enforce temporary file cleanup on exit.
log_info() { printf '\033[1;34m[INFO]\033[0m %s\n' "$*" >&2; }
log_ok()   { printf '\033[1;32m[ OK ]\033[0m %s\n' "$*" >&2; }
log_warn() { printf '\033[1;33m[WARN]\033[0m %s\n' "$*" >&2; }
log_err()  { printf '\033[1;31m[ERR ]\033[0m %s\n' "$*" >&2; }
log_dbg()  { [ "$CFG_DEBUG" = "1" ] && printf '\033[0;36m[DBG ]\033[0m %s\n' "$*" >&2 || true; }

die() {
    log_err "$*"
    exit 1
}

register_cleanup() {
    CLEANUP_FILES="$CLEANUP_FILES $1"
}

on_exit_cleanup() {
    _ec=$?
    if [ -n "$CLEANUP_FILES" ]; then
        # shellcheck disable=SC2086
        rm -f $CLEANUP_FILES 2>/dev/null || true
    fi
    exit "$_ec"
}

trap on_exit_cleanup EXIT INT TERM

try_cmd() {
    log_dbg "exec: $*"
    "$@" && return 0 || return $?
}

is_uint() {
    case "$1" in
        ''|*[!0-9]*) return 1 ;;
        *) return 0 ;;
    esac
}

sleep_brief() {
    sleep 0.2 2>/dev/null || sleep 1
}

# Cross-UID & zombie-aware PID liveness check via /proc/<pid>/status.
proc_is_pid_alive() {
    _chk_pid="$1"
    is_uint "$_chk_pid" || return 1
    if [ -r "/proc/${_chk_pid}/status" ]; then
        grep -Eq '^State:[[:space:]]+Z' "/proc/${_chk_pid}/status" 2>/dev/null && return 1
        return 0
    fi
    [ -d "/proc/${_chk_pid}" ] && return 0
    kill -0 "$_chk_pid" 2>/dev/null && return 0
    return 1
}

proc_pid_owner_uid() {
    _opid="$1"
    if [ -r "/proc/${_opid}/status" ]; then
        awk '/^Uid:/ {print $2; exit}' "/proc/${_opid}/status" 2>/dev/null || true
    fi
}

proc_is_port_busy() {
    _chk_host="${1:-127.0.0.1}"
    _chk_port="$2"
    if command -v python3 >/dev/null 2>&1; then
        python3 -c "import socket,sys; s=socket.socket(socket.AF_INET,socket.SOCK_STREAM); s.settimeout(0.25); rc=s.connect_ex((sys.argv[1],int(sys.argv[2]))); s.close(); sys.exit(0 if rc==0 else 1)" "$_chk_host" "$_chk_port" >/dev/null 2>&1 && return 0
    fi
    if command -v ss >/dev/null 2>&1; then
        ss -H -ltn 2>/dev/null | awk '{print $4}' | grep -Eq "(^|:|\])${_chk_port}$" && return 0
    fi
    return 1
}

sys_escalate_if_sudo() {
    [ "$(id -u)" -eq 0 ] && return 0
    if [ "${PREVIEW_SH_SUDO_TRIED:-0}" != "1" ] && command -v sudo >/dev/null 2>&1; then
        if sudo -n true 2>/dev/null; then
            log_info "Escalating privileges via passwordless sudo..."
            export PREVIEW_SH_SUDO_TRIED=1
            exec sudo -n -E /bin/sh "$0" "$@"
        fi
    fi
    return 1
}

sys_init_runtime_paths() {
    _uid="$(id -u)"
    if [ "$_uid" -eq 0 ]; then
        STATE_UNPRIVILEGED="0"
        STATE_RUNTIME_DIR="/tmp"
    else
        STATE_UNPRIVILEGED="1"
        STATE_RUNTIME_DIR="/tmp/preview_rt_${_uid}"
        mkdir -p "$STATE_RUNTIME_DIR" 2>/dev/null || true
    fi
    STATE_ENV_CACHE="${STATE_RUNTIME_DIR}/preview_last_url.env"
    STATE_MANIFEST_FILE="${STATE_RUNTIME_DIR}/preview_manifest.env"
    STATE_WATCHDOG_PID_FILE="${STATE_RUNTIME_DIR}/preview_watchdog.pid"
    STATE_WATCHDOG_SCRIPT="${STATE_RUNTIME_DIR}/preview_watchdog.sh"
    STATE_SIDECAR_PID_FILE="${STATE_RUNTIME_DIR}/preview_sidecar.pid"
    STATE_SIDECAR_SCRIPT="${STATE_RUNTIME_DIR}/preview_sidecar_proxy.py"
    STATE_SIDECAR_LOG="${STATE_RUNTIME_DIR}/preview_sidecar.log"
}

# [2] CLI Parser & Validation
# Primary UX: ./preview.sh --url https://example.com/preview (with cached zero-arg support on re-runs).
print_help() {
    cat << HELP
$SCRIPT_NAME v$SCRIPT_VERSION - Autonomous Crawler / Bot Preview Router

Usage:
  $SCRIPT_NAME --url <https://example.com/preview> [OPTIONS]
  $SCRIPT_NAME [Lifecycle Flag]

Lifecycle:
  --plan, --dry-run          Sense active web stack and print routing strategy without modifying files
  --status                   Show active preview routing strategy, patched targets, or sidecar PIDs
  --stop [--all]             Stop managed preview sidecar/watchdog processes
  --revert, --clean          Stop managed processes and restore all patched configs from .preview.bak
  -h, --help                 Show help message
  -v, --version              Show version

Options:
  -u, --url, --upstream URL  External preview endpoint URL (e.g. https://example.com/preview)
      --url-mode MODE        Path forwarding mode: auto | mirror | fixed (default: $CFG_URL_MODE)
      --bot-profile PROFILE  Target User-Agent set: all | search | social | custom (default: $CFG_BOT_PROFILE)
      --bot-regex REGEX      Custom case-insensitive User-Agent regex (overrides --bot-profile)
      --strategy STRAT       Force strategy: auto | nginx | caddy | vite | node | php | sidecar
  -w, --workspace PATH       Target project directory override (auto-discovered if omitted)
      --app-port PORT        Target local application port override
      --gateway-port PORT    Sidecar gateway listen port when using sidecar strategy
      --timeout SEC          Upstream fetch timeout in seconds before fail-open (default: $CFG_TIMEOUT)
      --watchdog / --no-watchdog  Enable/disable background supervisor for sidecar/services
      --skip-selftest        Skip dual-persona (Bot vs Human) HTTP verification
      --debug                Enable verbose trace logging (DEBUG=1)
HELP
}

# Strip accidental angle brackets if user literally pastes `--url <https://example.com/preview>`
 sanitize_url_input() {
    _raw="$1"
    _raw="${_raw#<}"
    _raw="${_raw%>}"
    printf '%s' "$_raw"
}

parse_args() {
    _pos=0
    while [ $# -gt 0 ]; do
        case "$1" in
            --plan|--dry-run)   CFG_ACTION="plan"; shift ;;
            --status)           CFG_ACTION="status"; shift ;;
            --stop)             CFG_ACTION="stop"; shift ;;
            --revert|--clean)   CFG_ACTION="revert"; CFG_REVERT="1"; shift ;;
            --all)              CFG_STOP_ALL="1"; shift ;;
            -h|--help)          CFG_ACTION="help"; shift ;;
            -v|--version)       CFG_ACTION="version"; shift ;;
            -u|--url|--upstream)
                [ $# -ge 2 ] || die "Option $1 requires a valid http(s) URL."
                CFG_URL="$(sanitize_url_input "$2")"; shift 2 ;;
            --url=*|--upstream=*)
                CFG_URL="$(sanitize_url_input "${1#*=}")"; shift ;;
            --url-mode|--upstream-mode)
                [ $# -ge 2 ] || die "Option $1 requires MODE (auto|mirror|fixed)."
                CFG_URL_MODE="$2"; shift 2 ;;
            --url-mode=*|--upstream-mode=*)
                CFG_URL_MODE="${1#*=}"; shift ;;
            --bot-profile)
                [ $# -ge 2 ] || die "Option $1 requires PROFILE (all|search|social|custom)."
                CFG_BOT_PROFILE="$2"; shift 2 ;;
            --bot-profile=*)    CFG_BOT_PROFILE="${1#*=}"; shift ;;
            --bot-regex)
                [ $# -ge 2 ] || die "Option $1 requires REGEX."
                CFG_BOT_REGEX="$2"; CFG_BOT_PROFILE="custom"; shift 2 ;;
            --bot-regex=*)      CFG_BOT_REGEX="${1#*=}"; CFG_BOT_PROFILE="custom"; shift ;;
            --strategy)
                [ $# -ge 2 ] || die "Option $1 requires STRAT (auto|nginx|caddy|vite|node|php|sidecar)."
                CFG_STRATEGY="$2"; shift 2 ;;
            --strategy=*)       CFG_STRATEGY="${1#*=}"; shift ;;
            -w|--workspace)
                [ $# -ge 2 ] || die "Option $1 requires PATH."
                CFG_WORKSPACE="$2"; shift 2 ;;
            --workspace=*)      CFG_WORKSPACE="${1#*=}"; shift ;;
            --app-port)
                [ $# -ge 2 ] || die "Option $1 requires PORT."
                CFG_APP_PORT="$2"; shift 2 ;;
            --app-port=*)       CFG_APP_PORT="${1#*=}"; shift ;;
            --gateway-port)
                [ $# -ge 2 ] || die "Option $1 requires PORT."
                CFG_GATEWAY_PORT="$2"; shift 2 ;;
            --gateway-port=*)   CFG_GATEWAY_PORT="${1#*=}"; shift ;;
            --timeout)
                [ $# -ge 2 ] || die "Option $1 requires seconds."
                CFG_TIMEOUT="$2"; shift 2 ;;
            --timeout=*)        CFG_TIMEOUT="${1#*=}"; shift ;;
            --watchdog)         CFG_WATCHDOG="1"; shift ;;
            --no-watchdog)      CFG_WATCHDOG="0"; shift ;;
            --skip-selftest)    CFG_SKIP_SELFTEST="1"; shift ;;
            --no-save-env)      CFG_SAVE_ENV="0"; shift ;;
            --debug)            CFG_DEBUG="1"; shift ;;
            --)                 shift; break ;;
            -*)                 die "Unknown option: $1 (see --help)" ;;
            *)
                _pos=$((_pos + 1))
                case "$_pos" in
                    1)
                        case "$1" in
                            http://*|https://*|\<http://*\>|\<https://*\>)
                                CFG_URL="$(sanitize_url_input "$1")" ;;
                            *)
                                die "Unexpected positional argument '$1'. Pass --url https://example.com/preview" ;;
                        esac
                        ;;
                    *) die "Unexpected positional argument: $1" ;;
                esac
                shift ;;
        esac
    done
}

url_load_or_cache() {
    # Load cached URL from .preview.env in workspace or /tmp if --url omitted on subsequent runs
    if [ -z "$CFG_URL" ]; then
        for _ef in "$(pwd 2>/dev/null || echo /)/.preview.env" "$STATE_ENV_CACHE" /tmp/preview_last_url.env; do
            if [ -f "$_ef" ] && [ -r "$_ef" ]; then
                _cached="$(sed -n 's/^PREVIEW_URL="\(.*\)"$/\1/p' "$_ef" 2>/dev/null | head -n 1 || true)"
                if [ -n "$_cached" ]; then
                    CFG_URL="$_cached"
                    log_info "Loaded cached preview URL from $_ef: $CFG_URL"
                    break
                fi
            fi
        done
    fi
}

url_parse_and_validate() {
    url_load_or_cache

    if [ -z "$CFG_URL" ]; then
        if [ "$CFG_ACTION" = "plan" ]; then
            CFG_URL="https://example.com/preview"
            log_warn "No --url provided for --plan; simulating with placeholder: $CFG_URL"
        else
            die "Missing preview URL. Usage: ./$SCRIPT_NAME --url https://example.com/preview"
        fi
    fi

    case "$CFG_URL" in
        http://*)
            STATE_URL_SCHEME="http"
            _rem="${CFG_URL#http://}"
            ;;
        https://*)
            STATE_URL_SCHEME="https"
            _rem="${CFG_URL#https://}"
            ;;
        *)
            die "Invalid --url '$CFG_URL' (must start with http:// or https://)."
            ;;
    esac

    STATE_URL_HOST="${_rem%%/*}"
    [ -n "$STATE_URL_HOST" ] || die "Invalid --url '$CFG_URL' (missing hostname)."

    case "$_rem" in
        */*) STATE_URL_PATH="/${_rem#*/}" ;;
        *)   STATE_URL_PATH="/" ;;
    esac

    # Smart URL Forwarding Mode heuristic:
    # - If user gives root URL (https://preview.aws.com or https://preview.aws.com/), default to `mirror` (forward incoming URI + query).
    # - If user gives a specific sub-path/endpoint (https://example.com/preview or .../preview.html),
    #   `mirror` joins base prefix + incoming path unless it ends in .html/.php/.json where `fixed` is clearly intended!
    if [ "$CFG_URL_MODE" = "auto" ]; then
        case "$STATE_URL_PATH" in
            *.html|*.htm|*.php|*.json|*.xml)
                STATE_RESOLVED_URL_MODE="fixed" ;;
            *)
                STATE_RESOLVED_URL_MODE="mirror" ;;
        esac
    else
        case "$CFG_URL_MODE" in
            mirror|fixed) STATE_RESOLVED_URL_MODE="$CFG_URL_MODE" ;;
            *) die "Invalid --url-mode '$CFG_URL_MODE' (expected auto, mirror, or fixed)." ;;
        esac
    fi

    if [ "$CFG_SAVE_ENV" = "1" ] && [ "$CFG_ACTION" = "apply" ]; then
        printf 'PREVIEW_URL="%s"\n' "$CFG_URL" > "$STATE_ENV_CACHE" 2>/dev/null || true
    fi
}

bot_resolve_regex() {
    _re_search="Googlebot|Google-InspectionTool|GoogleOther|AdsBot-Google|APIs-Google|Mediapartners-Google|bingbot|BingPreview|Applebot|DuckDuckBot|YandexBot|Baiduspider|Sogou|Exabot|ia_archiver|PetalBot|AhrefsBot|SemrushBot"
    _re_social="Twitterbot|facebookexternalhit|Facebot|meta-externalagent|LinkedInBot|Slackbot|Slack-ImgProxy|WhatsApp|TelegramBot|Discordbot|Pinterestbot|vkShare|Line|Viber|SkypeUriPreview"

    case "$CFG_BOT_PROFILE" in
        all)    STATE_RESOLVED_BOT_REGEX="(${_re_search}|${_re_social})" ;;
        search) STATE_RESOLVED_BOT_REGEX="(${_re_search})" ;;
        social) STATE_RESOLVED_BOT_REGEX="(${_re_social})" ;;
        custom)
            [ -n "$CFG_BOT_REGEX" ] || die "--bot-profile custom requires --bot-regex REGEX."
            STATE_RESOLVED_BOT_REGEX="$CFG_BOT_REGEX"
            ;;
        *) die "Invalid --bot-profile '$CFG_BOT_PROFILE' (expected all, search, social, or custom)." ;;
    esac
}

validate_config() {
    sys_init_runtime_paths
    is_uint "$CFG_TIMEOUT" && [ "$CFG_TIMEOUT" -ge 1 ] || die "--timeout must be a positive integer (seconds)."
    if [ "$CFG_APP_PORT" != "auto" ]; then
        is_uint "$CFG_APP_PORT" || die "--app-port must be an integer."
    fi
    if [ "$CFG_GATEWAY_PORT" != "auto" ]; then
        is_uint "$CFG_GATEWAY_PORT" || die "--gateway-port must be an integer."
    fi

    if [ "$CFG_ACTION" = "apply" ] || [ "$CFG_ACTION" = "plan" ]; then
        url_parse_and_validate
        bot_resolve_regex
    fi
    [ "$CFG_DEBUG" = "1" ] && set -x || true
}

# [3] Stack & Ingress Telemetry Sensor
# Fingerprint live processes (/proc), listening ports, and project workspace files.
auto_sense_processes() {
    STATE_NGINX_PID=""; STATE_CADDY_PID=""
    STATE_VITE_PID=""; STATE_VITE_CWD=""; STATE_VITE_PORT=""
    STATE_NODE_PID=""; STATE_NODE_CWD=""; STATE_NODE_PORT=""; STATE_NODE_ENTRY=""
    STATE_PHP_PID=""; STATE_PHP_PORT=""; STATE_PHP_DOCROOT=""; STATE_PHP_ROUTER=""
    STATE_TUNNEL_INFO=""

    for _pdir in /proc/[0-9]*; do
        [ -s "${_pdir}/cmdline" ] || continue
        _pid="${_pdir#/proc/}"
        [ "$_pid" != "$$" ] || continue
        _cmd="$(tr '\000' ' ' < "${_pdir}/cmdline" 2>/dev/null || true)"
        [ -n "$_cmd" ] || continue

        # 1. Edge Web Servers (Nginx / Caddy)
        case "$_cmd" in
            *"nginx: master"*|"/usr/sbin/nginx"*|"nginx "*)
                if [ -z "$STATE_NGINX_PID" ] && proc_is_pid_alive "$_pid"; then
                    STATE_NGINX_PID="$_pid"
                    _nc="$(printf '%s' "$_cmd" | sed -n 's/.* -c \([^ ]*\).*/\1/p')"
                    [ -n "$_nc" ] && [ -f "$_nc" ] && STATE_NGINX_CONF="$_nc"
                fi
                ;;
            *"caddy run"*|*"caddy start"*|"/usr/bin/caddy"*)
                if [ -z "$STATE_CADDY_PID" ] && proc_is_pid_alive "$_pid"; then
                    STATE_CADDY_PID="$_pid"
                    _cc="$(printf '%s' "$_cmd" | sed -n 's/.*--config \([^ ]*\).*/\1/p')"
                    if [ -n "$_cc" ] && [ -f "$_cc" ]; then
                        STATE_CADDY_CONF="$_cc"
                    elif [ -e "/proc/${_pid}/cwd/Caddyfile" ]; then
                        STATE_CADDY_CONF="$(readlink "/proc/${_pid}/cwd" 2>/dev/null || echo '')/Caddyfile"
                    fi
                fi
                ;;
        esac

        # 2. Vite Dev / Vite Preview Server
        case "$_cmd" in
            *"vite"*)
                case "$_cmd" in
                    *"preview.sh"*|*"setup-php"*|*"grep"*|*"vim"*|*"nano"*) ;;
                    *node*|*bun*|*deno*|*/bin/vite*|*node_modules/.bin/vite*)
                        if [ -z "$STATE_VITE_PID" ] && proc_is_pid_alive "$_pid"; then
                            STATE_VITE_PID="$_pid"
                            [ -e "/proc/${_pid}/cwd" ] && STATE_VITE_CWD="$(readlink "/proc/${_pid}/cwd" 2>/dev/null || true)"
                            _vp="$(printf '%s' "$_cmd" | sed -n 's/.*--port[= ]\([0-9][0-9]*\).*/\1/p')"
                            if [ -z "$_vp" ]; then
                                case "$_cmd" in
                                    *"vite preview"*) _vp="4173" ;;
                                    *)                _vp="5173" ;;
                                esac
                            fi
                            STATE_VITE_PORT="$_vp"
                        fi
                        ;;
                esac
                ;;
        esac

        # 3. Standalone Node.js Production Server (Express / Fastify / Next / Custom HTTP)
        case "$_cmd" in
            node\ *|*/node\ *|bun\ *|*/bun\ *)
                case "$_cmd" in
                    *"vite"*|*"preview_sidecar"*|*"esbuild"*|*"tsserver"*|*"npm "*|*"pnpm "*|*"yarn "*) ;;
                    *)
                        if [ -z "$STATE_NODE_PID" ] && proc_is_pid_alive "$_pid"; then
                            STATE_NODE_PID="$_pid"
                            [ -e "/proc/${_pid}/cwd" ] && STATE_NODE_CWD="$(readlink "/proc/${_pid}/cwd" 2>/dev/null || true)"
                            _entry="$(printf '%s' "$_cmd" | awk '{for(i=2;i<=NF;i++) if($i !~ /^-/){print $i; exit}}')"
                            STATE_NODE_ENTRY="$_entry"
                        fi
                        ;;
                esac
                ;;
        esac

        # 4. PHP Built-in CLI Server (`php -S host:port`)
        case "$_cmd" in
            *" -S "*":"*)
                case "$_cmd" in
                    *php*)
                        if [ -z "$STATE_PHP_PID" ] && proc_is_pid_alive "$_pid"; then
                            STATE_PHP_PID="$_pid"
                            STATE_PHP_PORT="$(printf '%s' "$_cmd" | sed -n 's/.* -S [^ ]*:\([0-9][0-9]*\).*/\1/p')"
                            STATE_PHP_DOCROOT="$(printf '%s' "$_cmd" | sed -n 's/.* -t \([^ ]*\).*/\1/p')"
                            STATE_PHP_ROUTER="$(printf '%s' "$_cmd" | awk '{if ($NF ~ /\.php$/) print $NF}')"
                        fi
                        ;;
                esac
                ;;
        esac

        # 5. Ingress Tunnels (ngrok / cloudflared / frpc)
        case "$_cmd" in
            *"ngrok http"*|*"cloudflared tunnel"*|*"frpc"*)
                [ -z "$STATE_TUNNEL_INFO" ] && STATE_TUNNEL_INFO="${_cmd%% *} (PID $_pid)"
                ;;
        esac
    done
}

auto_sense_workspace_and_configs() {
    # Resolve primary workspace directory
    if [ -n "$CFG_WORKSPACE" ]; then
        [ -d "$CFG_WORKSPACE" ] || die "Specified --workspace '$CFG_WORKSPACE' does not exist."
        STATE_WORKSPACE_DIR="$CFG_WORKSPACE"
        STATE_WORKSPACE_SOURCE="cli"
    elif [ -n "$STATE_VITE_CWD" ] && [ -d "$STATE_VITE_CWD" ]; then
        STATE_WORKSPACE_DIR="$STATE_VITE_CWD"
        STATE_WORKSPACE_SOURCE="live:vite-cwd"
    elif [ -n "$STATE_NODE_CWD" ] && [ -d "$STATE_NODE_CWD" ]; then
        STATE_WORKSPACE_DIR="$STATE_NODE_CWD"
        STATE_WORKSPACE_SOURCE="live:node-cwd"
    else
        _pwd_w="$(pwd 2>/dev/null || echo /)"
        STATE_WORKSPACE_DIR="$_pwd_w"
        STATE_WORKSPACE_SOURCE="pwd"
        for _d in "$_pwd_w" /app /usr/src/app /var/www/html; do
            [ -d "$_d" ] || continue
            if [ -f "${_d%/}/vite.config.ts" ] || [ -f "${_d%/}/vite.config.js" ] || [ -f "${_d%/}/vite.config.mjs" ] || [ -f "${_d%/}/package.json" ] || [ -f "${_d%/}/index.php" ]; then
                STATE_WORKSPACE_DIR="$_d"
                [ "$_d" != "$_pwd_w" ] && STATE_WORKSPACE_SOURCE="auto:project-dir"
                break
            fi
        done
    fi

    # Locate Vite config if present
    STATE_VITE_CONFIG=""
    for _base in "$STATE_WORKSPACE_DIR" "${STATE_VITE_CWD:-}" /app /usr/src/app; do
        [ -n "$_base" ] && [ -d "$_base" ] || continue
        for _vf in vite.config.ts vite.config.mts vite.config.js vite.config.mjs; do
            if [ -f "${_base%/}/${_vf}" ]; then
                STATE_VITE_CONFIG="${_base%/}/${_vf}"
                break 2
            fi
        done
    done

    # Locate active Nginx vhost file
    STATE_NGINX_VHOST=""
    [ -z "$STATE_NGINX_CONF" ] && [ -f /etc/nginx/nginx.conf ] && STATE_NGINX_CONF="/etc/nginx/nginx.conf"
    if [ -n "$STATE_NGINX_PID" ] || [ -f "${STATE_NGINX_CONF:-/nonexistent}" ]; then
        for _ngf in /etc/nginx/sites-enabled/* /etc/nginx/conf.d/*.conf /etc/nginx/http.d/*.conf "$STATE_NGINX_CONF"; do
            [ -f "$_ngf" ] && [ -r "$_ngf" ] || continue
            if grep -Eq '^[[:space:]]*server[[:space:]]*\{' "$_ngf" 2>/dev/null; then
                STATE_NGINX_VHOST="$_ngf"
                _np="$(sed -n 's/^[[:space:]]*listen[[:space:]]\+\([0-9][0-9]*\).*/\1/p' "$_ngf" 2>/dev/null | head -n 1 || true)"
                STATE_NGINX_PORT="${_np:-80}"
                break
            fi
        done
    fi

    # Locate Caddyfile if not found from cmdline
    if [ -z "$STATE_CADDY_CONF" ]; then
        for _cf in "${STATE_WORKSPACE_DIR%/}/Caddyfile" /app/Caddyfile /etc/caddy/Caddyfile; do
            if [ -f "$_cf" ] && [ -r "$_cf" ]; then
                STATE_CADDY_CONF="$_cf"
                break
            fi
        done
    fi
}

# [4] Autonomous Topology Decision Engine (S1..S5)
# Select optimal interception layer from outer ingress down to application runtime or sidecar airbag.
auto_decide_strategy() {
    auto_sense_processes
    auto_sense_workspace_and_configs

    _can_root="0"
    if [ "$(id -u)" -eq 0 ]; then
        _can_root="1"
    elif [ "${PREVIEW_SH_SUDO_TRIED:-0}" != "1" ] && command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
        _can_root="1"
    fi

    # Allow manual --strategy override first
    if [ "$CFG_STRATEGY" != "auto" ]; then
        case "$CFG_STRATEGY" in
            nginx)   STATE_STRATEGY_ID="S1-NGINX";   STATE_STRATEGY_DESC="Edge Nginx Bot Gatekeeper (Manual Override)" ;;
            caddy)   STATE_STRATEGY_ID="S1-CADDY";   STATE_STRATEGY_DESC="Edge Caddy Bot Gatekeeper (Manual Override)" ;;
            vite)    STATE_STRATEGY_ID="S2-VITE";    STATE_STRATEGY_DESC="Vite Middleware Plugin Injector (Manual Override)" ;;
            node)    STATE_STRATEGY_ID="S3-NODE";    STATE_STRATEGY_DESC="Node.js HTTP Server Preload Hook (Manual Override)" ;;
            php)     STATE_STRATEGY_ID="S4-PHP";     STATE_STRATEGY_DESC="PHP Early-Return Bot Router Hook (Manual Override)" ;;
            sidecar) STATE_STRATEGY_ID="S5-SIDECAR"; STATE_STRATEGY_DESC="Standalone Sidecar Reverse-Proxy Airbag (Manual Override)" ;;
            *) die "Unsupported --strategy '$CFG_STRATEGY' (expected auto, nginx, caddy, vite, node, php, or sidecar)." ;;
        esac
    else
        # Autonomous Hierarchy:
        # 1. Active Edge Nginx/Caddy (if writable/root capable) intercepts traffic before static dist/ or upstream app
        if [ -n "$STATE_NGINX_PID" ] && [ -n "$STATE_NGINX_VHOST" ] && { [ "$_can_root" = "1" ] || [ -w "$STATE_NGINX_VHOST" ]; }; then
            STATE_STRATEGY_ID="S1-NGINX"
            STATE_STRATEGY_DESC="Edge Nginx Bot Gatekeeper (${STATE_NGINX_VHOST})"
        elif [ -n "$STATE_CADDY_PID" ] && [ -n "$STATE_CADDY_CONF" ] && { [ "$_can_root" = "1" ] || [ -w "$STATE_CADDY_CONF" ]; }; then
            STATE_STRATEGY_ID="S1-CADDY"
            STATE_STRATEGY_DESC="Edge Caddy Bot Gatekeeper (${STATE_CADDY_CONF})"
        # 2. Vite Dev / Preview Project (live process or workspace vite.config.*)
        elif [ -n "$STATE_VITE_CONFIG" ] && [ -w "$STATE_VITE_CONFIG" ]; then
            STATE_STRATEGY_ID="S2-VITE"
            STATE_STRATEGY_DESC="Vite Server/Preview Middleware Plugin (${STATE_VITE_CONFIG})"
        # 3. Live Node.js Production Server
        elif [ -n "$STATE_NODE_PID" ] || [ -f "${STATE_WORKSPACE_DIR%/}/package.json" ]; then
            if [ -w "$STATE_WORKSPACE_DIR" ]; then
                STATE_STRATEGY_ID="S3-NODE"
                STATE_STRATEGY_DESC="Node.js HTTP Preload Middleware (${STATE_WORKSPACE_DIR})"
            else
                STATE_STRATEGY_ID="S5-SIDECAR"
                STATE_STRATEGY_DESC="Zero-Invasion Sidecar Proxy Airbag (read-only Node workspace)"
            fi
        # 4. PHP Ecosystem (managed setup-php.sh router or index.php workspace)
        elif [ -n "$STATE_PHP_PID" ] || [ -f "${STATE_WORKSPACE_DIR%/}/index.php" ]; then
            STATE_STRATEGY_ID="S4-PHP"
            STATE_STRATEGY_DESC="PHP Front-Controller / INI Prepend Bot Hook"
        # 5. Fallback Universal Sidecar Reverse-Proxy Airbag
        else
            STATE_STRATEGY_ID="S5-SIDECAR"
            STATE_STRATEGY_DESC="Standalone Sidecar Reverse-Proxy Gateway"
        fi
    fi

    # Resolve target application port & watchdog defaults
    if [ "$CFG_APP_PORT" = "auto" ]; then
        if [ -n "$STATE_NGINX_PORT" ] && [ "$STATE_STRATEGY_ID" = "S1-NGINX" ]; then
            CFG_APP_PORT="$STATE_NGINX_PORT"
        elif [ -n "$STATE_VITE_PORT" ]; then
            CFG_APP_PORT="$STATE_VITE_PORT"
        elif [ -n "$STATE_PHP_PORT" ]; then
            CFG_APP_PORT="$STATE_PHP_PORT"
        else
            CFG_APP_PORT="5173"
        fi
    fi

    if [ "$CFG_GATEWAY_PORT" = "auto" ]; then
        CFG_GATEWAY_PORT="8088"
    fi

    if [ "$CFG_WATCHDOG" = "auto" ]; then
        case "$STATE_STRATEGY_ID" in
            S5-SIDECAR) CFG_WATCHDOG="1" ;;
            *)          CFG_WATCHDOG="0" ;;
        esac
    fi
}

auto_print_plan() {
    _stack_summary=""
    [ -n "$STATE_NGINX_PID" ]  && _stack_summary="${_stack_summary}Nginx(PID ${STATE_NGINX_PID}, :${STATE_NGINX_PORT:-80}) "
    [ -n "$STATE_CADDY_PID" ]  && _stack_summary="${_stack_summary}Caddy(PID ${STATE_CADDY_PID}) "
    [ -n "$STATE_VITE_PID" ]   && _stack_summary="${_stack_summary}Vite(PID ${STATE_VITE_PID}, :${STATE_VITE_PORT}) "
    [ -n "$STATE_NODE_PID" ]   && _stack_summary="${_stack_summary}Node(PID ${STATE_NODE_PID}, ${STATE_NODE_ENTRY:-app}) "
    [ -n "$STATE_PHP_PID" ]    && _stack_summary="${_stack_summary}PHP(PID ${STATE_PHP_PID}, :${STATE_PHP_PORT}) "
    [ -n "$STATE_TUNNEL_INFO" ] && _stack_summary="${_stack_summary}Tunnel(${STATE_TUNNEL_INFO}) "
    [ -n "$_stack_summary" ]   || _stack_summary="no live web process detected (static/offline workspace)"

    printf '\n\033[1;34m┌──────────────────────────────────────────────────────────────────┐\033[0m\n' >&2
    printf '\033[1;34m│\033[0m  \033[1mAutonomous Bot Preview Routing Plan\033[0m (v%s)                    \033[1;34m│\033[0m\n' "$SCRIPT_VERSION" >&2
    printf '\033[1;34m├──────────────────────────────────────────────────────────────────┤\033[0m\n' >&2
    printf '\033[1;34m│\033[0m  Strategy     : \033[1;36m[%s]\033[0m %s\n' "$STATE_STRATEGY_ID" "$STATE_STRATEGY_DESC" >&2
    printf '\033[1;34m│\033[0m  Active Stack : %s\n' "$_stack_summary" >&2
    printf '\033[1;34m│\033[0m  Workspace    : %s (%s)\n' "$STATE_WORKSPACE_DIR" "$STATE_WORKSPACE_SOURCE" >&2
    printf '\033[1;34m│\033[0m  Preview URL  : %s (mode=%s, timeout=%ss)\n' "$CFG_URL" "$STATE_RESOLVED_URL_MODE" "$CFG_TIMEOUT" >&2
    printf '\033[1;34m│\033[0m  Upstream Host: %s://%s (base_path=%s)\n' "$STATE_URL_SCHEME" "$STATE_URL_HOST" "$STATE_URL_PATH" >&2
    printf '\033[1;34m│\033[0m  Bot Profile  : %s | Vary: User-Agent | Fail-Open: enabled\n' "$CFG_BOT_PROFILE" >&2
    printf '\033[1;34m│\033[0m  Target Port  : app=%s | sidecar_gateway=%s | watchdog=%s\n' "$CFG_APP_PORT" "$CFG_GATEWAY_PORT" "$CFG_WATCHDOG" >&2
    printf '\033[1;34m└──────────────────────────────────────────────────────────────────┘\033[0m\n' >&2
}

# [5] Transactional Injectors & Sidecar Gateway
# Write zero-dependency ESM/CJS Node & Vite bot-preview middleware and transactionally patch configs.
js_escape_single() {
    printf '%s' "$1" | sed "s/\\\\/\\\\\\\\/g; s/'/\\\\'/g"
}

js_write_preview_middleware_mjs() {
    _mw_path="$1"
    _esc_url="$(js_escape_single "$CFG_URL")"
    _esc_mode="$(js_escape_single "$STATE_RESOLVED_URL_MODE")"
    _esc_regex="$(js_escape_single "$STATE_RESOLVED_BOT_REGEX")"
    _timeout_ms=$(( CFG_TIMEOUT * 1000 ))

    log_info "Writing zero-dependency bot preview middleware -> $_mw_path"
    cat << MWMJS > "$_mw_path"
// Auto-generated by preview.sh v${SCRIPT_VERSION} - Autonomous Crawler/Bot Preview Middleware
import http from 'node:http';
import https from 'node:https';
import { URL } from 'node:url';
import zlib from 'node:zlib';

export const PREVIEW_CONFIG = {
  upstreamUrl: '${_esc_url}',
  urlMode: '${_esc_mode}',
  botRegex: new RegExp('${_esc_regex}', 'i'),
  timeoutMs: ${_timeout_ms},
};

const ASSET_EXT_RE = /\.(?:js|mjs|cjs|ts|tsx|jsx|css|scss|less|map|json|wasm|png|jpe?g|gif|webp|avif|svg|ico|woff2?|ttf|otf|eot|mp4|webm|mp3|pdf|zip|gz|txt|xml)$/i;
const BYPASS_PREFIX_RE = /^\/(?:@vite|@fs|@id|__vite_ping|node_modules|src|assets|api)\b/i;

function appendVaryUserAgent(res) {
  const prev = res.getHeader ? res.getHeader('Vary') : null;
  if (!prev) {
    if (res.setHeader) res.setHeader('Vary', 'User-Agent');
    return;
  }
  const val = Array.isArray(prev) ? prev.join(', ') : String(prev);
  if (!/user-agent/i.test(val) && res.setHeader) {
    res.setHeader('Vary', val + ', User-Agent');
  }
}

export function shouldInterceptBotRequest(req) {
  if (!req || !req.headers) return false;
  if (req.headers['x-preview-loop'] || req.headers['x-preview-bypass']) return false;
  const method = (req.method || 'GET').toUpperCase();
  if (method !== 'GET' && method !== 'HEAD') return false;

  const rawUrl = req.originalUrl || req.url || '/';
  const pathname = rawUrl.split('?')[0] || '/';
  if (BYPASS_PREFIX_RE.test(pathname) || ASSET_EXT_RE.test(pathname)) return false;

  const accept = String(req.headers['accept'] || '*/*');
  if (accept && !accept.includes('text/html') && !accept.includes('*/*') && !accept.includes('application/xhtml+xml')) {
    return false;
  }

  const ua = String(req.headers['user-agent'] || '');
  return ua.length > 0 && PREVIEW_CONFIG.botRegex.test(ua);
}

export function buildUpstreamTargetUrl(rawReqUrl) {
  const base = new URL(PREVIEW_CONFIG.upstreamUrl);
  if (PREVIEW_CONFIG.urlMode === 'fixed') {
    return base;
  }
  const qIdx = rawReqUrl.indexOf('?');
  const reqPath = qIdx >= 0 ? rawReqUrl.slice(0, qIdx) : rawReqUrl;
  const reqQuery = qIdx >= 0 ? rawReqUrl.slice(qIdx + 1) : '';

  const basePath = base.pathname.replace(/\/+$/, '');
  const cleanReq = reqPath.replace(/^\/+/, '');
  if (cleanReq) {
    base.pathname = (basePath ? basePath : '') + '/' + cleanReq;
  } else {
    base.pathname = basePath || '/';
  }
  if (reqQuery) {
    base.search = base.search ? (base.search + '&' + reqQuery) : ('?' + reqQuery);
  }
  return base;
}

export function createPreviewMiddleware() {
  return function previewBotMiddleware(req, res, next) {
    appendVaryUserAgent(res);
    if (!shouldInterceptBotRequest(req)) {
      return typeof next === 'function' ? next() : false;
    }

    let target;
    try {
      target = buildUpstreamTargetUrl(req.originalUrl || req.url || '/');
    } catch (_e) {
      return typeof next === 'function' ? next() : false;
    }

    const client = target.protocol === 'https:' ? https : http;
    let settled = false;
    const failOpen = () => {
      if (settled) return;
      settled = true;
      if (!res.headersSent && typeof next === 'function') {
        next();
      }
    };

    const proxyReq = client.request(
      target,
      {
        method: (req.method || 'GET').toUpperCase(),
        timeout: PREVIEW_CONFIG.timeoutMs,
        headers: {
          'Host': target.host,
          'User-Agent': req.headers['user-agent'] || 'PreviewBotRouter/1.1',
          'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
          'Accept-Encoding': 'gzip, deflate',
          'X-Forwarded-For': req.socket?.remoteAddress || '127.0.0.1',
          'X-Preview-Original-Host': req.headers['host'] || '',
          'X-Preview-Original-Uri': req.originalUrl || req.url || '/',
          'X-Preview-Loop': '1',
        },
      },
      (proxyRes) => {
        const code = proxyRes.statusCode || 502;
        if (code >= 500) {
          proxyRes.resume();
          return failOpen();
        }
        settled = true;
        let stream = proxyRes;
        const enc = String(proxyRes.headers['content-encoding'] || '').toLowerCase();
        if (enc === 'gzip') stream = proxyRes.pipe(zlib.createGunzip());
        else if (enc === 'deflate') stream = proxyRes.pipe(zlib.createInflate());

        const chunks = [];
        stream.on('data', (c) => chunks.push(c));
        stream.on('error', () => failOpen());
        stream.on('end', () => {
          if (res.headersSent) return;
          const body = Buffer.concat(chunks);
          res.statusCode = code;
          if (proxyRes.headers['location']) {
            res.setHeader('Location', proxyRes.headers['location']);
          }
          res.setHeader('Content-Type', proxyRes.headers['content-type'] || 'text/html; charset=utf-8');
          res.setHeader('Content-Length', body.length);
          res.setHeader('Cache-Control', 'private, no-store, max-age=0');
          res.setHeader('X-Preview-Routed', '1');
          appendVaryUserAgent(res);
          if ((req.method || 'GET').toUpperCase() === 'HEAD') {
            res.end();
          } else {
            res.end(body);
          }
        });
      }
    );

    proxyReq.on('timeout', () => {
      proxyReq.destroy();
      failOpen();
    });
    proxyReq.on('error', () => failOpen());
    proxyReq.end();
    return true;
  };
}

export function previewBotVitePlugin() {
  const mw = createPreviewMiddleware();
  return {
    name: 'autonomous-bot-preview-router',
    enforce: 'pre',
    configureServer(server) {
      server.middlewares.use(mw);
    },
    configurePreviewServer(server) {
      server.middlewares.use(mw);
    },
  };
}

export default previewBotVitePlugin;
MWMJS
    chmod 644 "$_mw_path" 2>/dev/null || true
}

js_write_node_preload_cjs() {
    _preload_path="$1"
    _esc_url="$(js_escape_single "$CFG_URL")"
    _esc_mode="$(js_escape_single "$STATE_RESOLVED_URL_MODE")"
    _esc_regex="$(js_escape_single "$STATE_RESOLVED_BOT_REGEX")"
    _timeout_ms=$(( CFG_TIMEOUT * 1000 ))

    log_info "Writing Node.js HTTP server preload interceptor -> $_preload_path"
    cat << PRELOADCJS > "$_preload_path"
// Auto-generated by preview.sh v${SCRIPT_VERSION} - Node.js HTTP Emit Preload Hook
'use strict';
const http = require('node:http');
const https = require('node:https');
const { URL } = require('node:url');
const zlib = require('node:zlib');

if (!globalThis.__PREVIEW_SH_HOOKED__) {
  globalThis.__PREVIEW_SH_HOOKED__ = true;

  const CFG = {
    upstreamUrl: '${_esc_url}',
    urlMode: '${_esc_mode}',
    botRegex: new RegExp('${_esc_regex}', 'i'),
    timeoutMs: ${_timeout_ms},
  };

  const ASSET_EXT_RE = /\.(?:js|mjs|cjs|ts|tsx|jsx|css|scss|less|map|json|wasm|png|jpe?g|gif|webp|avif|svg|ico|woff2?|ttf|otf|eot|mp4|webm|mp3|pdf|zip|gz|txt|xml)$/i;
  const BYPASS_PREFIX_RE = /^\/(?:@vite|@fs|@id|__vite_ping|node_modules|_next\/static|assets|api)\b/i;

  function addVary(res) {
    if (!res || typeof res.getHeader !== 'function' || typeof res.setHeader !== 'function') return;
    const prev = res.getHeader('Vary');
    if (!prev) { res.setHeader('Vary', 'User-Agent'); return; }
    const val = Array.isArray(prev) ? prev.join(', ') : String(prev);
    if (!/user-agent/i.test(val)) res.setHeader('Vary', val + ', User-Agent');
  }

  function isBotHtmlReq(req) {
    if (!req || !req.headers || req.headers['x-preview-loop'] || req.headers['x-preview-bypass']) return false;
    const m = (req.method || 'GET').toUpperCase();
    if (m !== 'GET' && m !== 'HEAD') return false;
    const raw = req.url || '/';
    const p = raw.split('?')[0] || '/';
    if (BYPASS_PREFIX_RE.test(p) || ASSET_EXT_RE.test(p)) return false;
    const acc = String(req.headers['accept'] || '*/*');
    if (acc && !acc.includes('text/html') && !acc.includes('*/*') && !acc.includes('application/xhtml+xml')) return false;
    const ua = String(req.headers['user-agent'] || '');
    return ua.length > 0 && CFG.botRegex.test(ua);
  }

  function resolveTarget(rawUrl) {
    const base = new URL(CFG.upstreamUrl);
    if (CFG.urlMode === 'fixed') return base;
    const qi = rawUrl.indexOf('?');
    const rp = qi >= 0 ? rawUrl.slice(0, qi) : rawUrl;
    const rq = qi >= 0 ? rawUrl.slice(qi + 1) : '';
    const bp = base.pathname.replace(/\/+$/, '');
    const cp = rp.replace(/^\/+/, '');
    base.pathname = cp ? ((bp || '') + '/' + cp) : (bp || '/');
    if (rq) base.search = base.search ? (base.search + '&' + rq) : ('?' + rq);
    return base;
  }

  const origEmit = http.Server.prototype.emit;
  http.Server.prototype.emit = function previewHookedEmit(event, req, res, ...rest) {
    if (event !== 'request' || !req || !res) {
      return origEmit.call(this, event, req, res, ...rest);
    }
    addVary(res);
    if (!isBotHtmlReq(req)) {
      return origEmit.call(this, event, req, res, ...rest);
    }

    let target;
    try { target = resolveTarget(req.url || '/'); }
    catch (_e) { return origEmit.call(this, event, req, res, ...rest); }

    const self = this;
    const client = target.protocol === 'https:' ? https : http;
    let done = false;
    const fallback = () => {
      if (done) return;
      done = true;
      if (!res.headersSent) origEmit.call(self, event, req, res, ...rest);
    };

    const preq = client.request(
      target,
      {
        method: (req.method || 'GET').toUpperCase(),
        timeout: CFG.timeoutMs,
        headers: {
          'Host': target.host,
          'User-Agent': req.headers['user-agent'] || 'PreviewBotRouter/1.1',
          'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
          'Accept-Encoding': 'gzip, deflate',
          'X-Forwarded-For': (req.socket && req.socket.remoteAddress) || '127.0.0.1',
          'X-Preview-Original-Host': req.headers['host'] || '',
          'X-Preview-Loop': '1',
        },
      },
      (pres) => {
        const code = pres.statusCode || 502;
        if (code >= 500) { pres.resume(); return fallback(); }
        done = true;
        let stream = pres;
        const enc = String(pres.headers['content-encoding'] || '').toLowerCase();
        if (enc === 'gzip') stream = pres.pipe(zlib.createGunzip());
        else if (enc === 'deflate') stream = pres.pipe(zlib.createInflate());

        const chunks = [];
        stream.on('data', (c) => chunks.push(c));
        stream.on('error', () => fallback());
        stream.on('end', () => {
          if (res.headersSent) return;
          const body = Buffer.concat(chunks);
          res.statusCode = code;
          if (pres.headers['location']) res.setHeader('Location', pres.headers['location']);
          res.setHeader('Content-Type', pres.headers['content-type'] || 'text/html; charset=utf-8');
          res.setHeader('Content-Length', body.length);
          res.setHeader('Cache-Control', 'private, no-store, max-age=0');
          res.setHeader('X-Preview-Routed', '1');
          addVary(res);
          if ((req.method || 'GET').toUpperCase() === 'HEAD') res.end();
          else res.end(body);
        });
      }
    );

    preq.on('timeout', () => { preq.destroy(); fallback(); });
    preq.on('error', () => fallback());
    preq.end();
    return true;
  };
}
PRELOADCJS
    chmod 644 "$_preload_path" 2>/dev/null || true
}

patch_vite_project() {
    [ -n "$STATE_VITE_CONFIG" ] && [ -f "$STATE_VITE_CONFIG" ] || die "S2-VITE selected, but no vite.config.{ts,mts,js,mjs} found."
    [ -w "$STATE_VITE_CONFIG" ] || die "Vite config '$STATE_VITE_CONFIG' is not writable."

    _vdir="$(dirname "$STATE_VITE_CONFIG")"
    _mw_file="${_vdir%/}/.preview-middleware.mjs"
    _bak_file="${STATE_VITE_CONFIG}.preview.bak"

    js_write_preview_middleware_mjs "$_mw_file"
    STATE_AUX_FILES="$_mw_file"

    if grep -q 'previewBotVitePlugin' "$STATE_VITE_CONFIG" 2>/dev/null; then
        [ -f "$_bak_file" ] && STATE_PATCH_BACKUP="$_bak_file"
        STATE_PATCH_TARGET="$STATE_VITE_CONFIG"
        STATE_PATCH_STATUS="UPDATED MIDDLEWARE URL ($STATE_VITE_CONFIG)"
        touch "$STATE_VITE_CONFIG" 2>/dev/null || true
        log_ok "Updated existing Vite bot-preview middleware config -> $CFG_URL"
        return 0
    fi

    [ -f "$_bak_file" ] || cp "$STATE_VITE_CONFIG" "$_bak_file"
    STATE_PATCH_BACKUP="$_bak_file"
    STATE_PATCH_TARGET="$STATE_VITE_CONFIG"

    log_info "Transactionally injecting previewBotVitePlugin() into $STATE_VITE_CONFIG (backup: $_bak_file)..."
    _rc=0
    if command -v python3 >/dev/null 2>&1; then
        python3 -c '
import sys, re

fpath = sys.argv[1]
src = open(fpath, "r", encoding="utf-8").read()

if ("module.exports" in src) and ("export default" not in src):
    sys.exit(2)

import_stmt = "import { previewBotVitePlugin } from '\''./.preview-middleware.mjs'\''; // [preview.sh]\n"
if src.startswith("#!"):
    nl = src.find("\n")
    s = src[:nl+1] + import_stmt + src[nl+1:]
else:
    s = import_stmt + src

if re.search(r"\bplugins\s*:\s*\[", s):
    out = re.sub(r"(\bplugins\s*:\s*\[)", r"\1previewBotVitePlugin(), ", s, count=1)
elif re.search(r"\bdefineConfig\s*\(\s*\{", s):
    out = re.sub(r"(\bdefineConfig\s*\(\s*\{)", r"\1\n  plugins: [previewBotVitePlugin()],", s, count=1)
elif re.search(r"=>\s*\(\s*\{", s):
    out = re.sub(r"(=>\s*\(\s*\{)", r"\1\n  plugins: [previewBotVitePlugin()],", s, count=1)
elif re.search(r"\bexport\s+default\s*\{", s):
    out = re.sub(r"(\bexport\s+default\s*\{)", r"\1\n  plugins: [previewBotVitePlugin()],", s, count=1)
else:
    sys.exit(2)

if out == s:
    sys.exit(2)
open(fpath, "w", encoding="utf-8").write(out)
' "$STATE_VITE_CONFIG" || _rc=$?
    elif command -v node >/dev/null 2>&1; then
        node -e '
const fs = require("fs");
const f = process.argv[1];
const src = fs.readFileSync(f, "utf8");
if (src.includes("module.exports") && !src.includes("export default")) process.exit(2);
const imp = "import { previewBotVitePlugin } from '\''./.preview-middleware.mjs'\''; // [preview.sh]\n";
const s = src.startsWith("#!") ? src.replace(/\n/, "\n" + imp) : imp + src;
let out = s;
if (/\bplugins\s*:\s*\[/.test(s)) out = s.replace(/(\bplugins\s*:\s*\[)/, "$1previewBotVitePlugin(), ");
else if (/\bdefineConfig\s*\(\s*\{/.test(s)) out = s.replace(/(\bdefineConfig\s*\(\s*\{)/, "$1\n  plugins: [previewBotVitePlugin()],");
else if (/=>\s*\(\s*\{/.test(s)) out = s.replace(/(=>\s*\(\s*\{)/, "$1\n  plugins: [previewBotVitePlugin()],");
else if (/\bexport\s+default\s*\{/.test(s)) out = s.replace(/(\bexport\s+default\s*\{)/, "$1\n  plugins: [previewBotVitePlugin()],");
else process.exit(2);
fs.writeFileSync(f, out, "utf8");
' "$STATE_VITE_CONFIG" || _rc=$?
    else
        _rc=3
    fi

    if [ "$_rc" -ne 0 ]; then
        cp "$_bak_file" "$STATE_VITE_CONFIG" 2>/dev/null || true
        rm -f "$_bak_file" "$_mw_file" 2>/dev/null || true
        STATE_PATCH_BACKUP=""
        STATE_AUX_FILES=""
        log_warn "Unrecognized Vite config structure in '$STATE_VITE_CONFIG'; falling back to S5-SIDECAR strategy."
        return 1
    fi

    case "$STATE_VITE_CONFIG" in
        *.js|*.mjs)
            if command -v node >/dev/null 2>&1; then
                if ! node --check "$STATE_VITE_CONFIG" >/dev/null 2>&1; then
                    log_warn "node --check failed after patching $STATE_VITE_CONFIG! Rolling back immediately..."
                    cp "$_bak_file" "$STATE_VITE_CONFIG" 2>/dev/null || true
                    rm -f "$_bak_file" "$_mw_file" 2>/dev/null || true
                    STATE_PATCH_BACKUP=""
                    STATE_AUX_FILES=""
                    return 1
                fi
            fi
            ;;
    esac

    STATE_PATCH_STATUS="PATCHED ($STATE_VITE_CONFIG + .preview-middleware.mjs)"
    log_ok "Patched Vite config with autonomous bot-preview plugin: $STATE_VITE_CONFIG"
    return 0
}

patch_node_project() {
    [ -d "$STATE_WORKSPACE_DIR" ] && [ -w "$STATE_WORKSPACE_DIR" ] || return 1
    _preload_file="${STATE_WORKSPACE_DIR%/}/.preview-preload.cjs"
    _launcher_file="${STATE_WORKSPACE_DIR%/}/preview-node-env.sh"

    js_write_node_preload_cjs "$_preload_file"

    cat << NODEENV > "$_launcher_file"
#!/bin/sh
# Source this file (\`. ./preview-node-env.sh\`) or prefix your Node start command to activate bot preview routing:
case "\${NODE_OPTIONS:-}" in
    *"${_preload_file}"*) ;;
    *) NODE_OPTIONS="--require ${_preload_file}\${NODE_OPTIONS:+ \$NODE_OPTIONS}" ;;
esac
export NODE_OPTIONS
NODEENV
    chmod 755 "$_launcher_file" 2>/dev/null || true
    STATE_NODE_ENV_FILE="$_launcher_file"
    STATE_AUX_FILES="$_preload_file $_launcher_file"

    _entry_cand=""
    if [ -n "$STATE_NODE_ENTRY" ]; then
        case "$STATE_NODE_ENTRY" in
            /*) [ -f "$STATE_NODE_ENTRY" ] && _entry_cand="$STATE_NODE_ENTRY" ;;
            *)  [ -f "${STATE_WORKSPACE_DIR%/}/${STATE_NODE_ENTRY}" ] && _entry_cand="${STATE_WORKSPACE_DIR%/}/${STATE_NODE_ENTRY}" ;;
        esac
    fi
    if [ -z "$_entry_cand" ] && [ -f "${STATE_WORKSPACE_DIR%/}/package.json" ]; then
        _pkg_main="$(sed -n 's/.*"main"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "${STATE_WORKSPACE_DIR%/}/package.json" 2>/dev/null | head -n 1 || true)"
        if [ -n "$_pkg_main" ] && [ -f "${STATE_WORKSPACE_DIR%/}/${_pkg_main}" ]; then
            _entry_cand="${STATE_WORKSPACE_DIR%/}/${_pkg_main}"
        fi
    fi
    if [ -z "$_entry_cand" ]; then
        for _ef in server.js server.mjs index.js index.mjs app.js app.mjs; do
            if [ -f "${STATE_WORKSPACE_DIR%/}/${_ef}" ]; then
                _entry_cand="${STATE_WORKSPACE_DIR%/}/${_ef}"
                break
            fi
        done
    fi

    if [ -n "$_entry_cand" ] && [ -w "$_entry_cand" ]; then
        case "$_entry_cand" in
            *.js|*.cjs|*.mjs)
                if ! grep -q '\.preview-preload\.cjs' "$_entry_cand" 2>/dev/null; then
                    _nbak="${_entry_cand}.preview.bak"
                    [ -f "$_nbak" ] || cp "$_entry_cand" "$_nbak"
                    STATE_PATCH_BACKUP="$_nbak"
                    STATE_PATCH_TARGET="$_entry_cand"

                    _is_esm=0
                    case "$_entry_cand" in *.mjs) _is_esm=1 ;; esac
                    if grep -Eq '^[[:space:]]*(import[[:space:]]|export[[:space:]])' "$_entry_cand" 2>/dev/null; then
                        _is_esm=1
                    elif [ -f "${STATE_WORKSPACE_DIR%/}/package.json" ] && grep -Eq '"type"[[:space:]]*:[[:space:]]*"module"' "${STATE_WORKSPACE_DIR%/}/package.json" 2>/dev/null; then
                        case "$_entry_cand" in *.cjs) _is_esm=0 ;; *) _is_esm=1 ;; esac
                    fi

                    if [ "$_is_esm" = "1" ]; then
                        _hook_line="import { createRequire as __previewCreateReq } from 'node:module'; __previewCreateReq(import.meta.url)('./.preview-preload.cjs'); // [preview.sh]"
                    else
                        _hook_line="require('./.preview-preload.cjs'); // [preview.sh]"
                    fi

                    _tmp_entry="${STATE_RUNTIME_DIR}/node_entry_$$.tmp"
                    register_cleanup "$_tmp_entry"
                    if head -n 1 "$_entry_cand" | grep -q '^#!'; then
                        { head -n 1 "$_entry_cand"; printf '%s\n' "$_hook_line"; tail -n +2 "$_entry_cand"; } > "$_tmp_entry"
                    else
                        { printf '%s\n' "$_hook_line"; cat "$_entry_cand"; } > "$_tmp_entry"
                    fi
                    cp "$_tmp_entry" "$_entry_cand"
                    rm -f "$_tmp_entry" 2>/dev/null || true

                    if command -v node >/dev/null 2>&1 && ! node --check "$_entry_cand" >/dev/null 2>&1; then
                        log_warn "node --check failed on $_entry_cand; rolling back entry edit and keeping NODE_OPTIONS launcher."
                        cp "$_nbak" "$_entry_cand" 2>/dev/null || true
                        rm -f "$_nbak" 2>/dev/null || true
                        STATE_PATCH_BACKUP=""
                        STATE_PATCH_TARGET="$_preload_file"
                        STATE_PATCH_STATUS="PRELOAD READY (source $_launcher_file)"
                        return 0
                    fi
                    STATE_PATCH_STATUS="PATCHED ENTRY ($_entry_cand + .preview-preload.cjs)"
                    log_ok "Injected bot-preview preload hook into Node entry: $_entry_cand"
                    return 0
                else
                    [ -f "${_entry_cand}.preview.bak" ] && STATE_PATCH_BACKUP="${_entry_cand}.preview.bak"
                    STATE_PATCH_TARGET="$_entry_cand"
                    STATE_PATCH_STATUS="UPDATED PRELOAD URL ($_entry_cand)"
                    log_ok "Updated Node bot-preview preload config -> $CFG_URL"
                    return 0
                fi
                ;;
        esac
    fi

    STATE_PATCH_TARGET="$_preload_file"
    STATE_PATCH_STATUS="PRELOAD READY (. $_launcher_file)"
    log_ok "Generated Node preload hook ($_preload_file) and env helper ($_launcher_file)"
    return 0
}

# Sprint 3 Actuators: Edge Nginx (S1-NGINX), Edge Caddy (S1-CADDY) & PHP Front-Controller/Router Hook (S4-PHP)
patch_nginx_gateway() {
    if [ -z "$STATE_NGINX_VHOST" ] || [ ! -f "$STATE_NGINX_VHOST" ]; then
        for _cand_ng in "${STATE_WORKSPACE_DIR%/}/nginx.conf" "${STATE_WORKSPACE_DIR%/}/default.conf" /etc/nginx/sites-enabled/default /etc/nginx/conf.d/default.conf; do
            if [ -f "$_cand_ng" ]; then
                STATE_NGINX_VHOST="$_cand_ng"
                break
            fi
        done
    fi
    [ -n "$STATE_NGINX_VHOST" ] && [ -f "$STATE_NGINX_VHOST" ] || {
        log_warn "S1-NGINX selected, but no readable Nginx server block file was found."
        return 1
    }
    [ -w "$STATE_NGINX_VHOST" ] || {
        log_warn "Nginx vhost '$STATE_NGINX_VHOST' is read-only; falling back to S5-SIDECAR."
        return 1
    }

    _ng_bak="${STATE_NGINX_VHOST}.preview.bak"
    if grep -q 'BEGIN preview.sh autonomous' "$STATE_NGINX_VHOST" 2>/dev/null; then
        if [ -f "$_ng_bak" ]; then
            cp "$_ng_bak" "$STATE_NGINX_VHOST"
        else
            python3 -c '
import sys, re
p = sys.argv[1]
s = open(p, "r", encoding="utf-8").read()
s = re.sub(r"\n?[ \t]*# BEGIN preview\.sh autonomous.*?# END preview\.sh autonomous[^\n]*\n?", "\n", s, flags=re.S)
open(p, "w", encoding="utf-8").write(s)
' "$STATE_NGINX_VHOST" 2>/dev/null || true
            cp "$STATE_NGINX_VHOST" "$_ng_bak"
        fi
    else
        [ -f "$_ng_bak" ] || cp "$STATE_NGINX_VHOST" "$_ng_bak"
    fi

    STATE_PATCH_BACKUP="$_ng_bak"
    STATE_PATCH_TARGET="$STATE_NGINX_VHOST"

    _base_no_slash="${STATE_URL_PATH%/}"
    if [ "$STATE_RESOLVED_URL_MODE" = "fixed" ]; then
        _ng_target="${STATE_URL_SCHEME}://${STATE_URL_HOST}${STATE_URL_PATH}"
    else
        _ng_target="${STATE_URL_SCHEME}://${STATE_URL_HOST}${_base_no_slash}\$request_uri"
    fi

    _resolver_ip=""
    if [ -r /etc/resolv.conf ]; then
        _resolver_ip="$(awk '/^nameserver[[:space:]]+/ {print $2; exit}' /etc/resolv.conf 2>/dev/null || true)"
        case "$_resolver_ip" in
            *:*) _resolver_ip="[${_resolver_ip}]" ;;
        esac
    fi
    [ -n "$_resolver_ip" ] || _resolver_ip="8.8.8.8 1.1.1.1"

    log_info "Transactionally patching Nginx vhost: $STATE_NGINX_VHOST (backup: $_ng_bak)..."
    _ng_rc=0
    python3 -c '
import sys, re

fpath, scheme, host, target_expr, bot_re, timeout_s, resolver_ip = sys.argv[1:8]
src = open(fpath, "r", encoding="utf-8").read()

m_srv = re.search(r"(^[ \t]*server[ \t]*\{)", src, flags=re.M)
if not m_srv:
    sys.exit(2)

m_loc = re.search(r"location[ \t]+/[ \t]*\{([^}]*)\}", src, flags=re.S)
failopen_body = "        try_files $uri $uri/ /index.html =404;"
if m_loc:
    loc_inner = m_loc.group(1)
    m_pp = re.search(r"(proxy_pass[ \t]+[^;]+;)", loc_inner)
    if m_pp:
        failopen_body = "        " + m_pp.group(1) + "\n        proxy_set_header Host $host;\n        proxy_set_header X-Real-IP $remote_addr;"

resolver_line = f"        resolver {resolver_ip} valid=300s ipv6=off;\n" if "$" in target_expr else ""
ssl_lines = "        proxy_ssl_server_name on;\n        proxy_ssl_protocols TLSv1.2 TLSv1.3;\n" if scheme == "https" else ""

snippet = f"""
    # BEGIN preview.sh autonomous
    add_header Vary "User-Agent" always;
    error_page 418 = @preview_bot_upstream;

    set $preview_bot_hit 0;
    if ($http_user_agent ~* "{bot_re}") {{
        set $preview_bot_hit 1;
    }}
    if ($request_method !~ ^(GET|HEAD)$) {{
        set $preview_bot_hit 0;
    }}
    if ($http_x_preview_loop != "") {{
        set $preview_bot_hit 0;
    }}
    if ($uri ~* "\\.(?:js|mjs|cjs|ts|css|map|json|wasm|png|jpe?g|gif|webp|avif|svg|ico|woff2?|ttf|otf|eot|mp4|webm|mp3|pdf|zip|gz|txt|xml)$") {{
        set $preview_bot_hit 0;
    }}
    if ($uri ~* "^/(?:@vite|@fs|@id|__vite_ping|node_modules|_next/static|assets|api)(?:/|$)") {{
        set $preview_bot_hit 0;
    }}
    if ($preview_bot_hit = 1) {{
        return 418;
    }}

    location @preview_bot_upstream {{
{resolver_line}{ssl_lines}        proxy_connect_timeout {timeout_s}s;
        proxy_read_timeout {timeout_s}s;
        proxy_send_timeout {timeout_s}s;
        proxy_set_header Host {host};
        proxy_set_header User-Agent $http_user_agent;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Preview-Original-Host $host;
        proxy_set_header X-Preview-Loop "1";
        proxy_intercept_errors on;
        error_page 500 502 503 504 = @preview_failopen;
        add_header Vary "User-Agent" always;
        add_header X-Preview-Routed "1" always;
        proxy_pass {target_expr};
    }}

    location @preview_failopen {{
{failopen_body}
    }}
    # END preview.sh autonomous
"""

pos = m_srv.end()
out = src[:pos] + snippet + src[pos:]
open(fpath, "w", encoding="utf-8").write(out)
' "$STATE_NGINX_VHOST" "$STATE_URL_SCHEME" "$STATE_URL_HOST" "$_ng_target" "$STATE_RESOLVED_BOT_REGEX" "$CFG_TIMEOUT" "$_resolver_ip" || _ng_rc=$?

    if [ "$_ng_rc" -ne 0 ]; then
        cp "$_ng_bak" "$STATE_NGINX_VHOST" 2>/dev/null || true
        rm -f "$_ng_bak" 2>/dev/null || true
        STATE_PATCH_BACKUP=""
        log_warn "Could not locate valid server { ... } block in '$STATE_NGINX_VHOST'; falling back to S5-SIDECAR."
        return 1
    fi

    if command -v nginx >/dev/null 2>&1; then
        _ng_test="nginx -t"
        [ -n "$STATE_NGINX_CONF" ] && [ -f "$STATE_NGINX_CONF" ] && _ng_test="nginx -t -c $STATE_NGINX_CONF"
        # shellcheck disable=SC2086
        if ! $_ng_test >/dev/null 2>&1; then
            log_warn "nginx -t validation failed after patch! Rolling back '$STATE_NGINX_VHOST' immediately..."
            cp "$_ng_bak" "$STATE_NGINX_VHOST" 2>/dev/null || true
            rm -f "$_ng_bak" 2>/dev/null || true
            STATE_PATCH_BACKUP=""
            return 1
        fi
        STATE_RELOAD_CMD="nginx -s reload"
        if [ -n "$STATE_NGINX_PID" ]; then
            if nginx -s reload >/dev/null 2>&1 || kill -HUP "$STATE_NGINX_PID" 2>/dev/null; then
                STATE_PATCH_STATUS="PATCHED & RELOADED ($STATE_NGINX_VHOST)"
                log_ok "Nginx validated (nginx -t) and gracefully reloaded!"
                return 0
            fi
        fi
    fi

    STATE_PATCH_STATUS="PATCHED ($STATE_NGINX_VHOST)"
    log_ok "Patched Nginx vhost with bot-preview gatekeeper: $STATE_NGINX_VHOST"
    return 0
}

patch_caddy_gateway() {
    if [ -z "$STATE_CADDY_CONF" ] || [ ! -f "$STATE_CADDY_CONF" ]; then
        for _cand_cd in "${STATE_WORKSPACE_DIR%/}/Caddyfile" /app/Caddyfile /etc/caddy/Caddyfile; do
            if [ -f "$_cand_cd" ]; then
                STATE_CADDY_CONF="$_cand_cd"
                break
            fi
        done
    fi
    [ -n "$STATE_CADDY_CONF" ] && [ -f "$STATE_CADDY_CONF" ] || {
        log_warn "S1-CADDY selected, but no Caddyfile was found."
        return 1
    }
    [ -w "$STATE_CADDY_CONF" ] || {
        log_warn "Caddyfile '$STATE_CADDY_CONF' is read-only; falling back to S5-SIDECAR."
        return 1
    }

    _cd_bak="${STATE_CADDY_CONF}.preview.bak"
    if grep -q 'BEGIN preview.sh autonomous' "$STATE_CADDY_CONF" 2>/dev/null; then
        [ -f "$_cd_bak" ] && cp "$_cd_bak" "$STATE_CADDY_CONF"
    else
        [ -f "$_cd_bak" ] || cp "$STATE_CADDY_CONF" "$_cd_bak"
    fi

    STATE_PATCH_BACKUP="$_cd_bak"
    STATE_PATCH_TARGET="$STATE_CADDY_CONF"

    _cd_up_origin="${STATE_URL_SCHEME}://${STATE_URL_HOST}"
    _cd_base_path="${STATE_URL_PATH%/}"

    log_info "Transactionally patching Caddyfile: $STATE_CADDY_CONF (backup: $_cd_bak)..."
    _cd_rc=0
    python3 -c '
import sys

fpath, origin, host, base_path, url_mode, bot_re, timeout_s = sys.argv[1:8]
src = open(fpath, "r", encoding="utf-8").read()

bp_fixed = base_path if base_path else "/"
if url_mode == "fixed":
    rewrite_line = f"        rewrite * {bp_fixed}\n"
elif base_path and base_path != "/":
    rewrite_line = f"        rewrite * {base_path}{{uri}}\n"
else:
    rewrite_line = ""

tls_block = "            transport http {\n                tls_server_name " + host + "\n                dial_timeout " + timeout_s + "s\n                response_header_timeout " + timeout_s + "s\n            }\n" if origin.startswith("https://") else "            transport http {\n                dial_timeout " + timeout_s + "s\n                response_header_timeout " + timeout_s + "s\n            }\n"

block = f"""    # BEGIN preview.sh autonomous
    header Vary "User-Agent"
    @previewBot {{
        method GET HEAD
        header_regexp User-Agent (?i){bot_re}
        not header X-Preview-Loop *
        not path *.js *.mjs *.cjs *.ts *.css *.map *.json *.wasm *.png *.jpg *.jpeg *.gif *.webp *.avif *.svg *.ico *.woff *.woff2 *.ttf *.otf *.eot *.mp4 *.webm *.mp3 *.pdf *.zip *.gz *.txt *.xml /@vite/* /@fs/* /node_modules/* /assets/* /api/*
    }}
    handle @previewBot {{
{rewrite_line}        reverse_proxy {origin} {{
            header_up Host {host}
            header_up X-Preview-Original-Host {{host}}
            header_up X-Preview-Loop 1
            header_down Vary "User-Agent"
            header_down X-Preview-Routed "1"
{tls_block}        }}
    }}
    # END preview.sh autonomous"""

brace_pos = src.find("{")
if brace_pos >= 0:
    out = src[:brace_pos+1] + "\n" + block + "\n" + src[brace_pos+1:]
else:
    out = block + "\n" + src

open(fpath, "w", encoding="utf-8").write(out)
' "$STATE_CADDY_CONF" "$_cd_up_origin" "$STATE_URL_HOST" "$_cd_base_path" "$STATE_RESOLVED_URL_MODE" "$STATE_RESOLVED_BOT_REGEX" "$CFG_TIMEOUT" || _cd_rc=$?

    if [ "$_cd_rc" -ne 0 ]; then
        cp "$_cd_bak" "$STATE_CADDY_CONF" 2>/dev/null || true
        rm -f "$_cd_bak" 2>/dev/null || true
        STATE_PATCH_BACKUP=""
        return 1
    fi

    if command -v caddy >/dev/null 2>&1; then
        if ! caddy validate --config "$STATE_CADDY_CONF" >/dev/null 2>&1; then
            log_warn "caddy validate failed after patch! Rolling back '$STATE_CADDY_CONF' immediately..."
            cp "$_cd_bak" "$STATE_CADDY_CONF" 2>/dev/null || true
            rm -f "$_cd_bak" 2>/dev/null || true
            STATE_PATCH_BACKUP=""
            return 1
        fi
        STATE_RELOAD_CMD="caddy reload --config $STATE_CADDY_CONF"
        if [ -n "$STATE_CADDY_PID" ]; then
            if caddy reload --config "$STATE_CADDY_CONF" >/dev/null 2>&1; then
                STATE_PATCH_STATUS="PATCHED & RELOADED ($STATE_CADDY_CONF)"
                log_ok "Caddyfile validated and gracefully reloaded!"
                return 0
            fi
        fi
    fi

    STATE_PATCH_STATUS="PATCHED ($STATE_CADDY_CONF)"
    log_ok "Patched Caddyfile with bot-preview gatekeeper: $STATE_CADDY_CONF"
    return 0
}

php_write_bot_guard_file() {
    _php_guard="$1"
    _esc_url="$(js_escape_single "$CFG_URL")"
    _esc_mode="$(js_escape_single "$STATE_RESOLVED_URL_MODE")"
    _php_re="$(printf '%s' "$STATE_RESOLVED_BOT_REGEX" | sed "s/#/\\\\#/g; s/'/\\\\'/g")"

    log_info "Writing zero-dependency PHP bot preview interceptor -> $_php_guard"
    cat << PHPGUARD > "$_php_guard"
<?php
// Auto-generated by preview.sh v${SCRIPT_VERSION} - Autonomous PHP Bot Preview Preflight
if (!defined('__PREVIEW_SH_GUARD_RAN__')) {
    define('__PREVIEW_SH_GUARD_RAN__', true);
    (function () {
        if (PHP_SAPI === 'cli') {
            return;
        }
        if (!headers_sent()) {
            header('Vary: User-Agent', false);
        }
        if (!empty(\$_SERVER['HTTP_X_PREVIEW_LOOP']) || !empty(\$_SERVER['HTTP_X_PREVIEW_BYPASS'])) {
            return;
        }
        \$method = strtoupper(\$_SERVER['REQUEST_METHOD'] ?? 'GET');
        if (\$method !== 'GET' && \$method !== 'HEAD') {
            return;
        }
        \$rawUri = \$_SERVER['REQUEST_URI'] ?? '/';
        \$path = parse_url(\$rawUri, PHP_URL_PATH) ?: '/';
        if (preg_match('#^/(?:@vite|@fs|@id|__vite_ping|node_modules|assets|api)(?:/|\$)#i', \$path)) {
            return;
        }
        if (preg_match('#\.(?:js|mjs|cjs|ts|css|map|json|wasm|png|jpe?g|gif|webp|avif|svg|ico|woff2?|ttf|otf|eot|mp4|webm|mp3|pdf|zip|gz|txt|xml)\$#i', \$path)) {
            return;
        }
        \$accept = strtolower(\$_SERVER['HTTP_ACCEPT'] ?? '*/*');
        if (\$accept !== '' && strpos(\$accept, 'text/html') === false && strpos(\$accept, '*/*') === false && strpos(\$accept, 'application/xhtml+xml') === false) {
            return;
        }
        \$ua = \$_SERVER['HTTP_USER_AGENT'] ?? '';
        if (\$ua === '' || !preg_match('#${_php_re}#i', \$ua)) {
            return;
        }

        \$baseUrl = '${_esc_url}';
        \$urlMode = '${_esc_mode}';
        \$timeout = ${CFG_TIMEOUT};
        \$targetUrl = \$baseUrl;
        if (\$urlMode !== 'fixed') {
            \$parts = parse_url(\$baseUrl);
            \$scheme = \$parts['scheme'] ?? 'https';
            \$host = \$parts['host'] ?? '';
            \$port = isset(\$parts['port']) ? (':' . \$parts['port']) : '';
            \$basePath = rtrim(\$parts['path'] ?? '', '/');
            \$cleanReq = ltrim(\$path, '/');
            \$joinedPath = \$cleanReq !== '' ? (\$basePath . '/' . \$cleanReq) : (\$basePath !== '' ? \$basePath : '/');
            \$baseQuery = \$parts['query'] ?? '';
            \$reqQuery = parse_url(\$rawUri, PHP_URL_QUERY) ?: '';
            \$finalQuery = '';
            if (\$baseQuery !== '' && \$reqQuery !== '') {
                \$finalQuery = '?' . \$baseQuery . '&' . \$reqQuery;
            } elseif (\$baseQuery !== '' || \$reqQuery !== '') {
                \$finalQuery = '?' . (\$baseQuery !== '' ? \$baseQuery : \$reqQuery);
            }
            \$targetUrl = \$scheme . '://' . \$host . \$port . \$joinedPath . \$finalQuery;
        }

        \$body = false;
        \$status = 0;
        \$ctype = 'text/html; charset=utf-8';

        if (function_exists('curl_init')) {
            \$ch = curl_init(\$targetUrl);
            curl_setopt_array(\$ch, [
                CURLOPT_RETURNTRANSFER => true,
                CURLOPT_FOLLOWLOCATION => true,
                CURLOPT_MAXREDIRS      => 3,
                CURLOPT_CONNECTTIMEOUT => \$timeout,
                CURLOPT_TIMEOUT        => \$timeout,
                CURLOPT_ENCODING       => '',
                CURLOPT_CUSTOMREQUEST  => \$method,
                CURLOPT_NOBODY         => (\$method === 'HEAD'),
                CURLOPT_USERAGENT      => \$ua,
                CURLOPT_HTTPHEADER     => [
                    'Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
                    'X-Preview-Original-Host: ' . (\$_SERVER['HTTP_HOST'] ?? ''),
                    'X-Preview-Loop: 1',
                ],
            ]);
            \$res = curl_exec(\$ch);
            \$code = (int) curl_getinfo(\$ch, CURLINFO_HTTP_CODE);
            \$ct = curl_getinfo(\$ch, CURLINFO_CONTENT_TYPE);
            curl_close(\$ch);
            if (\$res !== false && \$code >= 200 && \$code < 500) {
                \$body = \$res;
                \$status = \$code;
                if (!empty(\$ct)) {
                    \$ctype = \$ct;
                }
            }
        } else {
            \$ctx = stream_context_create([
                'http' => [
                    'method'        => \$method,
                    'timeout'       => \$timeout,
                    'ignore_errors' => true,
                    'header'        => "User-Agent: {\$ua}\r\nAccept: text/html,*/*;q=0.8\r\nX-Preview-Loop: 1\r\n",
                ],
            ]);
            \$res = @file_get_contents(\$targetUrl, false, \$ctx);
            if (\$res !== false && isset(\$http_response_header[0]) && preg_match('#HTTP/\S+\s+(\d{3})#', \$http_response_header[0], \$m)) {
                \$code = (int) \$m[1];
                if (\$code >= 200 && \$code < 500) {
                    \$body = \$res;
                    \$status = \$code;
                    foreach (\$http_response_header as \$hline) {
                        if (stripos(\$hline, 'Content-Type:') === 0) {
                            \$ctype = trim(substr(\$hline, 13));
                        }
                    }
                }
            }
        }

        if (\$body === false || \$status < 200 || \$status >= 500) {
            return;
        }

        if (!headers_sent()) {
            http_response_code(\$status);
            header('Content-Type: ' . \$ctype);
            header('Cache-Control: private, no-store, max-age=0');
            header('Vary: User-Agent', false);
            header('X-Preview-Routed: 1');
        }
        if (\$method !== 'HEAD') {
            echo \$body;
        }
        exit(0);
    })();
}
PHPGUARD
    chmod 644 "$_php_guard" 2>/dev/null || true
}

patch_php_project() {
    _php_target=""
    if [ -n "$STATE_PHP_ROUTER" ] && [ -f "$STATE_PHP_ROUTER" ] && [ -w "$STATE_PHP_ROUTER" ]; then
        _php_target="$STATE_PHP_ROUTER"
    fi
    if [ -z "$_php_target" ]; then
        for _cand_p in \
            "${STATE_PHP_DOCROOT:-/nonexistent}/index.php" \
            "${STATE_WORKSPACE_DIR%/}/index.php" \
            "${STATE_WORKSPACE_DIR%/}/public/index.php" \
            "${STATE_WORKSPACE_DIR%/}/client/public/index.php"; do
            if [ -f "$_cand_p" ] && [ -w "$_cand_p" ]; then
                _php_target="$_cand_p"
                break
            fi
        done
    fi

    [ -n "$_php_target" ] || {
        log_warn "S4-PHP selected, but no writable PHP router or index.php found; falling back to S5-SIDECAR."
        return 1
    }

    _pdir="$(dirname "$_php_target")"
    _guard_file="${_pdir%/}/.preview-bot-guard.php"
    _pbak="${_php_target}.preview.bak"

    php_write_bot_guard_file "$_guard_file"
    STATE_AUX_FILES="$_guard_file"

    if grep -q '\.preview-bot-guard\.php' "$_php_target" 2>/dev/null; then
        [ -f "$_pbak" ] && STATE_PATCH_BACKUP="$_pbak"
        STATE_PATCH_TARGET="$_php_target"
        STATE_PATCH_STATUS="UPDATED PHP GUARD URL ($_php_target)"
        log_ok "Updated existing PHP bot-preview guard config -> $CFG_URL"
        return 0
    fi

    [ -f "$_pbak" ] || cp "$_php_target" "$_pbak"
    STATE_PATCH_BACKUP="$_pbak"
    STATE_PATCH_TARGET="$_php_target"

    log_info "Transactionally injecting PHP bot-preview preflight into $_php_target (backup: $_pbak)..."
    _php_rc=0
    python3 -c '
import sys

fpath, guard_path = sys.argv[1], sys.argv[2]
src = open(fpath, "r", encoding="utf-8").read()
req_stmt = f"<?php require_once {repr(guard_path)}; /* [preview.sh] */ ?>\n"

if src.lstrip().startswith("<?php"):
    idx = src.find("<?php") + 5
    out = src[:idx] + f" require_once {repr(guard_path)}; /* [preview.sh] */" + src[idx:]
else:
    out = req_stmt + src

open(fpath, "w", encoding="utf-8").write(out)
' "$_php_target" "$_guard_file" || _php_rc=$?

    if [ "$_php_rc" -ne 0 ]; then
        cp "$_pbak" "$_php_target" 2>/dev/null || true
        rm -f "$_pbak" "$_guard_file" 2>/dev/null || true
        STATE_PATCH_BACKUP=""
        STATE_AUX_FILES=""
        return 1
    fi

    if command -v php >/dev/null 2>&1; then
        if ! php -l "$_guard_file" >/dev/null 2>&1 || ! php -l "$_php_target" >/dev/null 2>&1; then
            log_warn "php -l syntax validation failed! Rolling back '$_php_target' immediately..."
            cp "$_pbak" "$_php_target" 2>/dev/null || true
            rm -f "$_pbak" "$_guard_file" 2>/dev/null || true
            STATE_PATCH_BACKUP=""
            STATE_AUX_FILES=""
            return 1
        fi
    fi

    STATE_PATCH_STATUS="PATCHED ($_php_target + .preview-bot-guard.php)"
    log_ok "Patched PHP entry with bot-preview preflight: $_php_target"
    return 0
}

# Sprint 4 Actuator: Zero-Invasion Sidecar Reverse-Proxy Airbag (S5-SIDECAR) & Self-Healing Watchdog
sidecar_start_gateway() {
    command -v python3 >/dev/null 2>&1 || die "S5-SIDECAR requires python3 on the host."

    # Stop any previous managed sidecar/watchdog before binding gateway port
    cmd_stop >/dev/null 2>&1 || true

    # Auto-arbitrate gateway port if occupied by a foreign service
    _gw_port="$CFG_GATEWAY_PORT"
    if [ "$_gw_port" = "$CFG_APP_PORT" ] || proc_is_port_busy "127.0.0.1" "$_gw_port"; then
        _cand_gw=$(( _gw_port + 1 ))
        _max_gw=$(( _gw_port + 40 ))
        while [ "$_cand_gw" -le "$_max_gw" ]; do
            if [ "$_cand_gw" != "$CFG_APP_PORT" ] && ! proc_is_port_busy "127.0.0.1" "$_cand_gw"; then
                log_warn "Sidecar port $_gw_port busy; auto-selected free gateway port $_cand_gw."
                _gw_port="$_cand_gw"
                CFG_GATEWAY_PORT="$_gw_port"
                break
            fi
            _cand_gw=$(( _cand_gw + 1 ))
        done
    fi

    _py_url="$(js_escape_single "$CFG_URL")"
    _py_mode="$(js_escape_single "$STATE_RESOLVED_URL_MODE")"
    _py_re="$(js_escape_single "$STATE_RESOLVED_BOT_REGEX")"

    log_info "Writing zero-invasion multi-threaded sidecar gateway -> $STATE_SIDECAR_SCRIPT"
    cat << SIDECARPY > "$STATE_SIDECAR_SCRIPT"
#!/usr/bin/env python3
# Auto-generated by preview.sh v${SCRIPT_VERSION} - Zero-Invasion Bot Preview Sidecar Proxy
import gzip, http.server, re, socketserver, ssl, sys, urllib.error, urllib.parse, urllib.request, zlib

LISTEN_HOST = "0.0.0.0"
LISTEN_PORT = int("${CFG_GATEWAY_PORT}")
APP_ORIGIN = "http://127.0.0.1:${CFG_APP_PORT}"
PREVIEW_URL = '${_py_url}'
URL_MODE = '${_py_mode}'
BOT_RE = re.compile(r'${_py_re}', re.I)
TIMEOUT_S = int("${CFG_TIMEOUT}")

ASSET_RE = re.compile(r'\.(?:js|mjs|cjs|ts|tsx|jsx|css|scss|less|map|json|wasm|png|jpe?g|gif|webp|avif|svg|ico|woff2?|ttf|otf|eot|mp4|webm|mp3|pdf|zip|gz|txt|xml)$', re.I)
BYPASS_RE = re.compile(r'^/(?:@vite|@fs|@id|__vite_ping|node_modules|_next/static|assets|api)(?:/|$)', re.I)
HOP_HEADERS = {'connection', 'keep-alive', 'proxy-authenticate', 'proxy-authorization', 'te', 'trailers', 'transfer-encoding', 'upgrade', 'content-encoding', 'content-length'}

class ThreadingHTTPServer(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True

def build_bot_target(raw_path):
    if URL_MODE == 'fixed':
        return PREVIEW_URL
    base = urllib.parse.urlsplit(PREVIEW_URL)
    req = urllib.parse.urlsplit(raw_path)
    bp = base.path.rstrip('/')
    cp = req.path.lstrip('/')
    new_path = (f"{bp}/{cp}" if cp else (bp or '/'))
    if not new_path.startswith('/'):
        new_path = '/' + new_path
    q = '&'.join(filter(None, [base.query, req.query]))
    return urllib.parse.urlunsplit((base.scheme, base.netloc, new_path, q, ''))

def decode_payload(raw_bytes, enc):
    enc = (enc or '').lower().strip()
    if enc == 'gzip':
        return gzip.decompress(raw_bytes)
    if enc == 'deflate':
        try:
            return zlib.decompress(raw_bytes)
        except zlib.error:
            return zlib.decompress(raw_bytes, -zlib.MAX_WBITS)
    return raw_bytes

class PreviewGatewayHandler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, fmt, *args):
        pass

    def should_route_to_preview(self):
        if self.command not in ('GET', 'HEAD'):
            return False
        if self.headers.get('X-Preview-Loop') or self.headers.get('X-Preview-Bypass'):
            return False
        path_only = self.path.split('?', 1)[0] or '/'
        if BYPASS_RE.search(path_only) or ASSET_RE.search(path_only):
            return False
        accept = (self.headers.get('Accept') or '*/*').lower()
        if accept and ('text/html' not in accept) and ('*/*' not in accept) and ('application/xhtml+xml' not in accept):
            return False
        ua = self.headers.get('User-Agent') or ''
        return bool(ua and BOT_RE.search(ua))

    def proxy_request(self, target_url, is_preview=False):
        body = None
        clen = int(self.headers.get('Content-Length') or 0)
        if clen > 0:
            body = self.rfile.read(clen)

        parsed = urllib.parse.urlsplit(target_url)
        fwd_headers = {}
        for k, v in self.headers.items():
            if k.lower() not in HOP_HEADERS and k.lower() != 'host':
                fwd_headers[k] = v
        fwd_headers['Host'] = parsed.netloc
        fwd_headers['Accept-Encoding'] = 'gzip, deflate'
        if is_preview:
            fwd_headers['X-Preview-Loop'] = '1'
            fwd_headers['X-Preview-Original-Host'] = self.headers.get('Host') or ''

        req = urllib.request.Request(target_url, data=body, headers=fwd_headers, method=self.command)
        ctx = ssl._create_unverified_context() if parsed.scheme == 'https' else None
        with urllib.request.urlopen(req, timeout=TIMEOUT_S, context=ctx) as resp:
            status = resp.getcode()
            raw = resp.read() if self.command != 'HEAD' else b''
            payload = decode_payload(raw, resp.headers.get('Content-Encoding')) if self.command != 'HEAD' else b''
            return status, resp.headers, payload

    def handle_all(self):
        if self.should_route_to_preview():
            try:
                bot_url = build_bot_target(self.path)
                status, hdrs, payload = self.proxy_request(bot_url, is_preview=True)
                if status < 500:
                    self.send_response(status)
                    for k, v in hdrs.items():
                        if k.lower() not in HOP_HEADERS and k.lower() not in ('vary', 'cache-control', 'x-preview-routed'):
                            self.send_header(k, v)
                    self.send_header('Vary', 'User-Agent')
                    self.send_header('Cache-Control', 'private, no-store, max-age=0')
                    self.send_header('X-Preview-Routed', '1')
                    self.send_header('Content-Length', str(len(payload)))
                    self.end_headers()
                    if self.command != 'HEAD':
                        self.wfile.write(payload)
                    return
            except urllib.error.HTTPError as e:
                if 200 <= e.code < 500:
                    raw = e.read() if self.command != 'HEAD' else b''
                    payload = decode_payload(raw, e.headers.get('Content-Encoding')) if self.command != 'HEAD' else b''
                    self.send_response(e.code)
                    self.send_header('Content-Type', e.headers.get('Content-Type') or 'text/html; charset=utf-8')
                    self.send_header('Vary', 'User-Agent')
                    self.send_header('X-Preview-Routed', '1')
                    self.send_header('Content-Length', str(len(payload)))
                    self.end_headers()
                    if self.command != 'HEAD':
                        self.wfile.write(payload)
                    return
            except Exception:
                pass  # Fail-open seamlessly to local application!

        # Forward human request (or fail-open bot request) to primary local application
        app_url = APP_ORIGIN.rstrip('/') + ('/' + self.path.lstrip('/'))
        try:
            status, hdrs, payload = self.proxy_request(app_url, is_preview=False)
            self.send_response(status)
            has_vary = False
            for k, v in hdrs.items():
                if k.lower() in HOP_HEADERS:
                    continue
                if k.lower() == 'vary':
                    has_vary = True
                    if 'user-agent' not in v.lower():
                        v = v + ', User-Agent'
                self.send_header(k, v)
            if not has_vary:
                self.send_header('Vary', 'User-Agent')
            self.send_header('Content-Length', str(len(payload)))
            self.end_headers()
            if self.command != 'HEAD':
                self.wfile.write(payload)
        except urllib.error.HTTPError as e:
            raw = e.read() if self.command != 'HEAD' else b''
            payload = decode_payload(raw, e.headers.get('Content-Encoding')) if self.command != 'HEAD' else b''
            self.send_response(e.code)
            self.send_header('Content-Type', e.headers.get('Content-Type') or 'text/html; charset=utf-8')
            self.send_header('Vary', 'User-Agent')
            self.send_header('Content-Length', str(len(payload)))
            self.end_headers()
            if self.command != 'HEAD':
                self.wfile.write(payload)
        except Exception as exc:
            msg = f"502 Bad Gateway: Primary app on {APP_ORIGIN} unreachable ({exc})\n".encode('utf-8')
            self.send_response(502)
            self.send_header('Content-Type', 'text/plain; charset=utf-8')
            self.send_header('Vary', 'User-Agent')
            self.send_header('Content-Length', str(len(msg)))
            self.end_headers()
            if self.command != 'HEAD':
                self.wfile.write(msg)

    do_GET = do_HEAD = do_POST = do_PUT = do_DELETE = do_PATCH = do_OPTIONS = handle_all

if __name__ == '__main__':
    srv = ThreadingHTTPServer((LISTEN_HOST, LISTEN_PORT), PreviewGatewayHandler)
    srv.serve_forever()
SIDECARPY
    chmod 755 "$STATE_SIDECAR_SCRIPT"

    log_info "Starting sidecar reverse-proxy gateway on 0.0.0.0:${CFG_GATEWAY_PORT} -> 127.0.0.1:${CFG_APP_PORT}..."
    nohup python3 "$STATE_SIDECAR_SCRIPT" </dev/null >"$STATE_SIDECAR_LOG" 2>&1 &
    STATE_SIDECAR_PID=$!
    printf '%s\n' "$STATE_SIDECAR_PID" > "$STATE_SIDECAR_PID_FILE"

    _w=0
    while [ "$_w" -lt 15 ]; do
        if ! proc_is_pid_alive "$STATE_SIDECAR_PID"; then
            break
        fi
        if proc_is_port_busy "127.0.0.1" "$CFG_GATEWAY_PORT"; then
            STATE_PATCH_TARGET="$STATE_SIDECAR_SCRIPT"
            STATE_AUX_FILES="$STATE_SIDECAR_SCRIPT $STATE_SIDECAR_LOG"
            STATE_PATCH_STATUS="RUNNING SIDECAR (PID $STATE_SIDECAR_PID, :${CFG_GATEWAY_PORT} -> :${CFG_APP_PORT})"
            log_ok "Sidecar gateway listening on http://127.0.0.1:${CFG_GATEWAY_PORT}!"
            return 0
        fi
        sleep_brief
        _w=$(( _w + 1 ))
    done

    log_err "Sidecar gateway failed to bind port ${CFG_GATEWAY_PORT}. Log:"
    cat "$STATE_SIDECAR_LOG" >&2 2>/dev/null || true
    exit 1
}

watchdog_start_supervisor() {
    [ "$CFG_WATCHDOG" = "1" ] && [ "$STATE_STRATEGY_ID" = "S5-SIDECAR" ] || return 0
    log_info "Starting self-healing background watchdog for sidecar gateway..."
    cat << WDSH > "$STATE_WATCHDOG_SCRIPT"
#!/bin/sh
trap 'exit 0' INT TERM
wd_alive() {
    [ -n "\$1" ] && kill -0 "\$1" 2>/dev/null || return 1
    if [ -r "/proc/\$1/status" ]; then
        grep -Eq '^State:[[:space:]]+Z' "/proc/\$1/status" 2>/dev/null && return 1
    fi
    return 0
}
while :; do
    sleep 2
    _spid=""
    [ -f "${STATE_SIDECAR_PID_FILE}" ] && _spid="\$(cat "${STATE_SIDECAR_PID_FILE}" 2>/dev/null || true)"
    if ! wd_alive "\$_spid"; then
        nohup python3 "${STATE_SIDECAR_SCRIPT}" </dev/null >>"${STATE_SIDECAR_LOG}" 2>&1 &
        printf '%s\n' "\$!" > "${STATE_SIDECAR_PID_FILE}"
    fi
done
WDSH
    chmod 755 "$STATE_WATCHDOG_SCRIPT"
    nohup /bin/sh "$STATE_WATCHDOG_SCRIPT" </dev/null >/dev/null 2>&1 &
    STATE_WATCHDOG_PID=$!
    printf '%s\n' "$STATE_WATCHDOG_PID" > "$STATE_WATCHDOG_PID_FILE"
    STATE_AUX_FILES="$STATE_AUX_FILES $STATE_WATCHDOG_SCRIPT"
}

# Sprint 5: Dual-Persona End-to-End HTTP Verification (Human User-Agent vs Crawler Bot User-Agent)
test_dual_persona_selftest() {
    if [ "$CFG_SKIP_SELFTEST" = "1" ]; then
        STATE_SELFTEST_STATUS="SKIPPED (--skip-selftest)"
        return 0
    fi

    _probe_port="$CFG_APP_PORT"
    [ "$STATE_STRATEGY_ID" = "S5-SIDECAR" ] && _probe_port="$CFG_GATEWAY_PORT"

    if ! proc_is_port_busy "127.0.0.1" "$_probe_port"; then
        STATE_SELFTEST_STATUS="DEFERRED (target port :${_probe_port} offline; ready on server start)"
        log_info "Target port 127.0.0.1:${_probe_port} is not currently listening; skipping live HTTP probe."
        return 0
    fi

    # Allow brief moment for hot-reload (Vite / Nginx / Caddy) if applicable
    sleep_brief

    log_info "Running Dual-Persona (Human vs Bot) HTTP verification on http://127.0.0.1:${_probe_port}/..."
    _probe_out="$(python3 -c '
import sys, urllib.request, urllib.error

port = sys.argv[1]
url = f"http://127.0.0.1:{port}/"

def fetch(ua):
    req = urllib.request.Request(url, headers={
        "User-Agent": ua,
        "Accept": "text/html,application/xhtml+xml,*/*;q=0.8",
    })
    try:
        with urllib.request.urlopen(req, timeout=5) as r:
            return r.getcode(), dict((k.lower(), v) for k, v in r.headers.items()), r.read(4096).decode("utf-8", "ignore")
    except urllib.error.HTTPError as e:
        return e.code, dict((k.lower(), v) for k, v in e.headers.items()), e.read(4096).decode("utf-8", "ignore")
    except Exception as exc:
        return 0, {}, f"ERR:{exc}"

h_code, h_hdr, h_body = fetch("Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36")
b_code, b_hdr, b_body = fetch("Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)")

h_routed = h_hdr.get("x-preview-routed", "0")
b_routed = b_hdr.get("x-preview-routed", "0")
b_vary = "OK" if "user-agent" in b_hdr.get("vary", "").lower() else "MISSING"

if b_routed == "1" and h_routed != "1":
    print(f"VERIFIED (Human->{h_code} MainApp | Googlebot->{b_code} Preview | Vary={b_vary})")
elif h_code > 0 and b_code > 0:
    print(f"REACHABLE (Human->{h_code} | Bot->{b_code}; restart app or check upstream if unrouted)")
else:
    print(f"PARTIAL (Human->{h_code} | Bot->{b_code})")
' "$_probe_port" 2>/dev/null || echo "SKIPPED (probe error)")"

    STATE_SELFTEST_STATUS="$_probe_out"
    case "$_probe_out" in
        VERIFIED*) log_ok "Dual-Persona E2E Verification PASSED: $_probe_out" ;;
        *)         log_info "Dual-Persona E2E Status: $_probe_out" ;;
    esac
}

manifest_write() {
    cat << MANIFEST > "$STATE_MANIFEST_FILE"
MANIFEST_VERSION="${SCRIPT_VERSION}"
MANIFEST_STRATEGY="${STATE_STRATEGY_ID}"
MANIFEST_URL="${CFG_URL}"
MANIFEST_URL_MODE="${STATE_RESOLVED_URL_MODE}"
MANIFEST_BOT_PROFILE="${CFG_BOT_PROFILE}"
MANIFEST_WORKSPACE="${STATE_WORKSPACE_DIR}"
MANIFEST_TARGET="${STATE_PATCH_TARGET}"
MANIFEST_BACKUP="${STATE_PATCH_BACKUP}"
MANIFEST_AUX_FILES="${STATE_AUX_FILES}"
MANIFEST_RELOAD_CMD="${STATE_RELOAD_CMD}"
MANIFEST_STATUS="${STATE_PATCH_STATUS}"
MANIFEST_SELFTEST="${STATE_SELFTEST_STATUS}"
MANIFEST
}

print_ready_summary() {
    printf '\n\033[1;36m┌──────────────────────────────────────────────────────────────────┐\033[0m\n'
    printf '\033[1;36m│\033[0m  \033[1mBot Preview Router Active\033[0m (v%s)                             \033[1;36m│\033[0m\n' "$SCRIPT_VERSION"
    printf '\033[1;36m├──────────────────────────────────────────────────────────────────┤\033[0m\n'
    printf '\033[1;36m│\033[0m  Strategy     : \033[1;32m[%s]\033[0m %s\n' "$STATE_STRATEGY_ID" "$STATE_STRATEGY_DESC"
    printf '\033[1;36m│\033[0m  Preview URL  : %s (mode=%s, timeout=%ss)\n' "$CFG_URL" "$STATE_RESOLVED_URL_MODE" "$CFG_TIMEOUT"
    printf '\033[1;36m│\033[0m  Bot Profile  : %s | Header: Vary: User-Agent | Fail-Open: ON\n' "$CFG_BOT_PROFILE"
    printf '\033[1;36m│\033[0m  Patch Status : %s\n' "${STATE_PATCH_STATUS:-PENDING}"
    if [ -n "$STATE_PATCH_BACKUP" ]; then
        printf '\033[1;36m│\033[0m  Backup File  : %s\n' "$STATE_PATCH_BACKUP"
    fi
    if [ -n "$STATE_WATCHDOG_PID" ]; then
        printf '\033[1;36m│\033[0m  Watchdog     : ACTIVE (PID %s)\n' "$STATE_WATCHDOG_PID"
    fi
    if [ -n "$STATE_NODE_ENV_FILE" ]; then
        printf '\033[1;36m│\033[0m  Node Env Hook: . %s\n' "$STATE_NODE_ENV_FILE"
    fi
    printf '\033[1;36m│\033[0m  E2E Self-Test: %s\n' "$STATE_SELFTEST_STATUS"
    printf '\033[1;36m│\033[0m  Revert Cmd   : ./%s --revert\n' "$SCRIPT_NAME"
    printf '\033[1;36m└──────────────────────────────────────────────────────────────────┘\033[0m\n'
}
# [6] Process Reload & Watchdog Supervisor
# [7] Lifecycle & Manifest Actions
cmd_status() {
    _found=0
    for _mdir in /tmp "$STATE_RUNTIME_DIR" /tmp/preview_rt_*; do
        [ -d "$_mdir" ] || continue
        if [ -f "${_mdir}/preview_manifest.env" ]; then
            _strat="$(sed -n 's/^MANIFEST_STRATEGY="\(.*\)"$/\1/p' "${_mdir}/preview_manifest.env" 2>/dev/null || echo unknown)"
            _purl="$(sed -n 's/^MANIFEST_URL="\(.*\)"$/\1/p' "${_mdir}/preview_manifest.env" 2>/dev/null || echo unknown)"
            _target="$(sed -n 's/^MANIFEST_TARGET="\(.*\)"$/\1/p' "${_mdir}/preview_manifest.env" 2>/dev/null || echo unknown)"
            log_ok "ACTIVE PREVIEW ROUTER [${_strat}] -> ${_purl} (target: ${_target})"
            _found=1
        fi
        if [ -f "${_mdir}/preview_sidecar.pid" ]; then
            _spid="$(cat "${_mdir}/preview_sidecar.pid" 2>/dev/null || true)"
            if proc_is_pid_alive "$_spid"; then
                log_ok "SIDECAR PROXY RUNNING (PID $_spid, UID $(proc_pid_owner_uid "$_spid"))"
                _found=1
            fi
        fi
    done

    if [ "$_found" -eq 1 ]; then
        return 0
    fi
    log_warn "INACTIVE (no active preview.sh routing manifest or sidecar daemon found)"
    return 1
}

cmd_stop() {
    if [ "$(id -u)" -ne 0 ]; then
        sys_escalate_if_sudo "$@" || true
    fi
    sys_init_runtime_paths
    _stopped=0
    for _mdir in /tmp "$STATE_RUNTIME_DIR" /tmp/preview_rt_*; do
        [ -d "$_mdir" ] || continue
        for _pf in "${_mdir}/preview_watchdog.pid" "${_mdir}/preview_sidecar.pid"; do
            [ -f "$_pf" ] || continue
            _pid="$(cat "$_pf" 2>/dev/null || true)"
            if proc_is_pid_alive "$_pid"; then
                kill "$_pid" 2>/dev/null || true
                sleep_brief
                proc_is_pid_alive "$_pid" && kill -9 "$_pid" 2>/dev/null || true
                _stopped=1
            fi
            rm -f "$_pf" 2>/dev/null || true
        done
    done
    if [ "$_stopped" -eq 1 ]; then
        log_ok "Stopped managed preview background processes."
    else
        log_info "No running preview sidecar/watchdog processes found."
    fi
}

cmd_revert() {
    cmd_stop "$@"
    _reverted=0
    for _mdir in /tmp "$STATE_RUNTIME_DIR" /tmp/preview_rt_*; do
        [ -d "$_mdir" ] || continue
        _mf="${_mdir}/preview_manifest.env"
        [ -f "$_mf" ] || continue
        _bak="$(sed -n 's/^MANIFEST_BACKUP="\(.*\)"$/\1/p' "$_mf" 2>/dev/null || true)"
        _tgt="$(sed -n 's/^MANIFEST_TARGET="\(.*\)"$/\1/p' "$_mf" 2>/dev/null || true)"
        _aux="$(sed -n 's/^MANIFEST_AUX_FILES="\(.*\)"$/\1/p' "$_mf" 2>/dev/null || true)"
        _rlc="$(sed -n 's/^MANIFEST_RELOAD_CMD="\(.*\)"$/\1/p' "$_mf" 2>/dev/null || true)"
        if [ -n "$_bak" ] && [ -f "$_bak" ] && [ -n "$_tgt" ]; then
            cp "$_bak" "$_tgt" && rm -f "$_bak"
            if [ -n "$_rlc" ]; then
                # shellcheck disable=SC2086
                $_rlc >/dev/null 2>&1 || true
            fi
            log_ok "Restored original config -> $_tgt"
            _reverted=1
        fi
        if [ -n "$_aux" ]; then
            # shellcheck disable=SC2086
            rm -f $_aux 2>/dev/null || true
            _reverted=1
        fi
        rm -f "$_mf" 2>/dev/null || true
    done
    if [ "$_reverted" -eq 1 ]; then
        log_ok "Preview router revert completed."
    else
        log_warn "No active preview patches found to revert."
    fi
}

cmd_apply() {
    if [ "$(id -u)" -ne 0 ]; then
        sys_escalate_if_sudo "$@" || true
    fi
    sys_init_runtime_paths
    auto_decide_strategy
    auto_print_plan

    case "$STATE_STRATEGY_ID" in
        S1-NGINX)
            if ! patch_nginx_gateway; then
                STATE_STRATEGY_ID="S5-SIDECAR"
                STATE_STRATEGY_DESC="Standalone Sidecar Reverse-Proxy Gateway (Nginx fallback)"
                [ "$CFG_WATCHDOG" = "0" ] && CFG_WATCHDOG="1"
            fi
            ;;
        S1-CADDY)
            if ! patch_caddy_gateway; then
                STATE_STRATEGY_ID="S5-SIDECAR"
                STATE_STRATEGY_DESC="Standalone Sidecar Reverse-Proxy Gateway (Caddy fallback)"
                [ "$CFG_WATCHDOG" = "0" ] && CFG_WATCHDOG="1"
            fi
            ;;
        S2-VITE)
            if ! patch_vite_project; then
                STATE_STRATEGY_ID="S5-SIDECAR"
                STATE_STRATEGY_DESC="Standalone Sidecar Reverse-Proxy Gateway (Vite fallback)"
                [ "$CFG_WATCHDOG" = "0" ] && CFG_WATCHDOG="1"
            fi
            ;;
        S3-NODE)
            if ! patch_node_project; then
                STATE_STRATEGY_ID="S5-SIDECAR"
                STATE_STRATEGY_DESC="Standalone Sidecar Reverse-Proxy Gateway (Node fallback)"
                [ "$CFG_WATCHDOG" = "0" ] && CFG_WATCHDOG="1"
            fi
            ;;
        S4-PHP)
            if ! patch_php_project; then
                STATE_STRATEGY_ID="S5-SIDECAR"
                STATE_STRATEGY_DESC="Standalone Sidecar Reverse-Proxy Gateway (PHP fallback)"
                [ "$CFG_WATCHDOG" = "0" ] && CFG_WATCHDOG="1"
            fi
            ;;
    esac

    if [ "$STATE_STRATEGY_ID" = "S5-SIDECAR" ]; then
        sidecar_start_gateway
        watchdog_start_supervisor
    fi

    test_dual_persona_selftest
    manifest_write
    print_ready_summary
}

# [8] Entrypoint
main() {
    parse_args "$@"
    case "$CFG_ACTION" in
        help)    print_help ;;
        version) printf '%s v%s\n' "$SCRIPT_NAME" "$SCRIPT_VERSION" ;;
        plan)    validate_config; auto_decide_strategy; auto_print_plan ;;
        status)  validate_config; cmd_status ;;
        stop)    validate_config; cmd_stop "$@" ;;
        revert)  validate_config; cmd_revert "$@" ;;
        apply)   validate_config; cmd_apply "$@" ;;
        *)       die "Invalid internal action: $CFG_ACTION" ;;
    esac
}

main "$@"
