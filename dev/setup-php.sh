#!/bin/sh
# setup-php.sh v3.0.0 - Autonomous Zero-Touch Cross-Distro PHP Ecosystem Engine (POSIX sh)
# Guard against sourced execution (`. ./setup-php.sh`) mutating or exiting the caller's interactive shell:
if [ "${_SETUP_PHP_SUBSHELL:-0}" != "1" ]; then
    _is_sourced=0
    if [ -n "${BASH_SOURCE:-}" ] && [ "${BASH_SOURCE}" != "$0" ]; then
        _is_sourced=1; _src_script="${BASH_SOURCE}"
    elif [ -n "${ZSH_EVAL_CONTEXT:-}" ]; then
        case "$ZSH_EVAL_CONTEXT" in *:file*) _is_sourced=1; _src_script="${0}" ;; esac
    else
        case "${0##*/}" in
            sh|-sh|dash|-dash|ash|-ash|bash|-bash|zsh|-zsh|ksh|-ksh)
                _is_sourced=1; _src_script="./setup-php.sh" ;;
        esac
    fi
    if [ "$_is_sourced" = "1" ]; then
        unset _is_sourced
        if [ -f "${_src_script:-}" ]; then
            printf '\033[1;33m[WARN]\033[0m Sourced execution detected; isolating in subshell to protect terminal session...\n' >&2
            _SETUP_PHP_SUBSHELL=1 /bin/sh "$_src_script" "$@"
            _rc=$?; unset _src_script; return "$_rc"
        else
            printf '\033[1;31m[ERR ]\033[0m Cannot resolve script path when sourced from another directory; run /path/to/setup-php.sh directly.\n' >&2
            unset _src_script; return 1
        fi
    fi
    unset _is_sourced
fi
set -eu

# [0] Global Configuration & Runtime State
SCRIPT_NAME="${0##*/}"
SCRIPT_VERSION="3.0.0"

CFG_ACTION="install"
CFG_DOCROOT="${DOCROOT:-}"
CFG_PORT="${PORT:-9000}"
CFG_STOP_ALL="0"
CFG_REVERT="0"
CFG_HOST="${HOST:-auto}"
CFG_WORKERS="${WORKERS:-auto}"
CFG_MEM_LIMIT="${PHP_MEMORY_LIMIT:-auto}"
CFG_AUTO_PORT="${AUTO_PORT:-auto}"
CFG_USE_ROUTER="${USE_ROUTER:-auto}"
CFG_WATCHDOG="${WATCHDOG:-auto}"
CFG_PRINT_PROXY="${PRINT_PROXY:-0}"
CFG_PATCH_VITE="${PATCH_VITE:-auto}"
CFG_PATCH_WEB="${PATCH_WEB:-auto}"
CFG_VITE_CONFIG="${VITE_CONFIG:-}"
CFG_SKIP_SELFTEST="${SKIP_SELFTEST:-0}"
CFG_INSTALL_COMPOSER="${INSTALL_COMPOSER:-auto}"
CFG_WITH_FPM="${WITH_FPM:-auto}"
CFG_FPM_LISTEN="${FPM_LISTEN:-}"
CFG_FPM_ONLY="${FPM_ONLY:-}"
CFG_FORCE_STATIC="${FORCE_STATIC:-0}"
CFG_STATIC_PHP_URL="${STATIC_PHP_URL:-}"
CFG_DEBUG="${DEBUG:-0}"
CFG_LOG_FILE="${LOG_FILE:-}"
CFG_ERR_LOG="${ERR_LOG:-}"
CFG_PID_FILE=""

STATE_EXPLICIT_PORT="0"
STATE_EXPLICIT_HOST="0"
STATE_EXPLICIT_FPM_LISTEN="0"
STATE_EXPLICIT_DOCROOT="0"
STATE_DOCROOT_SOURCE="default"

# Autonomous Decision Engine Telemetry & Plan State
STATE_TOPOLOGY_ID=""
STATE_TOPOLOGY_DESC=""
STATE_CPU_CORES="1"
STATE_MEM_AVAIL_MB="512"
STATE_INIT_SYS="container"
STATE_VITE_PID=""
STATE_VITE_CWD=""
STATE_VITE_PORT=""
STATE_NGINX_PID=""
STATE_NGINX_CONF=""
STATE_NGINX_ROOT=""
STATE_NGINX_FPM_SOCK=""
STATE_NGINX_PROXIES_VITE="0"
STATE_CADDY_PID=""
STATE_CADDY_CONF=""
STATE_CADDY_ROOT=""
STATE_CADDY_FPM_TARGET=""
STATE_APACHE_PID=""
STATE_TUNNEL_INFO=""
STATE_COMPOSER_JSON_FOUND=""
STATE_VITE_CONFIG_FOUND=""
STATE_VITE_PATCH_STATUS=""
STATE_VITE_BACKUP_FILE=""
STATE_NGINX_VHOST_FILE=""
STATE_NGINX_PATCH_STATUS=""
STATE_NGINX_BACKUP_FILE=""
STATE_CADDY_PATCH_STATUS=""
STATE_CADDY_BACKUP_FILE=""
STATE_MANIFEST_FILE=""
STATE_INGRESS_STATUS=""
STATE_ROUTER_FILE=""
STATE_WATCHDOG_PID=""
STATE_WATCHDOG_PID_FILE=""
STATE_WATCHDOG_SCRIPT=""
STATE_CUSTOM_LOG="0"
STATE_CUSTOM_ERR="0"
STATE_UNPRIVILEGED="0"
STATE_RUNTIME_DIR="/tmp"
STATE_SESSION_DIR="/tmp/php_sessions"
STATE_BIN_DIR="/usr/local/bin"
STATE_DISTRO=""
STATE_PKG_MGR=""
STATE_ARCH=""
STATE_PROVISION_MODE=""
STATE_PHP_BIN=""
STATE_PHP_SERIES=""
STATE_INI_DIR=""
STATE_FPM_INI_DIR=""
STATE_CUSTOM_INI_FILE=""
STATE_CA_FILE=""
STATE_SERVER_PID=""
STATE_RUN_BUILTIN="1"
STATE_FPM_BIN=""
STATE_FPM_PID=""
STATE_FPM_PID_FILE=""
STATE_FPM_CONF_FILE=""
STATE_FPM_LOG_FILE=""
STATE_FPM_LISTEN_TARGET=""
STATE_FPM_LISTEN_MODE=""
STATE_FPM_USER=""
STATE_FPM_GROUP=""
STATE_SELFTEST_STATUS="SKIPPED"
STATE_FPM_SELFTEST_STATUS="N/A"
CLEANUP_FILES=""

[ -n "${PORT:-}" ] && STATE_EXPLICIT_PORT="1"
[ -n "${HOST:-}" ] && STATE_EXPLICIT_HOST="1"
[ -n "${FPM_LISTEN:-}" ] && STATE_EXPLICIT_FPM_LISTEN="1"
[ -n "$CFG_DOCROOT" ] && STATE_EXPLICIT_DOCROOT="1" && STATE_DOCROOT_SOURCE="env"
[ -n "$CFG_LOG_FILE" ] && STATE_CUSTOM_LOG="1"
[ -n "$CFG_ERR_LOG" ]  && STATE_CUSTOM_ERR="1"

# [1] Core Utilities & Logging
# Print ANSI status messages to stderr and remove temporary files on exit.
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

# Execute command without triggering 'set -e' abort on non-zero return.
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

# Portable sub-second sleep fallback when BusyBox/coreutils lacks fractional sleep.
sleep_brief() {
    sleep 0.2 2>/dev/null || sleep 1
}

# Download URL to file using curl, wget, python3, or existing php.
net_download() {
    _url="$1"
    _dest="$2"
    log_dbg "Downloading $_url -> $_dest"

    if command -v curl >/dev/null 2>&1; then
        try_cmd curl -fsSL --connect-timeout 15 --max-time 180 "$_url" -o "$_dest" && [ -s "$_dest" ] && return 0
        try_cmd curl -kfsSL --connect-timeout 15 --max-time 180 "$_url" -o "$_dest" && [ -s "$_dest" ] && return 0
    fi
    if command -v wget >/dev/null 2>&1; then
        try_cmd wget -q -T 30 -O "$_dest" "$_url" && [ -s "$_dest" ] && return 0
        try_cmd wget -q --no-check-certificate -T 30 -O "$_dest" "$_url" && [ -s "$_dest" ] && return 0
    fi
    if command -v python3 >/dev/null 2>&1; then
        if try_cmd python3 -c "import urllib.request,ssl; ctx=ssl._create_unverified_context(); r=urllib.request.urlopen('$_url',timeout=30,context=ctx); open('$_dest','wb').write(r.read())" 2>/dev/null && [ -s "$_dest" ]; then
            return 0
        fi
    fi
    if [ -n "$STATE_PHP_BIN" ] && command -v "$STATE_PHP_BIN" >/dev/null 2>&1; then
        if try_cmd "$STATE_PHP_BIN" -r "\$c=stream_context_create(['ssl'=>['verify_peer'=>false,'verify_peer_name'=>false]]); exit(@copy('$_url','$_dest',\$c)?0:1);" 2>/dev/null && [ -s "$_dest" ]; then
            return 0
        fi
    fi
    rm -f "$_dest" 2>/dev/null || true
    return 1
}

# [2] CLI Parser & Validation
# Support modern CLI flags, ENV overrides, and legacy positional args ([DOCROOT] [PORT] [HOST]).
print_help() {
    cat << HELP
$SCRIPT_NAME v$SCRIPT_VERSION - Autonomous PHP Ecosystem Provisioner

Usage:
  $SCRIPT_NAME [OPTIONS]
  $SCRIPT_NAME [DOCROOT] [PORT] [HOST]

Lifecycle:
  (no arguments)           Full Zero-Touch Autonomous Mode (senses stack, tunes resources, auto-wires proxy)
  --dry-run, --plan        Run Autonomous Sensor & Decision Engine and print execution plan without installing
  --status                 Check active PHP CLI / FPM / Watchdog status (auto-discovers all ports if -p omitted)
  --stop [--all] [--revert] Stop managed instances (add --revert to restore auto-patched Vite/Nginx/Caddy configs)
  --revert                 Stop managed instances and cleanly revert all auto-patched proxy configs
  --print-proxy-only       Print Vite, Nginx, and Caddy PHP proxy snippets and exit
  -h, --help               Show help message
  -v, --version            Show version

Options (Manual Overrides over Autonomous Engine):
  -d, --docroot PATH       Web document root (default: auto-discovered from Vite/Nginx/Caddy/workspace)
  -p, --port PORT          Bind port 1-65535 (default: $CFG_PORT, auto-shifts on collision)
  -H, --host HOST          Bind address (default: auto -> 127.0.0.1 behind proxy, 0.0.0.0 on bare server)
  -w, --workers NUM        Worker count (default: auto-scaled by CPU cores & available RAM)
      --auto-port / --no-auto-port     Enable/disable automatic port shifting on conflict
      --router / --no-router           Enable/disable CLI smart router script
      --watchdog / --no-watchdog       Enable/disable self-healing background supervisor
      --patch-vite [FILE] / --no-patch-vite  Enable/disable automatic vite.config.* PHP proxy injection
      --patch-web / --no-patch-web     Enable/disable automatic Nginx/Caddy PHP config auto-wiring
      --print-proxy        Print ready-to-use Vite, Nginx, and Caddy PHP proxy snippets
      --skip-selftest      Skip end-to-end HTTP / FastCGI self-test after startup
      --fpm / --no-fpm     Force enable or disable autonomous PHP-FPM daemon
      --fpm-listen TARGET  FPM listen socket path or HOST:PORT
      --dual               Run both PHP-FPM (on unix socket or separate target) and CLI server
      --composer / --no-composer       Force enable or disable Composer provisioning
      --force-static       Skip OS packages and use static PHP binary airbag
      --static-url URL     Custom static PHP archive/binary URL override
      --log-file PATH      Server stdout/access log path
      --err-log PATH       PHP error_log path
      --debug              Enable verbose trace logging (DEBUG=1)
HELP
}

parse_args() {
    _pos=0
    while [ $# -gt 0 ]; do
        case "$1" in
            --dry-run|--plan)   CFG_ACTION="plan"; shift ;;
            --status)           CFG_ACTION="status"; shift ;;
            --stop)             CFG_ACTION="stop"; shift ;;
            --revert|--clean)   CFG_ACTION="stop"; CFG_REVERT="1"; shift ;;
            --print-proxy-only) CFG_ACTION="print-proxy"; shift ;;
            --print-proxy)      CFG_PRINT_PROXY="1"; shift ;;
            -h|--help)          CFG_ACTION="help"; shift ;;
            -v|--version)       CFG_ACTION="version"; shift ;;
            -d|--docroot)
                [ $# -ge 2 ] || die "Option $1 requires PATH."
                CFG_DOCROOT="$2"; STATE_EXPLICIT_DOCROOT="1"; STATE_DOCROOT_SOURCE="cli"; shift 2 ;;
            --docroot=*)
                CFG_DOCROOT="${1#*=}"; STATE_EXPLICIT_DOCROOT="1"; STATE_DOCROOT_SOURCE="cli"; shift ;;
            --all)              CFG_STOP_ALL="1"; shift ;;
            -p|--port)
                [ $# -ge 2 ] || die "Option $1 requires PORT."
                CFG_PORT="$2"; STATE_EXPLICIT_PORT="1"; shift 2 ;;
            --port=*)           CFG_PORT="${1#*=}"; STATE_EXPLICIT_PORT="1"; shift ;;
            -H|--host)
                [ $# -ge 2 ] || die "Option $1 requires HOST."
                CFG_HOST="$2"; STATE_EXPLICIT_HOST="1"; shift 2 ;;
            --host=*)           CFG_HOST="${1#*=}"; STATE_EXPLICIT_HOST="1"; shift ;;
            -w|--workers)
                [ $# -ge 2 ] || die "Option $1 requires NUM."
                CFG_WORKERS="$2"; shift 2 ;;
            --workers=*)        CFG_WORKERS="${1#*=}"; shift ;;
            --auto-port)        CFG_AUTO_PORT="1"; shift ;;
            --no-auto-port)     CFG_AUTO_PORT="0"; shift ;;
            --router|--use-router) CFG_USE_ROUTER="1"; shift ;;
            --no-router)        CFG_USE_ROUTER="0"; shift ;;
            --watchdog)         CFG_WATCHDOG="1"; shift ;;
            --no-watchdog)      CFG_WATCHDOG="0"; shift ;;
            --patch-vite)
                CFG_PATCH_VITE="1"
                if [ $# -ge 2 ]; then
                    case "$2" in
                        -*) shift ;;
                        *)  CFG_VITE_CONFIG="$2"; shift 2 ;;
                    esac
                else
                    shift
                fi
                ;;
            --patch-vite=*)     CFG_PATCH_VITE="1"; CFG_VITE_CONFIG="${1#*=}"; shift ;;
            --no-patch-vite)    CFG_PATCH_VITE="0"; shift ;;
            --patch-web)        CFG_PATCH_WEB="1"; shift ;;
            --no-patch-web)     CFG_PATCH_WEB="0"; shift ;;
            --skip-selftest)    CFG_SKIP_SELFTEST="1"; shift ;;
            --fpm)              CFG_WITH_FPM="1"; shift ;;
            --no-fpm)           CFG_WITH_FPM="0"; shift ;;
            --fpm-listen)
                [ $# -ge 2 ] || die "Option $1 requires TARGET (socket path or HOST:PORT)."
                CFG_WITH_FPM="1"; CFG_FPM_LISTEN="$2"; STATE_EXPLICIT_FPM_LISTEN="1"; shift 2 ;;
            --fpm-listen=*)     CFG_WITH_FPM="1"; CFG_FPM_LISTEN="${1#*=}"; STATE_EXPLICIT_FPM_LISTEN="1"; shift ;;
            --fpm-only)         CFG_WITH_FPM="1"; CFG_FPM_ONLY="1"; shift ;;
            --dual)             CFG_WITH_FPM="1"; CFG_FPM_ONLY="0"; shift ;;
            --composer)         CFG_INSTALL_COMPOSER="1"; shift ;;
            --no-composer)      CFG_INSTALL_COMPOSER="0"; shift ;;
            --force-static)     CFG_FORCE_STATIC="1"; shift ;;
            --static-url)
                [ $# -ge 2 ] || die "Option $1 requires URL."
                CFG_STATIC_PHP_URL="$2"; shift 2 ;;
            --static-url=*)     CFG_STATIC_PHP_URL="${1#*=}"; shift ;;
            --log-file)
                [ $# -ge 2 ] || die "Option $1 requires PATH."
                CFG_LOG_FILE="$2"; STATE_CUSTOM_LOG="1"; shift 2 ;;
            --log-file=*)       CFG_LOG_FILE="${1#*=}"; STATE_CUSTOM_LOG="1"; shift ;;
            --err-log)
                [ $# -ge 2 ] || die "Option $1 requires PATH."
                CFG_ERR_LOG="$2"; STATE_CUSTOM_ERR="1"; shift 2 ;;
            --err-log=*)        CFG_ERR_LOG="${1#*=}"; STATE_CUSTOM_ERR="1"; shift ;;
            --debug)            CFG_DEBUG="1"; shift ;;
            --)                 shift; break ;;
            -*)                 die "Unknown option: $1 (see --help)" ;;
            *)
                _pos=$((_pos + 1))
                case "$_pos" in
                    1) CFG_DOCROOT="$1"; STATE_EXPLICIT_DOCROOT="1"; STATE_DOCROOT_SOURCE="arg" ;;
                    2) CFG_PORT="$1"; STATE_EXPLICIT_PORT="1" ;;
                    3) CFG_HOST="$1"; STATE_EXPLICIT_HOST="1" ;;
                    *) die "Unexpected positional argument: $1" ;;
                esac
                shift ;;
        esac
    done
}

# Refresh port-dependent, router, watchdog, and FPM runtime file paths.
sys_refresh_port_paths() {
    [ "$STATE_CUSTOM_LOG" = "1" ] || CFG_LOG_FILE="${STATE_RUNTIME_DIR}/php_${CFG_PORT}.log"
    [ "$STATE_CUSTOM_ERR" = "1" ] || CFG_ERR_LOG="${STATE_RUNTIME_DIR}/php_errors_${CFG_PORT}.log"
    CFG_PID_FILE="${STATE_RUNTIME_DIR}/php_server_${CFG_PORT}.pid"
    STATE_ROUTER_FILE="${STATE_RUNTIME_DIR}/php_router_${CFG_PORT}.php"
    STATE_WATCHDOG_PID_FILE="${STATE_RUNTIME_DIR}/php_watchdog_${CFG_PORT}.pid"
    STATE_WATCHDOG_SCRIPT="${STATE_RUNTIME_DIR}/php_watchdog_${CFG_PORT}.sh"
    STATE_MANIFEST_FILE="${STATE_RUNTIME_DIR}/php_manifest_${CFG_PORT}.env"

    if [ -n "$CFG_FPM_LISTEN" ]; then
        STATE_FPM_LISTEN_TARGET="${CFG_FPM_LISTEN#unix:}"
    else
        STATE_FPM_LISTEN_TARGET="${CFG_HOST}:${CFG_PORT}"
    fi

    case "$STATE_FPM_LISTEN_TARGET" in
        /*|*.sock)
            STATE_FPM_LISTEN_MODE="unix"
            _slug="$(printf '%s' "$STATE_FPM_LISTEN_TARGET" | tr '/:.' '_')"
            ;;
        *:*)
            STATE_FPM_LISTEN_MODE="tcp"
            _slug="$(printf '%s' "$STATE_FPM_LISTEN_TARGET" | tr '/:.' '_')"
            ;;
        *)
            if is_uint "$STATE_FPM_LISTEN_TARGET"; then
                STATE_FPM_LISTEN_MODE="tcp"
                STATE_FPM_LISTEN_TARGET="${CFG_HOST}:${STATE_FPM_LISTEN_TARGET}"
                _slug="$(printf '%s' "$STATE_FPM_LISTEN_TARGET" | tr '/:.' '_')"
            else
                STATE_FPM_LISTEN_MODE="unix"
                _slug="$(printf '%s' "$STATE_FPM_LISTEN_TARGET" | tr '/:.' '_')"
            fi
            ;;
    esac

    STATE_FPM_PID_FILE="${STATE_RUNTIME_DIR}/php_fpm_${_slug}.pid"
    STATE_FPM_CONF_FILE="${STATE_RUNTIME_DIR}/php_fpm_${_slug}.conf"
    STATE_FPM_LOG_FILE="${STATE_RUNTIME_DIR}/php_fpm_${_slug}.log"

    if [ "$CFG_WITH_FPM" = "1" ]; then
        if [ "${CFG_FPM_ONLY:-1}" = "0" ]; then
            if [ "$STATE_FPM_LISTEN_MODE" = "tcp" ] && [ "$STATE_FPM_LISTEN_TARGET" = "${CFG_HOST}:${CFG_PORT}" ]; then
                log_warn "Dual mode requested on identical TCP address (${CFG_HOST}:${CFG_PORT}); shifting FPM to Unix socket ${STATE_RUNTIME_DIR}/php-fpm-${CFG_PORT}.sock"
                CFG_FPM_LISTEN="${STATE_RUNTIME_DIR}/php-fpm-${CFG_PORT}.sock"
                STATE_FPM_LISTEN_TARGET="$CFG_FPM_LISTEN"
                STATE_FPM_LISTEN_MODE="unix"
                _slug="$(printf '%s' "$STATE_FPM_LISTEN_TARGET" | tr '/:.' '_')"
                STATE_FPM_PID_FILE="${STATE_RUNTIME_DIR}/php_fpm_${_slug}.pid"
                STATE_FPM_CONF_FILE="${STATE_RUNTIME_DIR}/php_fpm_${_slug}.conf"
                STATE_FPM_LOG_FILE="${STATE_RUNTIME_DIR}/php_fpm_${_slug}.log"
            fi
            STATE_RUN_BUILTIN="1"
        else
            STATE_RUN_BUILTIN="0"
        fi
    else
        STATE_RUN_BUILTIN="1"
    fi
}

sys_init_runtime_paths() {
    _uid="$(id -u)"
    if [ "$_uid" -eq 0 ]; then
        STATE_RUNTIME_DIR="/tmp"
        STATE_SESSION_DIR="/tmp/php_sessions"
        STATE_BIN_DIR="/usr/local/bin"
    else
        STATE_UNPRIVILEGED="1"
        STATE_RUNTIME_DIR="/tmp/php_rt_${_uid}"
        STATE_SESSION_DIR="${STATE_RUNTIME_DIR}/sessions"
        STATE_BIN_DIR="${HOME:-$STATE_RUNTIME_DIR}/.local/bin"
        case ":${PATH}:" in
            *":${STATE_BIN_DIR}:"*) ;;
            *) PATH="${STATE_BIN_DIR}:${PATH}"; export PATH ;;
        esac
    fi
    sys_refresh_port_paths
}

# [3] Autonomous Telemetry Sensor, Decision Engine & Workspace Discovery
# Sense active web stack (Vite/Nginx/Caddy/Apache/Tunnel), hardware resources, and resolve tri-state 'auto' configs.
auto_sense_hardware() {
    STATE_CPU_CORES="1"
    if command -v nproc >/dev/null 2>&1; then
        STATE_CPU_CORES="$(nproc 2>/dev/null || echo 1)"
    elif [ -r /proc/cpuinfo ]; then
        _c="$(grep -c '^processor' /proc/cpuinfo 2>/dev/null || echo 1)"
        [ "$_c" -ge 1 ] && STATE_CPU_CORES="$_c"
    fi
    is_uint "$STATE_CPU_CORES" || STATE_CPU_CORES="1"

    STATE_MEM_AVAIL_MB="512"
    if [ -r /proc/meminfo ]; then
        _kb="$(awk '/^MemAvailable:/ {print $2; exit}' /proc/meminfo 2>/dev/null || true)"
        if [ -z "$_kb" ]; then
            _kb="$(awk '/^MemFree:/ {f=$2} /^Cached:/ {c=$2} END {if (f+c>0) print f+c}' /proc/meminfo 2>/dev/null || true)"
        fi
        if is_uint "${_kb:-}" && [ "$_kb" -gt 0 ]; then
            STATE_MEM_AVAIL_MB=$(( _kb / 1024 ))
        fi
    fi

    STATE_INIT_SYS="container"
    if [ -r /proc/1/comm ]; then
        _p1="$(cat /proc/1/comm 2>/dev/null || echo container)"
        case "$_p1" in
            systemd|init) STATE_INIT_SYS="$_p1" ;;
            *)            STATE_INIT_SYS="container ($_p1)" ;;
        esac
    fi
}

auto_sense_processes() {
    STATE_VITE_PID=""; STATE_VITE_CWD=""; STATE_VITE_PORT=""
    STATE_NGINX_PID=""; STATE_CADDY_PID=""; STATE_APACHE_PID=""
    STATE_TUNNEL_INFO=""

    for _pdir in /proc/[0-9]*; do
        [ -s "${_pdir}/cmdline" ] || continue
        _pid="${_pdir#/proc/}"
        [ "$_pid" != "$$" ] || continue
        _cmd="$(tr '\000' ' ' < "${_pdir}/cmdline" 2>/dev/null || true)"
        [ -n "$_cmd" ] || continue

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
                    elif [ -r "/proc/${_pid}/cwd/Caddyfile" ]; then
                        STATE_CADDY_CONF="$(readlink "/proc/${_pid}/cwd" 2>/dev/null || echo '')/Caddyfile"
                    fi
                fi
                ;;
            *"apache2"*|*"httpd"*)
                case "$_cmd" in
                    *"setup-php"*) ;;
                    *)
                        if [ -z "$STATE_APACHE_PID" ] && proc_is_pid_alive "$_pid"; then
                            STATE_APACHE_PID="$_pid"
                        fi
                        ;;
                esac
                ;;
        esac

        case "$_cmd" in
            *"node"*"vite"*|*"/vite "*|*"/vite.js"*|*"vite --"*|*"vite"*)
                case "$_cmd" in
                    *"setup-php"*|*"grep"*|*"vim"*|*"nano"*) ;;
                    *)
                        if [ -z "$STATE_VITE_PID" ] && proc_is_pid_alive "$_pid"; then
                            # Confirm it's genuinely a Vite node/bun/deno process
                            case "$_cmd" in
                                *node*|*bun*|*deno*|*/bin/vite*|*node_modules/.bin/vite*)
                                    STATE_VITE_PID="$_pid"
                                    if [ -e "/proc/${_pid}/cwd" ]; then
                                        STATE_VITE_CWD="$(readlink "/proc/${_pid}/cwd" 2>/dev/null || true)"
                                    fi
                                    _vp="$(printf '%s' "$_cmd" | sed -n 's/.*--port[= ]\([0-9][0-9]*\).*/\1/p')"
                                    STATE_VITE_PORT="${_vp:-5173}"
                                    ;;
                            esac
                        fi
                        ;;
                esac
                ;;
        esac

        case "$_cmd" in
            *"ngrok http"*|*"cloudflared tunnel"*|*"frpc"*)
                [ -z "$STATE_TUNNEL_INFO" ] && STATE_TUNNEL_INFO="${_cmd%% *} (PID $_pid)"
                ;;
        esac
    done
}

auto_sense_web_configs() {
    # 1. Inspect active or standard Nginx config files for vhost file, root, proxy_pass to Vite, or orphan fastcgi_pass
    STATE_NGINX_VHOST_FILE=""
    [ -z "$STATE_NGINX_CONF" ] && [ -f /etc/nginx/nginx.conf ] && STATE_NGINX_CONF="/etc/nginx/nginx.conf"
    if [ -n "$STATE_NGINX_PID" ] || [ -f "${STATE_NGINX_CONF:-/nonexistent}" ]; then
        for _ngf in /etc/nginx/sites-enabled/* /etc/nginx/conf.d/*.conf /etc/nginx/http.d/*.conf "$STATE_NGINX_CONF"; do
            [ -f "$_ngf" ] && [ -r "$_ngf" ] || continue
            if [ -z "$STATE_NGINX_VHOST_FILE" ] && grep -Eq '^[[:space:]]*server[[:space:]]*\{' "$_ngf" 2>/dev/null; then
                STATE_NGINX_VHOST_FILE="$_ngf"
            fi
            if grep -Eq '^[[:space:]]*proxy_pass[[:space:]]+https?://(127\.0\.0\.1|localhost):(5173|3000|4173)' "$_ngf" 2>/dev/null; then
                STATE_NGINX_PROXIES_VITE="1"
                STATE_NGINX_VHOST_FILE="$_ngf"
            fi
            if [ -z "$STATE_NGINX_ROOT" ]; then
                _nr="$(sed -n 's/^[[:space:]]*root[[:space:]]\+\([^;[:space:]]\+\)[[:space:]]*;.*/\1/p' "$_ngf" 2>/dev/null | grep -v '/usr/share/nginx' | head -n 1 || true)"
                [ -n "$_nr" ] && STATE_NGINX_ROOT="$_nr"
            fi
            if [ -z "$STATE_NGINX_FPM_SOCK" ]; then
                _nfs="$(sed -n 's/^[[:space:]]*fastcgi_pass[[:space:]]\+unix:\([^;[:space:]]\+\)[[:space:]]*;.*/\1/p' "$_ngf" 2>/dev/null | head -n 1 || true)"
                [ -n "$_nfs" ] && STATE_NGINX_FPM_SOCK="$_nfs"
            fi
        done
    fi

    # 2. Inspect Caddyfile if present
    if [ -z "$STATE_CADDY_CONF" ]; then
        for _cf in "$(pwd 2>/dev/null || echo /)/Caddyfile" /app/Caddyfile /etc/caddy/Caddyfile; do
            if [ -f "$_cf" ] && [ -r "$_cf" ]; then
                STATE_CADDY_CONF="$_cf"
                break
            fi
        done
    fi
    if [ -n "$STATE_CADDY_CONF" ] && [ -r "$STATE_CADDY_CONF" ]; then
        _cr="$(sed -n 's/^[[:space:]]*root[[:space:]]\+\*[[:space:]]\+\([^[:space:]#]\+\).*/\1/p' "$STATE_CADDY_CONF" 2>/dev/null | head -n 1 || true)"
        [ -n "$_cr" ] && STATE_CADDY_ROOT="$_cr"
        _cfpm="$(sed -n 's/^[[:space:]]*php_fastcgi[[:space:]]\+\([^[:space:]#{]\+\).*/\1/p' "$STATE_CADDY_CONF" 2>/dev/null | head -n 1 || true)"
        [ -n "$_cfpm" ] && STATE_CADDY_FPM_TARGET="$_cfpm"
    fi
}

auto_sense_composer_need() {
    STATE_COMPOSER_JSON_FOUND=""
    _pwd_c="$(pwd 2>/dev/null || echo /)"
    for _cdir in "$_pwd_c" "${STATE_VITE_CWD:-}" "${CFG_DOCROOT:-}" "$(dirname "${CFG_DOCROOT:-/app/public}")" /app /usr/src/app /var/www/html; do
        [ -n "$_cdir" ] && [ -d "$_cdir" ] || continue
        if [ -f "${_cdir%/}/composer.json" ]; then
            STATE_COMPOSER_JSON_FOUND="${_cdir%/}/composer.json"
            return 0
        fi
    done
    return 1
}

auto_tune_resources() {
    # Adaptive memory_limit & workers tuned to real available RAM & CPU cores
    if [ "$CFG_MEM_LIMIT" = "auto" ]; then
        if [ "$STATE_MEM_AVAIL_MB" -lt 512 ]; then
            CFG_MEM_LIMIT="128M"
        elif [ "$STATE_MEM_AVAIL_MB" -lt 2048 ]; then
            CFG_MEM_LIMIT="256M"
        else
            CFG_MEM_LIMIT="512M"
        fi
    fi

    if [ "$CFG_WORKERS" = "auto" ]; then
        if [ "$STATE_MEM_AVAIL_MB" -lt 512 ]; then
            CFG_WORKERS="2"
        elif [ "$STATE_MEM_AVAIL_MB" -lt 2048 ]; then
            _w=$(( STATE_CPU_CORES * 2 ))
            [ "$_w" -lt 2 ] && _w=2
            [ "$_w" -gt 6 ] && _w=6
            CFG_WORKERS="$_w"
        else
            _w=$(( STATE_CPU_CORES * 2 ))
            [ "$_w" -lt 4 ] && _w=4
            [ "$_w" -gt 16 ] && _w=16
            CFG_WORKERS="$_w"
        fi
    fi
}

auto_decide_execution_plan() {
    auto_sense_hardware
    auto_sense_processes
    auto_sense_web_configs

    # Check effective privilege capability (root or passwordless sudo available)
    _can_root="0"
    if [ "$(id -u)" -eq 0 ]; then
        _can_root="1"
    elif [ "${SETUP_PHP_SUDO_TRIED:-0}" != "1" ] && command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
        _can_root="1"
    fi

    # 1. Classify Topology Profile (T1..T5)
    if [ "$_can_root" = "0" ]; then
        STATE_TOPOLOGY_ID="T5"
        STATE_TOPOLOGY_DESC="Unprivileged User Space (non-root, no passwordless sudo)"
    elif [ -n "$STATE_VITE_PID" ] || [ -n "$STATE_VITE_CONFIG_FOUND" ]; then
        if [ -n "$STATE_NGINX_PID" ] || [ -n "$STATE_CADDY_PID" ]; then
            STATE_TOPOLOGY_ID="T2"
            STATE_TOPOLOGY_DESC="Reverse Proxy (Nginx/Caddy) + Vite Frontend Stack"
        else
            STATE_TOPOLOGY_ID="T1"
            STATE_TOPOLOGY_DESC="Vite / Node Dev Server Environment"
        fi
    elif [ -n "$STATE_NGINX_PID" ] || [ -n "$STATE_CADDY_PID" ]; then
        STATE_TOPOLOGY_ID="T3"
        STATE_TOPOLOGY_DESC="Standalone Reverse Proxy / Web Server (Nginx/Caddy)"
    else
        STATE_TOPOLOGY_ID="T4"
        STATE_TOPOLOGY_DESC="Bare Container / Standalone Server (Direct Network Access)"
    fi

    # 2. Resolve Runtime Mode (CLI vs FPM vs Dual) when CFG_WITH_FPM == "auto"
    if [ "$CFG_WITH_FPM" = "auto" ]; then
        case "$STATE_TOPOLOGY_ID" in
            T3)
                # Standalone Nginx/Caddy expects FastCGI / PHP-FPM
                CFG_WITH_FPM="1"
                [ -n "$CFG_FPM_ONLY" ] || CFG_FPM_ONLY="1"
                if [ -z "$CFG_FPM_LISTEN" ]; then
                    if [ -n "$STATE_NGINX_FPM_SOCK" ]; then
                        CFG_FPM_LISTEN="$STATE_NGINX_FPM_SOCK"
                    elif [ -n "$STATE_CADDY_FPM_TARGET" ]; then
                        case "$STATE_CADDY_FPM_TARGET" in
                            unix/*) CFG_FPM_LISTEN="/${STATE_CADDY_FPM_TARGET#unix/}" ;;
                            *)      CFG_FPM_LISTEN="$STATE_CADDY_FPM_TARGET" ;;
                        esac
                    else
                        CFG_FPM_LISTEN="/run/php/php-autonomous.sock"
                    fi
                fi
                ;;
            T2)
                # Nginx/Caddy in front of Vite: if Nginx already has an orphan fastcgi_pass socket, run Dual (FPM + CLI for Vite)!
                if [ -n "$STATE_NGINX_FPM_SOCK" ]; then
                    CFG_WITH_FPM="1"
                    CFG_FPM_ONLY="0"
                    [ -n "$CFG_FPM_LISTEN" ] || CFG_FPM_LISTEN="$STATE_NGINX_FPM_SOCK"
                else
                    CFG_WITH_FPM="0"
                fi
                ;;
            *)
                CFG_WITH_FPM="0"
                ;;
        esac
    fi

    # 3. Resolve Bind Host (Policy: 0.0.0.0 on T4 bare server for direct external access; 127.0.0.1 behind local proxy)
    if [ "$CFG_HOST" = "auto" ]; then
        case "$STATE_TOPOLOGY_ID" in
            T4)
                if [ -n "$STATE_APACHE_PID" ]; then
                    CFG_HOST="127.0.0.1"
                else
                    CFG_HOST="0.0.0.0"
                fi
                ;;
            T5)
                if [ -n "$STATE_VITE_PID" ] || [ -n "$STATE_NGINX_PID" ] || [ -n "$STATE_CADDY_PID" ]; then
                    CFG_HOST="127.0.0.1"
                else
                    CFG_HOST="0.0.0.0"
                fi
                ;;
            *)
                CFG_HOST="127.0.0.1"
                ;;
        esac
    fi

    # 4. Resolve Auto-Port, Smart Router, Watchdog, Proxy Auto-Patching & Composer
    [ "$CFG_AUTO_PORT" = "auto" ] && CFG_AUTO_PORT="1"
    [ "$CFG_USE_ROUTER" = "auto" ] && CFG_USE_ROUTER="1"
    [ "$CFG_WATCHDOG" = "auto" ] && CFG_WATCHDOG="1"

    if [ "$CFG_PATCH_VITE" = "auto" ]; then
        if [ -n "$STATE_VITE_CONFIG_FOUND" ]; then
            CFG_PATCH_VITE="1"
        else
            CFG_PATCH_VITE="0"
        fi
    fi

    if [ "$CFG_PATCH_WEB" = "auto" ]; then
        case "$STATE_TOPOLOGY_ID" in
            T2|T3) CFG_PATCH_WEB="1" ;;
            *)     CFG_PATCH_WEB="0" ;;
        esac
    fi

    auto_sense_composer_need >/dev/null 2>&1 || true
    if [ "$CFG_INSTALL_COMPOSER" = "auto" ]; then
        if [ -n "$STATE_COMPOSER_JSON_FOUND" ]; then
            CFG_INSTALL_COMPOSER="1"
        else
            CFG_INSTALL_COMPOSER="0"
        fi
    fi

    auto_tune_resources
}

auto_print_plan() {
    _engine_desc="CLI Built-in Server"
    if [ "$CFG_WITH_FPM" = "1" ]; then
        if [ "${CFG_FPM_ONLY:-1}" = "0" ]; then
            _engine_desc="Dual Engine (CLI Server + PHP-FPM -> ${STATE_FPM_LISTEN_TARGET})"
        else
            _engine_desc="Autonomous PHP-FPM Daemon (-> ${STATE_FPM_LISTEN_TARGET})"
        fi
    fi

    _web_stack="none detected"
    _ws_items=""
    [ -n "$STATE_VITE_PID" ]   && _ws_items="${_ws_items}Vite(PID ${STATE_VITE_PID}, :${STATE_VITE_PORT}) "
    [ -n "$STATE_NGINX_PID" ]  && _ws_items="${_ws_items}Nginx(PID ${STATE_NGINX_PID}) "
    [ -n "$STATE_CADDY_PID" ]  && _ws_items="${_ws_items}Caddy(PID ${STATE_CADDY_PID}) "
    [ -n "$STATE_APACHE_PID" ] && _ws_items="${_ws_items}Apache(PID ${STATE_APACHE_PID}) "
    [ -n "$STATE_TUNNEL_INFO" ] && _ws_items="${_ws_items}Tunnel(${STATE_TUNNEL_INFO}) "
    [ -n "$_ws_items" ] && _web_stack="$_ws_items"

    printf '\n\033[1;34m┌──────────────────────────────────────────────────────────────┐\033[0m\n' >&2
    printf '\033[1;34m│\033[0m  \033[1mAutonomous Decision Engine Plan\033[0m (v%s)                    \033[1;34m│\033[0m\n' "$SCRIPT_VERSION" >&2
    printf '\033[1;34m├──────────────────────────────────────────────────────────────┤\033[0m\n' >&2
    printf '\033[1;34m│\033[0m  Topology    : \033[1;36m[%s]\033[0m %s\n' "$STATE_TOPOLOGY_ID" "$STATE_TOPOLOGY_DESC" >&2
    printf '\033[1;34m│\033[0m  Active Stack: %s\n' "$_web_stack" >&2
    printf '\033[1;34m│\033[0m  Resources   : %s CPU core(s), %s MB free RAM | Init: %s\n' "$STATE_CPU_CORES" "$STATE_MEM_AVAIL_MB" "$STATE_INIT_SYS" >&2
    printf '\033[1;34m│\033[0m  Runtime     : %s\n' "$_engine_desc" >&2
    printf '\033[1;34m│\033[0m  Bind Target : %s:%s (auto-port=%s, workers=%s, mem=%s)\n' "$CFG_HOST" "$CFG_PORT" "$CFG_AUTO_PORT" "$CFG_WORKERS" "$CFG_MEM_LIMIT" >&2
    printf '\033[1;34m│\033[0m  Docroot     : %s (%s)\n' "$CFG_DOCROOT" "$STATE_DOCROOT_SOURCE" >&2
    printf '\033[1;34m│\033[0m  Features    : router=%s | watchdog=%s | patch-vite=%s | patch-web=%s | composer=%s\n' \
        "$CFG_USE_ROUTER" "$CFG_WATCHDOG" "$CFG_PATCH_VITE" "$CFG_PATCH_WEB" "$CFG_INSTALL_COMPOSER" >&2
    printf '\033[1;34m└──────────────────────────────────────────────────────────────┘\033[0m\n' >&2
}

sys_locate_vite_config() {
    if [ -n "$CFG_VITE_CONFIG" ] && [ -f "$CFG_VITE_CONFIG" ]; then
        STATE_VITE_CONFIG_FOUND="$CFG_VITE_CONFIG"
        return 0
    fi
    _pwd_now="$(pwd 2>/dev/null || echo /)"
    for _base in "${STATE_VITE_CWD:-}" "$_pwd_now" /app /usr/src/app /var/www/html /var/www/html/frontend /srv/app; do
        [ -n "$_base" ] && [ -d "$_base" ] || continue
        for _vf in vite.config.ts vite.config.mts vite.config.js vite.config.mjs; do
            if [ -f "${_base%/}/${_vf}" ]; then
                STATE_VITE_CONFIG_FOUND="${_base%/}/${_vf}"
                return 0
            fi
        done
    done
    return 1
}

sys_parse_vite_docroot() {
    _vfile="$1"
    _vdir="$(dirname "$_vfile")"

    _vroot="$(sed -n "s/.*root[[:space:]]*:[[:space:]]*['\"\x60]\([^'\"\x60]*\)['\"\x60].*/\1/p" "$_vfile" 2>/dev/null | head -n 1 || true)"
    _vpub="$(sed -n "s/.*publicDir[[:space:]]*:[[:space:]]*['\"\x60]\([^'\"\x60]*\)['\"\x60].*/\1/p" "$_vfile" 2>/dev/null | head -n 1 || true)"
    if [ -z "$_vpub" ]; then
        _vpub="$(sed -n "s/.*publicDir[[:space:]]*:.*resolve([^,]*,[[:space:]]*['\"\x60]\([^'\"\x60]*\)['\"\x60]).*/\1/p" "$_vfile" 2>/dev/null | head -n 1 || true)"
    fi

    _base_root="$_vdir"
    if [ -n "$_vroot" ]; then
        case "$_vroot" in
            /*) _base_root="$_vroot" ;;
            *)  _base_root="${_vdir}/${_vroot#./}" ;;
        esac
    fi

    if [ -n "$_vpub" ] && [ "$_vpub" != "false" ]; then
        case "$_vpub" in
            /*) _resolved="$_vpub" ;;
            *)  _resolved="${_base_root%/}/${_vpub#./}" ;;
        esac
        printf '%s\n' "$_resolved"
        return 0
    fi

    for _sub in "${_base_root%/}/public" "${_vdir%/}/client/public" "${_vdir%/}/public"; do
        if [ -d "$_sub" ]; then
            printf '%s\n' "$_sub"
            return 0
        fi
    done

    printf '%s\n' "${_base_root%/}/public"
    return 0
}

sys_discover_docroot() {
    sys_locate_vite_config >/dev/null 2>&1 || true

    if [ "$STATE_EXPLICIT_DOCROOT" = "1" ] && [ -n "$CFG_DOCROOT" ]; then
        return 0
    fi

    # Priority 1: Live Vite config publicDir
    if [ -n "$STATE_VITE_CONFIG_FOUND" ]; then
        _vite_doc="$(sys_parse_vite_docroot "$STATE_VITE_CONFIG_FOUND")"
        if [ -n "$_vite_doc" ]; then
            CFG_DOCROOT="$_vite_doc"
            STATE_DOCROOT_SOURCE="auto:vite (${STATE_VITE_CONFIG_FOUND})"
            return 0
        fi
    fi

    # Priority 2: Active Nginx or Caddy document root
    if [ -n "$STATE_NGINX_ROOT" ] && [ -d "$STATE_NGINX_ROOT" ]; then
        CFG_DOCROOT="$STATE_NGINX_ROOT"
        STATE_DOCROOT_SOURCE="auto:nginx-root"
        return 0
    fi
    if [ -n "$STATE_CADDY_ROOT" ] && [ -d "$STATE_CADDY_ROOT" ]; then
        CFG_DOCROOT="$STATE_CADDY_ROOT"
        STATE_DOCROOT_SOURCE="auto:caddy-root"
        return 0
    fi

    # Priority 3: Current directory if it directly contains index.php or *.php files
    _pwd_now="$(pwd 2>/dev/null || echo /)"
    if [ "$_pwd_now" != "/" ] && [ -f "${_pwd_now%/}/index.php" ]; then
        CFG_DOCROOT="$_pwd_now"
        STATE_DOCROOT_SOURCE="auto:pwd-index"
        return 0
    fi

    # Priority 4: Standard project workspace roots
    for _cand_dir in "${_pwd_now%/}/public" "${_pwd_now%/}/client/public" /app/public /app/client/public /usr/src/app/public /usr/src/app/client/public /var/www/html/frontend/public /var/www/html/public /var/www/html; do
        if [ "$_cand_dir" != "/public" ] && [ -d "$_cand_dir" ]; then
            CFG_DOCROOT="$_cand_dir"
            STATE_DOCROOT_SOURCE="auto:workspace"
            return 0
        fi
    done

    CFG_DOCROOT="/app/public"
    STATE_DOCROOT_SOURCE="default"
}

validate_config() {
    if [ "$CFG_ACTION" = "install" ] || [ "$CFG_ACTION" = "plan" ] || [ "$CFG_ACTION" = "print-proxy" ]; then
        auto_sense_processes
        auto_sense_web_configs
        sys_discover_docroot
        auto_decide_execution_plan
    else
        # Lightweight fallback resolution for --status / --stop without full stack planning
        [ "$CFG_HOST" = "auto" ] && CFG_HOST="127.0.0.1"
        [ "$CFG_WORKERS" = "auto" ] && CFG_WORKERS="4"
        [ "$CFG_MEM_LIMIT" = "auto" ] && CFG_MEM_LIMIT="256M"
        [ "$CFG_WITH_FPM" = "auto" ] && CFG_WITH_FPM="0"
        [ -n "$CFG_DOCROOT" ] || CFG_DOCROOT="/app/public"
    fi

    is_uint "$CFG_PORT" || die "Invalid PORT '$CFG_PORT' (must be integer)."
    if [ "$CFG_PORT" -lt 1 ] || [ "$CFG_PORT" -gt 65535 ]; then
        die "PORT out of range (1-65535): $CFG_PORT"
    fi
    is_uint "$CFG_WORKERS" || die "Invalid WORKERS '$CFG_WORKERS' (must be integer)."
    [ "$CFG_WORKERS" -ge 1 ] || die "WORKERS must be >= 1."
    [ -n "$CFG_HOST" ] || die "HOST cannot be empty."
    [ -n "$CFG_DOCROOT" ] || die "DOCROOT cannot be empty."

    sys_init_runtime_paths
    [ "$CFG_DEBUG" = "1" ] && set -x || true
}

sys_escalate_if_sudo() {
    [ "$(id -u)" -eq 0 ] && return 0
    if [ "${SETUP_PHP_SUDO_TRIED:-0}" != "1" ] && command -v sudo >/dev/null 2>&1; then
        if sudo -n true 2>/dev/null; then
            log_info "Escalating privileges via passwordless sudo..."
            export SETUP_PHP_SUDO_TRIED=1
            exec sudo -n -E /bin/sh "$0" "$@"
        fi
    fi
    return 1
}

sys_resolve_privilege() {
    if [ "$(id -u)" -eq 0 ]; then
        STATE_UNPRIVILEGED="0"
        return 0
    fi
    sys_escalate_if_sudo "$@" || true

    STATE_UNPRIVILEGED="1"
    if [ "$STATE_RUN_BUILTIN" = "1" ] && [ "$CFG_PORT" -lt 1024 ]; then
        die "Unprivileged mode (UID $(id -u)) cannot bind privileged port $CFG_PORT (<1024)."
    fi
    log_warn "Running in unprivileged user mode (UID $(id -u)); OS package manager disabled."
}

sys_detect_arch() {
    _raw_arch="$(uname -m 2>/dev/null || echo unknown)"
    case "$_raw_arch" in
        x86_64|amd64)   STATE_ARCH="x86_64" ;;
        aarch64|arm64)  STATE_ARCH="aarch64" ;;
        *)              STATE_ARCH="$_raw_arch" ;;
    esac
    log_dbg "Detected CPU architecture: $STATE_ARCH"
}

sys_detect_pkg_manager() {
    if command -v apk >/dev/null 2>&1; then
        STATE_DISTRO="alpine"; STATE_PKG_MGR="apk"
    elif command -v apt-get >/dev/null 2>&1; then
        STATE_DISTRO="debian"; STATE_PKG_MGR="apt-get"
    elif command -v dnf >/dev/null 2>&1; then
        STATE_DISTRO="rhel"; STATE_PKG_MGR="dnf"
    elif command -v microdnf >/dev/null 2>&1; then
        STATE_DISTRO="rhel"; STATE_PKG_MGR="microdnf"
    elif command -v yum >/dev/null 2>&1; then
        STATE_DISTRO="rhel"; STATE_PKG_MGR="yum"
    elif command -v pacman >/dev/null 2>&1; then
        STATE_DISTRO="arch"; STATE_PKG_MGR="pacman"
    elif command -v zypper >/dev/null 2>&1; then
        STATE_DISTRO="suse"; STATE_PKG_MGR="zypper"
    else
        STATE_DISTRO="unknown"; STATE_PKG_MGR="none"
        log_warn "No supported OS package manager detected; relying on existing or static PHP."
        return 1
    fi
    log_info "Detected OS family: $STATE_DISTRO ($STATE_PKG_MGR)"
    return 0
}

sys_find_existing_php() {
    for _cand in php php85 php84 php83 php82 php81 php8 php7 "${STATE_BIN_DIR}/php" /usr/local/bin/php /usr/bin/php; do
        if command -v "$_cand" >/dev/null 2>&1; then
            _resolved="$(command -v "$_cand")"
            if "$_resolved" -v >/dev/null 2>&1; then
                STATE_PHP_BIN="$_resolved"
                return 0
            fi
        fi
    done
    return 1
}

sys_prepare_workspace() {
    mkdir -p "$STATE_RUNTIME_DIR" "$STATE_SESSION_DIR"
    if [ "$STATE_UNPRIVILEGED" = "0" ]; then
        chmod 1777 "$STATE_SESSION_DIR" 2>/dev/null || chmod 700 "$STATE_SESSION_DIR"
    else
        chmod 700 "$STATE_RUNTIME_DIR" "$STATE_SESSION_DIR" 2>/dev/null || true
    fi

    if ! mkdir -p "$CFG_DOCROOT" 2>/dev/null; then
        if [ "$STATE_UNPRIVILEGED" = "1" ]; then
            _fallback_doc="${STATE_RUNTIME_DIR}/public"
            log_warn "Cannot create '$CFG_DOCROOT' without root; falling back to '$_fallback_doc'."
            CFG_DOCROOT="$_fallback_doc"
            STATE_DOCROOT_SOURCE="fallback:unprivileged"
            mkdir -p "$CFG_DOCROOT"
        else
            die "Failed to create document root: $CFG_DOCROOT"
        fi
    fi
}

sys_ensure_python_symlink() {
    [ "$STATE_UNPRIVILEGED" = "0" ] || return 0
    if ! command -v python >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
        ln -sf "$(command -v python3)" /usr/bin/python 2>/dev/null || true
    fi
}

# [4] Resilient Package Engine & Static PHP Airbag
# Try distro package installation first; fall back to standalone static-php-cli/fpm binary on failure.
pkg_alpine_enable_community() {
    _repo_file="/etc/apk/repositories"
    [ -f "$_repo_file" ] && [ -w "$_repo_file" ] || return 0
    if grep -Eq '^[^#].*/community/?$' "$_repo_file" 2>/dev/null; then
        return 0
    fi
    if grep -Eq '^#[[:space:]]*https?://.*/community/?$' "$_repo_file" 2>/dev/null; then
        log_info "Enabling commented Alpine community repository..."
        sed -i 's|^#[[:space:]]*\(https\?://.*/community/\?\)$|\1|' "$_repo_file" || true
    else
        _main_line="$(grep -E '^[^#].*/main/?$' "$_repo_file" 2>/dev/null | head -n 1 || true)"
        if [ -n "$_main_line" ]; then
            _comm_line="$(printf '%s\n' "$_main_line" | sed 's|/main/\?$|/community|')"
            log_info "Appending Alpine community repository: $_comm_line"
            printf '%s\n' "$_comm_line" >> "$_repo_file" || true
        fi
    fi
}

pkg_alpine_detect_series() {
    STATE_PHP_SERIES=""
    for _ver in 85 84 83 82 81 8 7; do
        if apk search -e "php${_ver}" 2>/dev/null | grep -q "^php${_ver}-[0-9]"; then
            STATE_PHP_SERIES="php${_ver}"
            return 0
        fi
    done
    if apk search -e "php" 2>/dev/null | grep -q "^php-[0-9]"; then
        STATE_PHP_SERIES="php"
        return 0
    fi
    return 1
}

pkg_install_alpine() {
    try_cmd apk update >/dev/null 2>&1 || log_warn "Initial apk update returned non-zero."
    if ! pkg_alpine_detect_series; then
        pkg_alpine_enable_community
        try_cmd apk update >/dev/null 2>&1 || true
        pkg_alpine_detect_series || return 1
    else
        pkg_alpine_enable_community
        try_cmd apk update >/dev/null 2>&1 || true
    fi
    log_info "Selected Alpine PHP series: $STATE_PHP_SERIES"

    STATE_PHP_BIN="$STATE_PHP_SERIES"
    _pkgs="
        ${STATE_PHP_SERIES} ${STATE_PHP_SERIES}-cli ${STATE_PHP_SERIES}-phar ${STATE_PHP_SERIES}-iconv
        ${STATE_PHP_SERIES}-curl ${STATE_PHP_SERIES}-mbstring ${STATE_PHP_SERIES}-openssl
        ${STATE_PHP_SERIES}-xml ${STATE_PHP_SERIES}-simplexml ${STATE_PHP_SERIES}-dom
        ${STATE_PHP_SERIES}-zip ${STATE_PHP_SERIES}-zlib ${STATE_PHP_SERIES}-gd
        ${STATE_PHP_SERIES}-fileinfo ${STATE_PHP_SERIES}-session ${STATE_PHP_SERIES}-ctype
        ${STATE_PHP_SERIES}-tokenizer ${STATE_PHP_SERIES}-sockets ${STATE_PHP_SERIES}-posix
        ${STATE_PHP_SERIES}-pcntl ${STATE_PHP_SERIES}-bcmath ${STATE_PHP_SERIES}-pdo
        ${STATE_PHP_SERIES}-pdo_mysql ${STATE_PHP_SERIES}-mysqli ${STATE_PHP_SERIES}-sqlite3
        ${STATE_PHP_SERIES}-pdo_sqlite ${STATE_PHP_SERIES}-json
        ca-certificates curl wget perl python3 procps
    "
    [ "$CFG_WITH_FPM" = "1" ] && _pkgs="$_pkgs ${STATE_PHP_SERIES}-fpm"

    # shellcheck disable=SC2086
    if ! try_cmd apk add --no-cache $_pkgs >/dev/null 2>&1; then
        log_warn "Bulk apk install encountered missing sub-packages; installing individually..."
        for _pkg in $_pkgs; do
            apk add --no-cache "$_pkg" >/dev/null 2>&1 || log_dbg "Skipped unavailable apk package: $_pkg"
        done
    fi
    update-ca-certificates 2>/dev/null || true

    if ! command -v php >/dev/null 2>&1; then
        for _cand in "$STATE_PHP_BIN" php85 php84 php83 php82 php81 php8 php7; do
            if command -v "$_cand" >/dev/null 2>&1; then
                ln -sf "$(command -v "$_cand")" /usr/bin/php 2>/dev/null || true
                break
            fi
        done
    fi
    sys_find_existing_php
}

pkg_debian_heal_eol_repos() {
    log_warn "apt-get update failed; checking for EOL Debian/Ubuntu mirror migration..."
    for _list in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
        [ -f "$_list" ] && [ -w "$_list" ] || continue
        if grep -Eq 'deb\.debian\.org|security\.debian\.org' "$_list" 2>/dev/null; then
            log_info "Switching Debian mirrors to archive.debian.org in $_list"
            sed -i \
                -e 's|http://deb\.debian\.org/debian|http://archive.debian.org/debian|g' \
                -e 's|https://deb\.debian\.org/debian|http://archive.debian.org/debian|g' \
                -e 's|http://security\.debian\.org/debian-security|http://archive.debian.org/debian-security|g' \
                -e 's|https://security\.debian\.org/debian-security|http://archive.debian.org/debian-security|g' \
                -e '/-updates/s|^deb |#deb |g' \
                -e '/-backports/s|^deb |#deb |g' \
                "$_list" || true
        elif grep -Eq '(archive|security)\.ubuntu\.com' "$_list" 2>/dev/null; then
            log_info "Switching Ubuntu mirrors to old-releases.ubuntu.com in $_list"
            sed -i \
                -e 's|http://.*archive\.ubuntu\.com/ubuntu|http://old-releases.ubuntu.com/ubuntu|g' \
                -e 's|http://security\.ubuntu\.com/ubuntu|http://old-releases.ubuntu.com/ubuntu|g' \
                "$_list" || true
        fi
    done
}

pkg_install_debian() {
    export DEBIAN_FRONTEND=noninteractive
    _apt_opts="-o Acquire::Retries=2 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold"
    _upd_log="${STATE_RUNTIME_DIR}/apt_update_$$.log"
    register_cleanup "$_upd_log"

    # shellcheck disable=SC2086
    if ! try_cmd apt-get $_apt_opts update -y >"$_upd_log" 2>&1; then
        if grep -Eiq '404  Not Found|does not have a Release file' "$_upd_log" 2>/dev/null; then
            pkg_debian_heal_eol_repos
        fi
        log_warn "Retrying apt-get update with relaxed Release validity checks..."
        # shellcheck disable=SC2086
        try_cmd apt-get $_apt_opts \
            -o Acquire::Check-Valid-Until=false \
            -o Acquire::AllowInsecureRepositories=true \
            update -y >/dev/null 2>&1 || log_warn "Proceeding with existing local APT metadata cache."
    fi

    _pkgs="
        php-cli php-common php-curl php-mbstring php-xml php-zip
        php-gd php-bcmath php-mysql php-sqlite3 php-intl
        ca-certificates curl wget perl python3 procps
    "
    [ "$CFG_WITH_FPM" = "1" ] && _pkgs="$_pkgs php-fpm"

    # shellcheck disable=SC2086
    if ! try_cmd apt-get $_apt_opts install -y --no-install-recommends $_pkgs; then
        log_warn "Bulk apt-get install failed; retrying package-by-package..."
        for _pkg in $_pkgs php-json; do
            # shellcheck disable=SC2086
            apt-get $_apt_opts install -y --no-install-recommends "$_pkg" >/dev/null 2>&1 || \
                apt-get $_apt_opts install -y --allow-unauthenticated --no-install-recommends "$_pkg" >/dev/null 2>&1 || \
                log_dbg "Skipped unavailable apt package: $_pkg"
        done
    fi
    update-ca-certificates 2>/dev/null || true
    sys_find_existing_php
}

pkg_install_rhel() {
    if [ "$STATE_PKG_MGR" != "microdnf" ]; then
        try_cmd "$STATE_PKG_MGR" install -y epel-release >/dev/null 2>&1 || true
    fi

    _pkgs="
        php-cli php-common php-mbstring php-xml php-gd
        php-bcmath php-mysqlnd php-pdo php-process
        ca-certificates wget perl python3 procps-ng
    "
    [ "$CFG_WITH_FPM" = "1" ] && _pkgs="$_pkgs php-fpm"
    command -v curl >/dev/null 2>&1 || _pkgs="$_pkgs curl"

    # shellcheck disable=SC2086
    if ! try_cmd "$STATE_PKG_MGR" install -y $_pkgs; then
        log_warn "Bulk $STATE_PKG_MGR install failed; retrying package-by-package..."
        for _pkg in $_pkgs; do
            "$STATE_PKG_MGR" install -y "$_pkg" >/dev/null 2>&1 || log_dbg "Skipped unavailable rpm package: $_pkg"
        done
    fi
    for _opt in php-zip php-pecl-zip php-sqlite3 php-pdo_sqlite php-json php-opcache; do
        "$STATE_PKG_MGR" install -y "$_opt" >/dev/null 2>&1 || true
    done
    update-ca-trust 2>/dev/null || true
    sys_find_existing_php
}

pkg_install_arch() {
    try_cmd pacman -Sy --noconfirm >/dev/null 2>&1 || true
    _pkgs="php php-sqlite php-gd ca-certificates curl wget perl python procps-ng"
    [ "$CFG_WITH_FPM" = "1" ] && _pkgs="$_pkgs php-fpm"

    # shellcheck disable=SC2086
    if ! try_cmd pacman -S --noconfirm --needed $_pkgs; then
        for _pkg in $_pkgs; do
            pacman -S --noconfirm --needed "$_pkg" >/dev/null 2>&1 || log_dbg "Skipped arch pkg: $_pkg"
        done
    fi
    sys_find_existing_php
}

pkg_install_suse() {
    try_cmd zypper --non-interactive refresh >/dev/null 2>&1 || true
    _series="php8"
    zypper se -x php8 >/dev/null 2>&1 || _series="php7"

    _pkgs="
        ${_series} ${_series}-cli ${_series}-curl ${_series}-mbstring ${_series}-openssl
        ${_series}-xmlwriter ${_series}-xmlreader ${_series}-dom ${_series}-zip ${_series}-zlib
        ${_series}-gd ${_series}-bcmath ${_series}-mysql ${_series}-sqlite ${_series}-pcntl
        ${_series}-posix ${_series}-sockets ${_series}-phar ${_series}-iconv ${_series}-ctype
        ${_series}-tokenizer ca-certificates curl wget perl python3 procps
    "
    [ "$CFG_WITH_FPM" = "1" ] && _pkgs="$_pkgs ${_series}-fpm"

    for _pkg in $_pkgs; do
        zypper --non-interactive install -y "$_pkg" >/dev/null 2>&1 || log_dbg "Skipped suse pkg: $_pkg"
    done
    sys_find_existing_php
}

pkg_extract_static_archive() {
    _archive="$1"
    _dest_dir="$2"
    _expected_name="${3:-php}"
    _work_dir="${STATE_RUNTIME_DIR}/spc_extract_$$"
    mkdir -p "$_work_dir"

    _magic="$(dd if="$_archive" bs=1 count=4 2>/dev/null || true)"
    if printf '%s' "$_magic" | grep -q 'ELF' 2>/dev/null; then
        cp "$_archive" "${_dest_dir}/${_expected_name}"
        chmod +x "${_dest_dir}/${_expected_name}"
        rm -rf "$_work_dir"
        return 0
    fi

    if try_cmd tar -xzf "$_archive" -C "$_work_dir" 2>/dev/null || try_cmd tar -xf "$_archive" -C "$_work_dir" 2>/dev/null; then
        _copied=0
        for _b in php php-fpm; do
            if [ -f "${_work_dir}/${_b}" ]; then
                cp "${_work_dir}/${_b}" "${_dest_dir}/${_b}"
                chmod +x "${_dest_dir}/${_b}"
                _copied=1
            fi
        done
        rm -rf "$_work_dir"
        [ "$_copied" -eq 1 ] && return 0
    fi
    rm -rf "$_work_dir"
    return 1
}

pkg_fallback_static_php() {
    sys_detect_arch
    case "$STATE_ARCH" in
        x86_64|aarch64) ;;
        *)
            log_err "Static PHP airbag supports x86_64 and aarch64 (detected: $STATE_ARCH)."
            return 1 ;;
    esac

    mkdir -p "$STATE_BIN_DIR" 2>/dev/null || {
        STATE_BIN_DIR="${STATE_RUNTIME_DIR}/bin"
        mkdir -p "$STATE_BIN_DIR"
        PATH="${STATE_BIN_DIR}:${PATH}"
        export PATH
    }

    _target_php="${STATE_BIN_DIR}/php"
    _tmp_dl="${STATE_RUNTIME_DIR}/static_php_$$.pkg"
    register_cleanup "$_tmp_dl"

    _urls=""
    if [ -n "$CFG_STATIC_PHP_URL" ]; then
        _urls="$CFG_STATIC_PHP_URL"
    else
        for _v in 8.3.14 8.3.12 8.2.26; do
            _urls="$_urls https://dl.static-php.dev/static-php-cli/common/php-${_v}-cli-linux-${STATE_ARCH}.tar.gz"
        done
        for _v in 8.3.14 8.2.26; do
            _urls="$_urls https://dl.static-php.dev/static-php-cli/bulk/php-${_v}-cli-linux-${STATE_ARCH}.tar.gz"
        done
    fi

    log_info "Activating Static PHP Binary Airbag for linux/${STATE_ARCH}..."
    for _u in $_urls; do
        log_dbg "Trying static PHP mirror: $_u"
        if net_download "$_u" "$_tmp_dl"; then
            if pkg_extract_static_archive "$_tmp_dl" "$STATE_BIN_DIR" "php"; then
                if "$_target_php" -v >/dev/null 2>&1; then
                    STATE_PHP_BIN="$_target_php"
                    STATE_PROVISION_MODE="static-airbag"
                    rm -f "$_tmp_dl" 2>/dev/null || true
                    if [ "$STATE_UNPRIVILEGED" = "0" ] && [ ! -e /usr/bin/php ]; then
                        ln -sf "$_target_php" /usr/bin/php 2>/dev/null || true
                    fi
                    log_ok "Static PHP binary provisioned at $STATE_PHP_BIN"
                    if [ "$CFG_WITH_FPM" = "1" ] && [ ! -x "${STATE_BIN_DIR}/php-fpm" ] && [ -z "$CFG_STATIC_PHP_URL" ]; then
                        for _fv in 8.3.14 8.2.26; do
                            _furl="https://dl.static-php.dev/static-php-cli/bulk/php-${_fv}-fpm-linux-${STATE_ARCH}.tar.gz"
                            if net_download "$_furl" "$_tmp_dl" && pkg_extract_static_archive "$_tmp_dl" "$STATE_BIN_DIR" "php-fpm"; then
                                log_ok "Static PHP-FPM binary provisioned at ${STATE_BIN_DIR}/php-fpm"
                                rm -f "$_tmp_dl" 2>/dev/null || true
                                break
                            fi
                        done
                    fi
                    return 0
                fi
            fi
        fi
    done

    log_err "All static PHP binary download mirrors failed."
    return 1
}

pkg_provision() {
    if [ "$CFG_FORCE_STATIC" = "1" ]; then
        log_info "Forced static provisioning requested (--force-static)."
        pkg_fallback_static_php || die "Forced static PHP provisioning failed."
        return 0
    fi

    if [ "$STATE_UNPRIVILEGED" = "1" ]; then
        if sys_find_existing_php; then
            STATE_PROVISION_MODE="unprivileged-existing"
            log_ok "Reusing existing PHP binary in unprivileged mode: $STATE_PHP_BIN"
            return 0
        fi
        log_warn "No pre-installed PHP found in PATH; falling back to user-space static PHP binary..."
        pkg_fallback_static_php || die "Cannot provision PHP in unprivileged mode (no existing PHP and static download failed)."
        return 0
    fi

    _pkg_ok=0
    if sys_detect_pkg_manager; then
        case "$STATE_DISTRO" in
            alpine) try_cmd pkg_install_alpine && _pkg_ok=1 || true ;;
            debian) try_cmd pkg_install_debian && _pkg_ok=1 || true ;;
            rhel)   try_cmd pkg_install_rhel   && _pkg_ok=1 || true ;;
            arch)   try_cmd pkg_install_arch   && _pkg_ok=1 || true ;;
            suse)   try_cmd pkg_install_suse   && _pkg_ok=1 || true ;;
        esac
    fi

    if [ "$_pkg_ok" -eq 1 ] && sys_find_existing_php; then
        STATE_PROVISION_MODE="os-package ($STATE_PKG_MGR)"
        sys_ensure_python_symlink
        return 0
    fi

    if sys_find_existing_php; then
        STATE_PROVISION_MODE="existing-binary"
        log_warn "Package manager provisioning incomplete, but working PHP binary exists: $STATE_PHP_BIN"
        sys_ensure_python_symlink
        return 0
    fi

    log_warn "OS package provisioning failed; triggering Static PHP Binary Airbag..."
    pkg_fallback_static_php || die "All PHP provisioning strategies (OS package & static airbag) failed."
    sys_ensure_python_symlink
}

# [5] Dynamic PHP Configuration, TLS CA Introspection, Router & Composer
# Query 'php --ini' directly; generate smart CLI router when --router is requested.
ini_detect_ca_bundle() {
    STATE_CA_FILE=""
    for _ca in \
        /etc/ssl/certs/ca-certificates.crt \
        /etc/pki/tls/certs/ca-bundle.crt \
        /etc/ssl/ca-bundle.pem \
        /etc/ssl/cert.pem \
        /etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem; do
        if [ -f "$_ca" ] && [ -r "$_ca" ]; then
            STATE_CA_FILE="$_ca"
            log_dbg "Detected TLS CA bundle: $STATE_CA_FILE"
            return 0
        fi
    done
    log_warn "No readable TLS CA bundle found on disk; HTTPS verification may fail."
}

ini_introspect_dirs() {
    STATE_INI_DIR=""
    STATE_FPM_INI_DIR=""
    STATE_CUSTOM_INI_FILE=""

    if [ "$STATE_UNPRIVILEGED" = "1" ] || [ "$STATE_PROVISION_MODE" = "static-airbag" ]; then
        STATE_CUSTOM_INI_FILE="${STATE_RUNTIME_DIR}/php_autonomous_${CFG_PORT}.ini"
        return 0
    fi

    _scan_line="$("$STATE_PHP_BIN" --ini 2>/dev/null | sed -n 's/^Scan for additional \.ini files in:[[:space:]]*//p' | head -n 1 || true)"
    _primary_dir="${_scan_line%%:*}"

    if [ -n "$_primary_dir" ] && [ "$_primary_dir" != "(none)" ] && [ -d "$_primary_dir" ] && [ -w "$_primary_dir" ]; then
        STATE_INI_DIR="$_primary_dir"
        log_dbg "Introspected writable CLI conf.d: $STATE_INI_DIR"
    else
        log_warn "PHP scan dir unavailable or read-only ('${_primary_dir:-none}'); using standalone INI fallback."
        STATE_CUSTOM_INI_FILE="${STATE_RUNTIME_DIR}/php_autonomous_${CFG_PORT}.ini"
    fi

    case "$STATE_INI_DIR" in
        */cli/conf.d)
            _fpm_cand="$(printf '%s' "$STATE_INI_DIR" | sed 's|/cli/conf\.d$|/fpm/conf\.d|')"
            [ -d "$_fpm_cand" ] && [ -w "$_fpm_cand" ] && STATE_FPM_INI_DIR="$_fpm_cand" || true
            ;;
    esac
}

ini_render_content() {
    _target_file="$1"
    cat << INI > "$_target_file"
display_errors = On
display_startup_errors = On
error_reporting = E_ALL
log_errors = On
error_log = ${CFG_ERR_LOG}
memory_limit = ${CFG_MEM_LIMIT}
upload_max_filesize = 100M
post_max_size = 100M
max_execution_time = 300
max_input_vars = 5000
allow_url_fopen = On
variables_order = "EGPCS"
date.timezone = UTC
session.save_path = "${STATE_SESSION_DIR}"
disable_functions =
INI
    if [ -n "$STATE_CA_FILE" ]; then
        cat << CA_INI >> "$_target_file"
openssl.cafile = "${STATE_CA_FILE}"
curl.cainfo = "${STATE_CA_FILE}"
CA_INI
    fi
}

ini_enable_arch_extensions() {
    [ "$STATE_UNPRIVILEGED" = "0" ] && [ "$STATE_DISTRO" = "arch" ] || return 0
    _main_ini="$("$STATE_PHP_BIN" --ini 2>/dev/null | sed -n 's/^Loaded Configuration File:[[:space:]]*//p' | head -n 1 || true)"
    [ -n "$_main_ini" ] && [ -f "$_main_ini" ] && [ -w "$_main_ini" ] || return 0
    for _ext in curl iconv mbstring openssl pdo_mysql mysqli pdo_sqlite sqlite3 zip gd bcmath sockets posix; do
        sed -i "s|^;[[:space:]]*extension=${_ext}|extension=${_ext}|g" "$_main_ini" 2>/dev/null || true
    done
}

ini_apply_all() {
    ini_detect_ca_bundle
    ini_enable_arch_extensions
    ini_introspect_dirs

    if [ -n "$STATE_INI_DIR" ]; then
        _cli_ini="${STATE_INI_DIR}/99-autonomous.ini"
        rm -f "${STATE_INI_DIR}/99-custom.ini" 2>/dev/null || true
        log_info "Writing CLI PHP config: $_cli_ini"
        ini_render_content "$_cli_ini"
    elif [ -n "$STATE_CUSTOM_INI_FILE" ]; then
        log_info "Writing standalone PHP config: $STATE_CUSTOM_INI_FILE"
        ini_render_content "$STATE_CUSTOM_INI_FILE"
    fi

    if [ -n "$STATE_FPM_INI_DIR" ]; then
        _fpm_ini="${STATE_FPM_INI_DIR}/99-autonomous.ini"
        rm -f "${STATE_FPM_INI_DIR}/99-custom.ini" 2>/dev/null || true
        log_info "Writing FPM PHP config: $_fpm_ini"
        ini_render_content "$_fpm_ini"
    fi
}

router_generate_script() {
    [ "$CFG_USE_ROUTER" = "1" ] && [ "$STATE_RUN_BUILTIN" = "1" ] || return 0
    log_info "Generating CLI smart router script: $STATE_ROUTER_FILE"
    cat << 'ROUTER' > "$STATE_ROUTER_FILE"
<?php
$docroot = rtrim($_SERVER['DOCUMENT_ROOT'] ?? getcwd(), '/');
$uri = rawurldecode(parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH) ?: '/');
$candidate = realpath($docroot . '/' . ltrim($uri, '/'));

if ($candidate !== false && strpos($candidate, realpath($docroot) ?: $docroot) === 0) {
    if (is_dir($candidate)) {
        foreach (['index.php', 'index.html', 'index.htm'] as $idx) {
            if (is_file($candidate . '/' . $idx)) {
                $candidate = $candidate . '/' . $idx;
                break;
            }
        }
    }
    if (is_file($candidate)) {
        $ext = strtolower(pathinfo($candidate, PATHINFO_EXTENSION));
        if ($ext === 'php') {
            chdir(dirname($candidate));
            require $candidate;
            return true;
        }
        $customMimes = [
            'mjs'   => 'application/javascript; charset=utf-8',
            'cjs'   => 'application/javascript; charset=utf-8',
            'js'    => 'application/javascript; charset=utf-8',
            'wasm'  => 'application/wasm',
            'svg'   => 'image/svg+xml',
            'json'  => 'application/json; charset=utf-8',
            'map'   => 'application/json; charset=utf-8',
            'css'   => 'text/css; charset=utf-8',
            'woff2' => 'font/woff2',
        ];
        if (isset($customMimes[$ext])) {
            header('Content-Type: ' . $customMimes[$ext]);
            header('Content-Length: ' . filesize($candidate));
            readfile($candidate);
            return true;
        }
        return false;
    }
}

$front = $docroot . '/index.php';
if (is_file($front)) {
    chdir($docroot);
    $_SERVER['SCRIPT_NAME'] = '/index.php';
    $_SERVER['SCRIPT_FILENAME'] = $front;
    require $front;
    return true;
}

http_response_code(404);
header('Content-Type: text/plain; charset=utf-8');
echo "404 Not Found: " . htmlspecialchars($uri, ENT_QUOTES, 'UTF-8') . "\n";
return true;
ROUTER
}

composer_provision() {
    [ "$CFG_INSTALL_COMPOSER" = "1" ] || return 0
    if command -v composer >/dev/null 2>&1; then
        log_ok "Composer already installed: $(command -v composer)"
        return 0
    fi
    log_info "Installing Composer to ${STATE_BIN_DIR}/composer..."
    _tmp_inst="${STATE_RUNTIME_DIR}/composer-setup-$$.php"
    register_cleanup "$_tmp_inst"

    net_download "https://getcomposer.org/installer" "$_tmp_inst" || die "Failed to download Composer installer."
    mkdir -p "$STATE_BIN_DIR"
    if [ -n "$STATE_CUSTOM_INI_FILE" ]; then
        "$STATE_PHP_BIN" -c "$STATE_CUSTOM_INI_FILE" "$_tmp_inst" --install-dir="$STATE_BIN_DIR" --filename=composer
    else
        "$STATE_PHP_BIN" "$_tmp_inst" --install-dir="$STATE_BIN_DIR" --filename=composer
    fi
    rm -f "$_tmp_inst"
}

# [6] Port Arbitrator, Built-in Server, Autonomous PHP-FPM & Self-Healing Watchdog
# Manage TCP/Unix socket hygiene, zombie-aware PID checks, and self-healing supervision.
proc_connect_host() {
    case "$1" in
        0.0.0.0) printf '127.0.0.1' ;;
        ::|'[::]') printf '::1' ;;
        *) printf '%s' "$1" ;;
    esac
}

# Cross-UID & zombie-aware liveness check: kill -0 fails with EPERM across UIDs, so verify /proc/<pid>/status first.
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
    _chk_host="$(proc_connect_host "${1:-$CFG_HOST}")"
    _chk_port="${2:-$CFG_PORT}"

    if [ -n "$STATE_PHP_BIN" ] && [ -x "$STATE_PHP_BIN" ]; then
        if "$STATE_PHP_BIN" -r '
            $h = $argv[1]; $p = $argv[2];
            $t = (strpos($h, ":") !== false && $h[0] !== "[") ? "[$h]:$p" : "$h:$p";
            $s = @stream_socket_client("tcp://$t", $e, $m, 0.25);
            if ($s) { fclose($s); exit(0); }
            exit(1);
        ' "$_chk_host" "$_chk_port" >/dev/null 2>&1; then
            return 0
        fi
    fi

    if command -v python3 >/dev/null 2>&1; then
        if python3 -c "import socket,sys; h,p=sys.argv[1],int(sys.argv[2]); fam=socket.AF_INET6 if ':' in h else socket.AF_INET; s=socket.socket(fam,socket.SOCK_STREAM); s.settimeout(0.25); rc=s.connect_ex((h.strip('[]'),p)); s.close(); sys.exit(0 if rc==0 else 1)" "$_chk_host" "$_chk_port" >/dev/null 2>&1; then
            return 0
        fi
    fi

    if command -v ss >/dev/null 2>&1; then
        ss -H -ltn 2>/dev/null | awk '{print $4}' | grep -Eq "(^|:|\])${_chk_port}$" && return 0
    elif command -v netstat >/dev/null 2>&1; then
        netstat -ltn 2>/dev/null | awk '{print $4}' | grep -Eq "(^|:|\])${_chk_port}$" && return 0
    fi
    return 1
}

proc_is_unix_socket_busy() {
    _sock="$1"
    [ -S "$_sock" ] || return 1
    if [ -n "$STATE_PHP_BIN" ] && [ -x "$STATE_PHP_BIN" ]; then
        "$STATE_PHP_BIN" -r '
            $s = @stream_socket_client("unix://" . $argv[1], $e, $m, 0.25);
            if ($s) { fclose($s); exit(0); }
            exit(1);
        ' "$_sock" >/dev/null 2>&1 && return 0
    fi
    if command -v python3 >/dev/null 2>&1; then
        python3 -c "import socket,sys; s=socket.socket(socket.AF_UNIX,socket.SOCK_STREAM); s.settimeout(0.25); s.connect(sys.argv[1]); s.close()" "$_sock" >/dev/null 2>&1 && return 0
    fi
    return 1
}

proc_describe_port_owner() {
    _p="${1:-$CFG_PORT}"
    if command -v ss >/dev/null 2>&1; then
        _owner="$(ss -H -ltnp 2>/dev/null | grep -E "(:|\])${_p}[[:space:]]" | sed -n 's/.*users:(("\([^"]*\)".*pid=\([0-9]*\).*/\1 (PID \2)/p' | head -n 1 || true)"
        [ -n "$_owner" ] && { printf '%s' "$_owner"; return 0; }
    fi
    if command -v lsof >/dev/null 2>&1; then
        _owner="$(lsof -nP -iTCP:"$_p" -sTCP:LISTEN 2>/dev/null | awk 'NR==2 {print $1 " (PID " $2 ")"}' || true)"
        [ -n "$_owner" ] && { printf '%s' "$_owner"; return 0; }
    fi
    if command -v netstat >/dev/null 2>&1; then
        _owner="$(netstat -ltnp 2>/dev/null | grep -E "(:|\])${_p}[[:space:]]" | awk '{print $7}' | head -n 1 || true)"
        [ -n "$_owner" ] && [ "$_owner" != "-" ] && { printf '%s' "$_owner"; return 0; }
    fi
    printf 'unknown process'
}

proc_read_alive_pid() {
    _pf="$1"
    if [ -n "$_pf" ] && [ -f "$_pf" ]; then
        _pid="$(cat "$_pf" 2>/dev/null || true)"
        if proc_is_pid_alive "$_pid"; then
            printf '%s\n' "$_pid"
            return 0
        fi
    fi
    return 1
}

proc_terminate_pids() {
    _pids="$1"
    [ -n "$_pids" ] || return 0
    _my_uid="$(id -u)"

    # Deduplicate PID list and verify signal permissions upfront when unprivileged
    _uniq_pids=""
    for _tp in $_pids; do
        is_uint "$_tp" || continue
        case " $_uniq_pids " in *" $_tp "*) continue ;; esac
        if [ "$_my_uid" -ne 0 ] && proc_is_pid_alive "$_tp"; then
            _owner_uid="$(proc_pid_owner_uid "$_tp")"
            if [ -n "$_owner_uid" ] && [ "$_owner_uid" != "$_my_uid" ]; then
                log_err "Permission denied: PID $_tp is owned by UID $_owner_uid (current UID $_my_uid). Re-run with sudo."
                return 1
            fi
        fi
        _uniq_pids="$_uniq_pids $_tp"
    done
    [ -n "$_uniq_pids" ] || return 0

    log_dbg "Sending SIGTERM to PID(s):$_uniq_pids"
    for _tp in $_uniq_pids; do
        kill "$_tp" 2>/dev/null || true
    done

    _try=0
    while [ "$_try" -lt 10 ]; do
        _alive=""
        for _tp in $_uniq_pids; do
            proc_is_pid_alive "$_tp" && _alive="$_alive $_tp" || true
        done
        [ -z "$_alive" ] && return 0
        sleep_brief
        _try=$((_try + 1))
    done

    if [ -n "${_alive:-}" ]; then
        log_warn "Force-killing unresponsive PID(s):$_alive"
        for _tp in $_alive; do
            kill -9 "$_tp" 2>/dev/null || true
        done
        sleep_brief
    fi

    for _tp in $_uniq_pids; do
        if proc_is_pid_alive "$_tp"; then
            log_err "Failed to terminate PID $_tp (still alive after SIGKILL)."
            return 1
        fi
    done
    return 0
}

proc_match_php_listener_pids() {
    _p="${1:-$CFG_PORT}"
    for _proc_dir in /proc/[0-9]*; do
        [ -s "${_proc_dir}/cmdline" ] || continue
        _cand_pid="${_proc_dir#/proc/}"
        [ "$_cand_pid" != "$$" ] || continue
        [ "$STATE_UNPRIVILEGED" = "1" ] && [ ! -O "$_proc_dir" ] && continue
        _cmd="$(tr '\000' ' ' < "${_proc_dir}/cmdline" 2>/dev/null || true)"
        case "$_cmd" in
            *" -S "*":${_p} "*|*" -S "*":${_p}")
                proc_is_pid_alive "$_cand_pid" && printf '%s\n' "$_cand_pid" || true ;;
        esac
    done
}

proc_match_fpm_pids() {
    _conf_match="$1"
    [ -n "$_conf_match" ] || return 0
    for _proc_dir in /proc/[0-9]*; do
        [ -s "${_proc_dir}/cmdline" ] || continue
        _cand_pid="${_proc_dir#/proc/}"
        [ "$_cand_pid" != "$$" ] || continue
        [ "$STATE_UNPRIVILEGED" = "1" ] && [ ! -O "$_proc_dir" ] && continue
        _cmd="$(tr '\000' ' ' < "${_proc_dir}/cmdline" 2>/dev/null || true)"
        case "$_cmd" in
            *"php-fpm"*|*"php8"*"-fpm"*|*"php7"*"-fpm"*)
                case "$_cmd" in
                    *"$_conf_match"*)
                        proc_is_pid_alive "$_cand_pid" && printf '%s\n' "$_cand_pid" || true ;;
                esac
                ;;
        esac
    done
}

proc_match_watchdog_pids() {
    _wd_script="$1"
    [ -n "$_wd_script" ] || return 0
    for _proc_dir in /proc/[0-9]*; do
        [ -s "${_proc_dir}/cmdline" ] || continue
        _cand_pid="${_proc_dir#/proc/}"
        [ "$_cand_pid" != "$$" ] || continue
        [ "$STATE_UNPRIVILEGED" = "1" ] && [ ! -O "$_proc_dir" ] && continue
        _cmd="$(tr '\000' ' ' < "${_proc_dir}/cmdline" 2>/dev/null || true)"
        case "$_cmd" in
            *"$_wd_script"*)
                proc_is_pid_alive "$_cand_pid" && printf '%s\n' "$_cand_pid" || true ;;
        esac
    done
}

# Locate PID across both current runtime dir (/tmp/php_rt_<uid>) and global root runtime dir (/tmp).
proc_find_managed_pids_for_file() {
    _base_name="${1##*/}"
    _found_pids=""
    for _dir in "$STATE_RUNTIME_DIR" /tmp; do
        _cand_pf="${_dir}/${_base_name}"
        if _ap="$(proc_read_alive_pid "$_cand_pf")"; then
            case " $_found_pids " in
                *" $_ap "*) ;;
                *) _found_pids="$_found_pids $_ap" ;;
            esac
        fi
    done
    if [ -n "$_found_pids" ]; then
        printf '%s\n' "${_found_pids# }"
        return 0
    fi
    return 1
}

proc_remove_runtime_artifact() {
    _art_name="${1##*/}"
    for _dir in "$STATE_RUNTIME_DIR" /tmp; do
        rm -f "${_dir}/${_art_name}" 2>/dev/null || true
    done
}

proc_stop_existing() {
    _stop_rc=0

    # 1. Stop watchdog supervisor FIRST so it does not respawn servers during shutdown.
    _wd_targets=""
    if _wpids="$(proc_find_managed_pids_for_file "$STATE_WATCHDOG_PID_FILE")"; then
        _wd_targets="$_wpids"
    fi
    for _wdir in "$STATE_RUNTIME_DIR" /tmp; do
        _wscan="$(proc_match_watchdog_pids "${_wdir}/php_watchdog_${CFG_PORT}.sh" | tr '\n' ' ' || true)"
        [ -n "$_wscan" ] && _wd_targets="$_wd_targets $_wscan"
    done
    if [ -n "$_wd_targets" ]; then
        log_info "Stopping watchdog supervisor on port ${CFG_PORT}..."
        if proc_terminate_pids "$_wd_targets"; then
            proc_remove_runtime_artifact "$STATE_WATCHDOG_PID_FILE"
            proc_remove_runtime_artifact "$STATE_WATCHDOG_SCRIPT"
        else
            _stop_rc=1
        fi
    else
        proc_remove_runtime_artifact "$STATE_WATCHDOG_PID_FILE"
        proc_remove_runtime_artifact "$STATE_WATCHDOG_SCRIPT"
    fi

    # 2. Stop managed CLI server on HOST:PORT
    _cli_targets=""
    if _rpids="$(proc_find_managed_pids_for_file "$CFG_PID_FILE")"; then
        _cli_targets="$_rpids"
    fi
    _scanned="$(proc_match_php_listener_pids "$CFG_PORT" | tr '\n' ' ' || true)"
    [ -n "$_scanned" ] && _cli_targets="$_cli_targets $_scanned"

    if [ -n "$_cli_targets" ]; then
        log_info "Stopping existing PHP CLI server on ${CFG_HOST}:${CFG_PORT}..."
        if proc_terminate_pids "$_cli_targets"; then
            proc_remove_runtime_artifact "$CFG_PID_FILE"
        else
            _stop_rc=1
        fi
    else
        if command -v pkill >/dev/null 2>&1; then
            if [ "$STATE_UNPRIVILEGED" = "1" ]; then
                pkill -u "$(id -u)" -f " -S ${CFG_HOST}:${CFG_PORT}" 2>/dev/null || true
            else
                pkill -f " -S ${CFG_HOST}:${CFG_PORT}" 2>/dev/null || true
            fi
        fi
        proc_remove_runtime_artifact "$CFG_PID_FILE"
    fi

    # 3. Stop managed PHP-FPM daemon
    _fpm_targets=""
    if _fpids="$(proc_find_managed_pids_for_file "$STATE_FPM_PID_FILE")"; then
        _fpm_targets="$_fpids"
    fi
    if [ -n "$STATE_FPM_CONF_FILE" ]; then
        _conf_base="${STATE_FPM_CONF_FILE##*/}"
        for _fdir in "$STATE_RUNTIME_DIR" /tmp; do
            _fscan="$(proc_match_fpm_pids "${_fdir}/${_conf_base}" | tr '\n' ' ' || true)"
            [ -n "$_fscan" ] && _fpm_targets="$_fpm_targets $_fscan"
        done
    fi
    if [ -n "$_fpm_targets" ]; then
        log_info "Stopping existing managed PHP-FPM daemon ($STATE_FPM_LISTEN_TARGET)..."
        if proc_terminate_pids "$_fpm_targets"; then
            proc_remove_runtime_artifact "$STATE_FPM_PID_FILE"
        else
            _stop_rc=1
        fi
    else
        proc_remove_runtime_artifact "$STATE_FPM_PID_FILE"
    fi

    if [ "$_stop_rc" -eq 0 ] && [ "$STATE_FPM_LISTEN_MODE" = "unix" ] && [ -S "$STATE_FPM_LISTEN_TARGET" ]; then
        if ! proc_is_unix_socket_busy "$STATE_FPM_LISTEN_TARGET"; then
            rm -f "$STATE_FPM_LISTEN_TARGET" 2>/dev/null || true
        fi
    fi

    return "$_stop_rc"
}

proc_arbitrate_port() {
    proc_stop_existing

    _need_tcp="0"
    _tcp_host="$CFG_HOST"
    _tcp_port="$CFG_PORT"

    if [ "$STATE_RUN_BUILTIN" = "1" ]; then
        _need_tcp="1"
    elif [ "$CFG_WITH_FPM" = "1" ] && [ "$STATE_FPM_LISTEN_MODE" = "tcp" ]; then
        _need_tcp="1"
        _tcp_host="${STATE_FPM_LISTEN_TARGET%:*}"
        _tcp_port="${STATE_FPM_LISTEN_TARGET##*:}"
    fi

    [ "$_need_tcp" = "1" ] || return 0
    if ! proc_is_port_busy "$_tcp_host" "$_tcp_port"; then
        return 0
    fi

    _occupant="$(proc_describe_port_owner "$_tcp_port")"
    if [ "$CFG_AUTO_PORT" != "1" ]; then
        die "TCP address ${_tcp_host}:${_tcp_port} is occupied by ${_occupant}. Free it or pass --auto-port."
    fi

    log_warn "Port ${_tcp_port} occupied by ${_occupant}; searching next free port (--auto-port)..."
    _cand_port=$((_tcp_port + 1))
    _max_port=$((_tcp_port + 50))
    [ "$_max_port" -gt 65535 ] && _max_port=65535

    while [ "$_cand_port" -le "$_max_port" ]; do
        if ! proc_is_port_busy "$_tcp_host" "$_cand_port"; then
            CFG_PORT="$_cand_port"
            if [ "$CFG_WITH_FPM" = "1" ] && [ "$STATE_FPM_LISTEN_MODE" = "tcp" ]; then
                CFG_FPM_LISTEN="${_tcp_host}:${_cand_port}"
            fi
            sys_refresh_port_paths
            log_ok "Auto-selected free TCP port: ${_tcp_host}:${_cand_port}"
            return 0
        fi
        _cand_port=$((_cand_port + 1))
    done

    die "Unable to find a free TCP port between $_tcp_port and $_max_port."
}

fpm_find_binary() {
    STATE_FPM_BIN=""
    _mm="$("$STATE_PHP_BIN" -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;' 2>/dev/null || true)"
    _mn="$(printf '%s' "$_mm" | tr -d '.')"

    _cands="
        ${STATE_BIN_DIR}/php-fpm
        php-fpm${_mm} php-fpm${_mn} php${_mn}-fpm php${_mm}-fpm php-fpm
        /usr/sbin/php-fpm${_mm} /usr/sbin/php-fpm${_mn} /usr/sbin/php-fpm
        /usr/bin/php-fpm${_mm} /usr/bin/php-fpm${_mn} /usr/bin/php-fpm
        php-fpm85 php-fpm84 php-fpm83 php-fpm82 php-fpm81 php-fpm8.4 php-fpm8.3 php-fpm8.2 php-fpm8.1 php-fpm7.4
        /usr/sbin/php-fpm84 /usr/sbin/php-fpm83 /usr/sbin/php-fpm82 /usr/sbin/php-fpm81
        /usr/sbin/php-fpm8.4 /usr/sbin/php-fpm8.3 /usr/sbin/php-fpm8.2 /usr/sbin/php-fpm8.1 /usr/sbin/php-fpm7.4
    "
    for _fc in $_cands; do
        if command -v "$_fc" >/dev/null 2>&1; then
            _fres="$(command -v "$_fc")"
            if "$_fres" -v >/dev/null 2>&1; then
                STATE_FPM_BIN="$_fres"
                log_info "Detected PHP-FPM binary: $STATE_FPM_BIN"
                return 0
            fi
        fi
    done
    return 1
}

fpm_user_can_traverse() {
    _t_user="$1"
    _t_dir="$2"
    [ -n "$_t_user" ] && [ -d "$_t_dir" ] || return 1
    if [ -n "$STATE_PHP_BIN" ] && [ -x "$STATE_PHP_BIN" ]; then
        "$STATE_PHP_BIN" -r '
            $u = posix_getpwnam($argv[1]);
            $p = realpath($argv[2]);
            if (!$u || !$p) exit(1);
            $uid = $u["uid"]; $gid = $u["gid"];
            if ($uid === 0) exit(0);
            $cur = $p;
            while ($cur !== "" && $cur !== "/") {
                $st = @stat($cur);
                if (!$st) exit(1);
                $m = $st["mode"];
                if ($st["uid"] === $uid) { if (!($m & 0100)) exit(1); }
                elseif ($st["gid"] === $gid) { if (!($m & 0010)) exit(1); }
                else { if (!($m & 0001)) exit(1); }
                $parent = dirname($cur);
                if ($parent === $cur) break;
                $cur = $parent;
            }
            exit(0);
        ' "$_t_user" "$_t_dir" >/dev/null 2>&1 && return 0
        # If posix extension isn't loaded, fall through to su/stat check
        "$STATE_PHP_BIN" -r 'exit(function_exists("posix_getpwnam") ? 0 : 2);' >/dev/null 2>&1 && return 1
    fi
    if command -v su >/dev/null 2>&1; then
        su -s /bin/sh "$_t_user" -c "test -x '$_t_dir' && test -r '$_t_dir'" >/dev/null 2>&1 && return 0 || return 1
    fi
    return 0
}

fpm_detect_pool_user() {
    STATE_FPM_USER=""
    STATE_FPM_GROUP=""
    if [ "$STATE_UNPRIVILEGED" = "1" ]; then
        return 0
    fi

    _cand_user=""
    for _u in www-data nginx apache http nobody; do
        if id "$_u" >/dev/null 2>&1; then
            _cand_user="$_u"
            break
        fi
    done

    if [ -n "$_cand_user" ] && [ -d "$CFG_DOCROOT" ]; then
        if ! fpm_user_can_traverse "$_cand_user" "$CFG_DOCROOT"; then
            # Standard web user cannot traverse docroot (e.g., inside /home/<user> 0700 or /root 0700).
            # Match FPM pool user to docroot owner!
            _doc_owner="$(ls -ld "$CFG_DOCROOT" 2>/dev/null | awk '{print $3}' || true)"
            if [ -n "$_doc_owner" ] && [ "$_doc_owner" != "root" ] && id "$_doc_owner" >/dev/null 2>&1; then
                log_info "Auto-aligning FPM pool user to docroot owner '$_doc_owner' (standard user '$_cand_user' lacks traverse permission on $CFG_DOCROOT)"
                STATE_FPM_USER="$_doc_owner"
                STATE_FPM_GROUP="$(id -gn "$_doc_owner" 2>/dev/null || printf '%s' "$_doc_owner")"
                return 0
            elif [ "$_doc_owner" = "root" ]; then
                log_warn "Docroot '$CFG_DOCROOT' is inside root-restricted path; running isolated FPM pool as root (-R) to prevent 'Primary script unknown'."
                STATE_FPM_USER=""
                STATE_FPM_GROUP=""
                return 0
            fi
        fi
    fi

    if [ -n "$_cand_user" ]; then
        STATE_FPM_USER="$_cand_user"
        STATE_FPM_GROUP="$(id -gn "$_cand_user" 2>/dev/null || printf '%s' "$_cand_user")"
        log_dbg "Selected FPM worker user:group -> ${STATE_FPM_USER}:${STATE_FPM_GROUP}"
    fi
}

fpm_generate_config() {
    fpm_detect_pool_user

    if [ "$STATE_FPM_LISTEN_MODE" = "unix" ]; then
        _sock_dir="$(dirname "$STATE_FPM_LISTEN_TARGET")"
        if ! mkdir -p "$_sock_dir" 2>/dev/null; then
            _fallback_sock="${STATE_RUNTIME_DIR}/php-fpm-${CFG_PORT}.sock"
            log_warn "Cannot create socket directory '$_sock_dir'; falling back to '$_fallback_sock'."
            CFG_FPM_LISTEN="$_fallback_sock"
            sys_refresh_port_paths
            mkdir -p "$(dirname "$STATE_FPM_LISTEN_TARGET")"
        fi
        if proc_is_unix_socket_busy "$STATE_FPM_LISTEN_TARGET"; then
            die "Unix socket '$STATE_FPM_LISTEN_TARGET' is already actively listening (foreign FPM instance)."
        fi
        rm -f "$STATE_FPM_LISTEN_TARGET" 2>/dev/null || true
    fi

    _max_children="$CFG_WORKERS"
    [ "$_max_children" -lt 2 ] && _max_children=2
    _start_srv=$(( (_max_children + 1) / 2 ))
    [ "$_start_srv" -lt 1 ] && _start_srv=1
    _min_spare=1
    _max_spare="$_max_children"

    log_info "Generating isolated PHP-FPM config: $STATE_FPM_CONF_FILE (listen: $STATE_FPM_LISTEN_TARGET)"
    cat << FPMCONF > "$STATE_FPM_CONF_FILE"
[global]
pid = ${STATE_FPM_PID_FILE}
error_log = ${STATE_FPM_LOG_FILE}
daemonize = yes
log_level = notice

[autonomous]
listen = ${STATE_FPM_LISTEN_TARGET}
pm = dynamic
pm.max_children = ${_max_children}
pm.start_servers = ${_start_srv}
pm.min_spare_servers = ${_min_spare}
pm.max_spare_servers = ${_max_spare}
clear_env = no
catch_workers_output = yes
ping.path = /__fpm_ping
ping.response = pong
php_admin_value[error_log] = ${CFG_ERR_LOG}
php_admin_flag[log_errors] = on
php_value[memory_limit] = ${CFG_MEM_LIMIT}
php_value[upload_max_filesize] = 100M
php_value[post_max_size] = 100M
php_value[max_execution_time] = 300
php_value[max_input_vars] = 5000
php_value[session.save_path] = ${STATE_SESSION_DIR}
php_value[date.timezone] = UTC
FPMCONF

    if [ "$STATE_UNPRIVILEGED" = "0" ] && [ -n "$STATE_FPM_USER" ]; then
        cat << FPMUSER >> "$STATE_FPM_CONF_FILE"
user = ${STATE_FPM_USER}
group = ${STATE_FPM_GROUP}
FPMUSER
        if [ "$STATE_FPM_LISTEN_MODE" = "unix" ]; then
            cat << FPMSOCK >> "$STATE_FPM_CONF_FILE"
listen.owner = ${STATE_FPM_USER}
listen.group = ${STATE_FPM_GROUP}
listen.mode = 0666
FPMSOCK
        fi
    elif [ "$STATE_FPM_LISTEN_MODE" = "unix" ]; then
        printf 'listen.mode = 0666\n' >> "$STATE_FPM_CONF_FILE"
    fi

    if [ -n "$STATE_CA_FILE" ]; then
        cat << FPMCA >> "$STATE_FPM_CONF_FILE"
php_value[openssl.cafile] = ${STATE_CA_FILE}
php_value[curl.cainfo] = ${STATE_CA_FILE}
FPMCA
    fi
}

fpm_build_flags() {
    _fa="--fpm-config $STATE_FPM_CONF_FILE"
    [ -n "$STATE_CUSTOM_INI_FILE" ] && _fa="-c $STATE_CUSTOM_INI_FILE $_fa"
    if [ "$STATE_UNPRIVILEGED" = "0" ] && [ -z "$STATE_FPM_USER" ]; then
        _fa="-R $_fa"
    fi
    printf '%s' "$_fa"
}

fpm_start_daemon() {
    fpm_find_binary || die "PHP-FPM binary not found despite --fpm flag. Verify repository or static FPM availability."
    fpm_generate_config

    _fpm_args="$(fpm_build_flags)"
    # shellcheck disable=SC2086
    if ! try_cmd "$STATE_FPM_BIN" -t $_fpm_args >/dev/null 2>&1; then
        log_err "PHP-FPM configuration test (-t) failed:"
        # shellcheck disable=SC2086
        "$STATE_FPM_BIN" -t $_fpm_args >&2 || true
        exit 1
    fi

    log_info "Starting autonomous PHP-FPM daemon on ${STATE_FPM_LISTEN_TARGET}..."
    # shellcheck disable=SC2086
    if ! try_cmd "$STATE_FPM_BIN" -D $_fpm_args >>"$STATE_FPM_LOG_FILE" 2>&1; then
        # shellcheck disable=SC2086
        nohup "$STATE_FPM_BIN" -F $_fpm_args >>"$STATE_FPM_LOG_FILE" 2>&1 &
        printf '%s\n' "$!" > "$STATE_FPM_PID_FILE"
    fi

    _w=0
    while [ "$_w" -lt 15 ]; do
        if STATE_FPM_PID="$(proc_read_alive_pid "$STATE_FPM_PID_FILE")"; then
            if [ "$STATE_FPM_LISTEN_MODE" = "unix" ] && proc_is_unix_socket_busy "$STATE_FPM_LISTEN_TARGET"; then
                return 0
            elif [ "$STATE_FPM_LISTEN_MODE" = "tcp" ]; then
                _fh="${STATE_FPM_LISTEN_TARGET%:*}"
                _fp="${STATE_FPM_LISTEN_TARGET##*:}"
                if proc_is_port_busy "$_fh" "$_fp"; then
                    return 0
                fi
            fi
        fi
        sleep_brief
        _w=$((_w + 1))
    done

    log_err "PHP-FPM failed to start or bind socket ($STATE_FPM_LISTEN_TARGET). Log ($STATE_FPM_LOG_FILE):"
    cat "$STATE_FPM_LOG_FILE" >&2 2>/dev/null || true
    exit 1
}

proc_start_builtin() {
    [ "$STATE_RUN_BUILTIN" = "1" ] || return 0
    router_generate_script

    log_info "Starting PHP built-in server (${CFG_HOST}:${CFG_PORT}, workers=${CFG_WORKERS}, router=${CFG_USE_ROUTER})..."
    set -- -S "${CFG_HOST}:${CFG_PORT}" -t "$CFG_DOCROOT"
    [ -n "$STATE_CUSTOM_INI_FILE" ] && set -- -c "$STATE_CUSTOM_INI_FILE" "$@"
    [ "$CFG_USE_ROUTER" = "1" ] && [ -f "$STATE_ROUTER_FILE" ] && set -- "$@" "$STATE_ROUTER_FILE"

    PHP_CLI_SERVER_WORKERS="$CFG_WORKERS" \
        nohup "$STATE_PHP_BIN" "$@" > "$CFG_LOG_FILE" 2>&1 &
    STATE_SERVER_PID=$!
    printf '%s\n' "$STATE_SERVER_PID" > "$CFG_PID_FILE"

    _w=0
    while [ "$_w" -lt 15 ]; do
        if ! proc_is_pid_alive "$STATE_SERVER_PID"; then
            break
        fi
        if proc_is_port_busy "$CFG_HOST" "$CFG_PORT"; then
            return 0
        fi
        sleep_brief
        _w=$((_w + 1))
    done
}

watchdog_start_daemon() {
    [ "$CFG_WATCHDOG" = "1" ] || return 0
    log_info "Starting self-healing background watchdog ($STATE_WATCHDOG_PID_FILE)..."

    _fpm_flags=""
    [ "$CFG_WITH_FPM" = "1" ] && _fpm_flags="$(fpm_build_flags)"

    cat << WDSCRIPT > "$STATE_WATCHDOG_SCRIPT"
#!/bin/sh
# Auto-generated watchdog supervisor for setup-php.sh (port ${CFG_PORT})
trap 'exit 0' INT TERM

wd_pid_alive() {
    [ -n "\$1" ] && kill -0 "\$1" 2>/dev/null || return 1
    if [ -r "/proc/\$1/status" ]; then
        grep -Eq '^State:[[:space:]]+Z' "/proc/\$1/status" 2>/dev/null && return 1
    fi
    return 0
}

while :; do
    sleep 2
    if [ "${STATE_RUN_BUILTIN}" = "1" ]; then
        _cpid=""
        [ -f "${CFG_PID_FILE}" ] && _cpid="\$(cat "${CFG_PID_FILE}" 2>/dev/null || true)"
        if ! wd_pid_alive "\$_cpid"; then
            printf '[%s] [WATCHDOG] CLI server (PID %s) down; respawning on ${CFG_HOST}:${CFG_PORT}...\n' "\$(date -u '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || echo now)" "\${_cpid:-none}" >> "${CFG_ERR_LOG}"
            set -- -S "${CFG_HOST}:${CFG_PORT}" -t "${CFG_DOCROOT}"
            [ -n "${STATE_CUSTOM_INI_FILE}" ] && set -- -c "${STATE_CUSTOM_INI_FILE}" "\$@"
            [ "${CFG_USE_ROUTER}" = "1" ] && [ -f "${STATE_ROUTER_FILE}" ] && set -- "\$@" "${STATE_ROUTER_FILE}"
            PHP_CLI_SERVER_WORKERS="${CFG_WORKERS}" nohup "${STATE_PHP_BIN}" "\$@" >> "${CFG_LOG_FILE}" 2>&1 &
            printf '%s\n' "\$!" > "${CFG_PID_FILE}"
        fi
    fi
    if [ "${CFG_WITH_FPM}" = "1" ] && [ -n "${STATE_FPM_BIN}" ]; then
        _fpid=""
        [ -f "${STATE_FPM_PID_FILE}" ] && _fpid="\$(cat "${STATE_FPM_PID_FILE}" 2>/dev/null || true)"
        if ! wd_pid_alive "\$_fpid"; then
            printf '[%s] [WATCHDOG] PHP-FPM (PID %s) down; respawning on ${STATE_FPM_LISTEN_TARGET}...\n' "\$(date -u '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || echo now)" "\${_fpid:-none}" >> "${CFG_ERR_LOG}"
            "${STATE_FPM_BIN}" -D ${_fpm_flags} >> "${STATE_FPM_LOG_FILE}" 2>&1 || {
                nohup "${STATE_FPM_BIN}" -F ${_fpm_flags} >> "${STATE_FPM_LOG_FILE}" 2>&1 &
                printf '%s\n' "\$!" > "${STATE_FPM_PID_FILE}"
            }
        fi
    fi
done
WDSCRIPT
    chmod +x "$STATE_WATCHDOG_SCRIPT"
    nohup /bin/sh "$STATE_WATCHDOG_SCRIPT" >/dev/null 2>&1 &
    STATE_WATCHDOG_PID=$!
    printf '%s\n' "$STATE_WATCHDOG_PID" > "$STATE_WATCHDOG_PID_FILE"
}

# [7] Proxy Integration Bridge, Self-Tests & Lifecycle Actions
# Generate/patch Vite, Nginx, and Caddy proxy blocks and verify live HTTP/FastCGI execution.
bridge_print_proxy_snippets() {
    _chost="$(proc_connect_host "$CFG_HOST")"
    _http_target="http://${_chost}:${CFG_PORT}"

    printf '\n\033[1;35m── Proxy Integration Snippets ──────────────────────────────────\033[0m\n'
    if [ "$STATE_RUN_BUILTIN" = "1" ]; then
        cat << VITESNIP
# [Vite] vite.config.ts / vite.config.js -> server.proxy:
server: {
  proxy: {
    '^/.*\\\\.php($|\\\\?)': {
      target: '${_http_target}',
      changeOrigin: true,
    },
  },
}
VITESNIP
    fi

    if [ "$CFG_WITH_FPM" = "1" ]; then
        if [ "$STATE_FPM_LISTEN_MODE" = "unix" ]; then
            _ngx_pass="unix:${STATE_FPM_LISTEN_TARGET}"
            _caddy_pass="unix/${STATE_FPM_LISTEN_TARGET}"
        else
            _ngx_pass="${STATE_FPM_LISTEN_TARGET}"
            _caddy_pass="${STATE_FPM_LISTEN_TARGET}"
        fi
        cat << FPMSNIP

# [Nginx] FastCGI -> PHP-FPM:
location ~ \\.php\$ {
    root ${CFG_DOCROOT};
    include fastcgi_params;
    fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name;
    fastcgi_pass ${_ngx_pass};
}

# [Caddy] Caddyfile -> PHP-FPM:
root * ${CFG_DOCROOT}
php_fastcgi ${_caddy_pass}
FPMSNIP
    else
        cat << CLISNIP

# [Nginx] Reverse Proxy -> PHP Built-in Server:
location ~ \\.php\$ {
    proxy_set_header Host \$host;
    proxy_set_header X-Real-IP \$remote_addr;
    proxy_pass ${_http_target};
}

# [Caddy] Caddyfile -> PHP Built-in Server:
@phpFiles path *.php
reverse_proxy @phpFiles ${_chost}:${CFG_PORT}
CLISNIP
    fi
    printf '\033[1;35m────────────────────────────────────────────────────────────────\033[0m\n'
}

bridge_patch_vite_config() {
    [ "$CFG_PATCH_VITE" = "1" ] || return 0
    if [ "$STATE_RUN_BUILTIN" != "1" ]; then
        log_warn "--patch-vite requires active HTTP built-in server (use --dual when combining with --fpm)."
        STATE_VITE_PATCH_STATUS="SKIPPED (FPM-only mode)"
        return 0
    fi

    if ! sys_locate_vite_config; then
        log_warn "--patch-vite requested, but no vite.config.{ts,mts,js,mjs} was found."
        STATE_VITE_PATCH_STATUS="NOT FOUND"
        return 0
    fi

    _vfile="$STATE_VITE_CONFIG_FOUND"
    if [ ! -w "$_vfile" ]; then
        log_warn "Vite config '$_vfile' is not writable; skipping auto-patch."
        STATE_VITE_PATCH_STATUS="READ-ONLY ($_vfile)"
        return 0
    fi

    if grep -Eq '\\\.php' "$_vfile" 2>/dev/null && grep -q 'proxy' "$_vfile" 2>/dev/null; then
        log_ok "Vite config already contains a .php proxy rule: $_vfile"
        STATE_VITE_PATCH_STATUS="ALREADY PATCHED ($_vfile)"
        return 0
    fi

    _chost="$(proc_connect_host "$CFG_HOST")"
    _target_url="http://${_chost}:${CFG_PORT}"
    _bak="${_vfile}.setup-php.${CFG_PORT}.bak"
    [ -f "$_bak" ] || cp "$_vfile" "$_bak"
    STATE_VITE_BACKUP_FILE="$_bak"

    log_info "Patching Vite PHP proxy rule into $_vfile (backup: $_bak)..."
    _patch_rc=0
    if [ -n "$STATE_PHP_BIN" ] && [ -x "$STATE_PHP_BIN" ]; then
        "$STATE_PHP_BIN" -r '
            $file = $argv[1]; $target = $argv[2];
            $src = file_get_contents($file);
            if ($src === false) exit(1);
            $ruleClean = "\x27^/.*\\\\.php(\$|\\\\?)\x27: { target: \x27" . $target . "\x27, changeOrigin: true },";
            if (preg_match("/proxy\s*:\s*\{/", $src)) {
                $out = preg_replace("/(proxy\s*:\s*\{)/", "$1\n      " . $ruleClean, $src, 1);
            } elseif (preg_match("/server\s*:\s*\{/", $src)) {
                $out = preg_replace("/(server\s*:\s*\{)/", "$1\n    proxy: {\n      " . $ruleClean . "\n    },", $src, 1);
            } elseif (preg_match("/defineConfig\s*\(\s*\{/", $src)) {
                $out = preg_replace("/(defineConfig\s*\(\s*\{)/", "$1\n  server: {\n    proxy: {\n      " . $ruleClean . "\n    },\n  },", $src, 1);
            } elseif (preg_match("/export\s+default\s*\{/", $src)) {
                $out = preg_replace("/(export\s+default\s*\{)/", "$1\n  server: {\n    proxy: {\n      " . $ruleClean . "\n    },\n  },", $src, 1);
            } else {
                exit(2);
            }
            if ($out === null || $out === $src) exit(2);
            if (file_put_contents($file, $out) === false) exit(1);
            exit(0);
        ' "$_vfile" "$_target_url" || _patch_rc=$?
    else
        _patch_rc=2
    fi

    if [ "$_patch_rc" -ne 0 ] && command -v python3 >/dev/null 2>&1; then
        _patch_rc=0
        python3 -c '
import sys, re
fpath, target = sys.argv[1], sys.argv[2]
src = open(fpath, "r").read()
rule = f"\x27^/.*\\\\.php($|\\\\?)\x27: {{ target: \x27{target}\x27, changeOrigin: true }},"
if re.search(r"proxy\s*:\s*\{", src):
    out = re.sub(r"(proxy\s*:\s*\{)", lambda m: m.group(1) + "\n      " + rule, src, count=1)
elif re.search(r"server\s*:\s*\{", src):
    out = re.sub(r"(server\s*:\s*\{)", lambda m: m.group(1) + "\n    proxy: {\n      " + rule + "\n    },", src, count=1)
elif re.search(r"defineConfig\s*\(\s*\{", src):
    out = re.sub(r"(defineConfig\s*\(\s*\{)", lambda m: m.group(1) + "\n  server: {\n    proxy: {\n      " + rule + "\n    },\n  },", src, count=1)
elif re.search(r"export\s+default\s*\{", src):
    out = re.sub(r"(export\s+default\s*\{)", lambda m: m.group(1) + "\n  server: {\n    proxy: {\n      " + rule + "\n    },\n  },", src, count=1)
else:
    sys.exit(2)
open(fpath, "w").write(out)
' "$_vfile" "$_target_url" || _patch_rc=$?
    fi

    if [ "$_patch_rc" -eq 0 ]; then
        STATE_VITE_PATCH_STATUS="PATCHED ($_vfile)"
        log_ok "Patched Vite proxy config -> $_target_url"
    else
        cp "$_bak" "$_vfile" 2>/dev/null || true
        rm -f "$_bak" 2>/dev/null || true
        STATE_VITE_BACKUP_FILE=""
        STATE_VITE_PATCH_STATUS="MANUAL REQUIRED (unrecognized structure in $_vfile)"
        log_warn "Could not auto-patch '$_vfile' safely; use --print-proxy to copy snippet manually."
    fi
}

# Transactional Nginx & Caddy Auto-Patcher with validation (`nginx -t` / `caddy validate`) & instant rollback.
bridge_patch_nginx_config() {
    [ "$CFG_PATCH_WEB" = "1" ] || return 0
    [ -n "$STATE_NGINX_VHOST_FILE" ] && [ -f "$STATE_NGINX_VHOST_FILE" ] || return 0

    # When Nginx proxies directly to Vite and Vite config was already patched, Nginx doesn't need duplicate patching unless FPM is active!
    if [ "$STATE_NGINX_PROXIES_VITE" = "1" ] && [ "$CFG_WITH_FPM" != "1" ]; then
        case "$STATE_VITE_PATCH_STATUS" in
            PATCHED*|ALREADY*)
                STATE_NGINX_PATCH_STATUS="DELEGATED TO VITE PROXY ($STATE_NGINX_VHOST_FILE -> Vite)"
                return 0 ;;
        esac
    fi

    # If Nginx already has a `location ~ \.php` block and we bound our FPM directly to its socket, zero modification needed!
    if grep -Eq 'location[[:space:]]+~[[:space:]]*\\\.php' "$STATE_NGINX_VHOST_FILE" 2>/dev/null; then
        log_ok "Nginx vhost already contains a PHP location block: $STATE_NGINX_VHOST_FILE"
        STATE_NGINX_PATCH_STATUS="BOUND TO EXISTING NGINX CONFIG ($STATE_NGINX_VHOST_FILE)"
        if [ -n "$STATE_NGINX_PID" ] && command -v nginx >/dev/null 2>&1; then
            nginx -t >/dev/null 2>&1 && nginx -s reload >/dev/null 2>&1 || true
        fi
        return 0
    fi

    if [ ! -w "$STATE_NGINX_VHOST_FILE" ]; then
        log_warn "Nginx vhost '$STATE_NGINX_VHOST_FILE' is read-only; skipping auto-patch."
        STATE_NGINX_PATCH_STATUS="READ-ONLY ($STATE_NGINX_VHOST_FILE)"
        return 0
    fi

    _ng_bak="${STATE_NGINX_VHOST_FILE}.setup-php.${CFG_PORT}.bak"
    [ -f "$_ng_bak" ] || cp "$STATE_NGINX_VHOST_FILE" "$_ng_bak"
    STATE_NGINX_BACKUP_FILE="$_ng_bak"

    if [ "$CFG_WITH_FPM" = "1" ]; then
        if [ "$STATE_FPM_LISTEN_MODE" = "unix" ]; then
            _ng_pass="unix:${STATE_FPM_LISTEN_TARGET}"
        else
            _ng_pass="${STATE_FPM_LISTEN_TARGET}"
        fi
        _fcgi_inc="include fastcgi_params;"
        [ -f /etc/nginx/fastcgi.conf ] && [ ! -f /etc/nginx/fastcgi_params ] && _fcgi_inc="include fastcgi.conf;"
        _php_block="    # BEGIN setup-php autonomous (${CFG_PORT})
    location ~ \\.php\$ {
        root ${CFG_DOCROOT};
        ${_fcgi_inc}
        fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name;
        fastcgi_pass ${_ng_pass};
    }
    # END setup-php autonomous (${CFG_PORT})"
    else
        _ch="$(proc_connect_host "$CFG_HOST")"
        _php_block="    # BEGIN setup-php autonomous (${CFG_PORT})
    location ~ \\.php\$ {
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_pass http://${_ch}:${CFG_PORT};
    }
    # END setup-php autonomous (${CFG_PORT})"
    fi

    log_info "Transactionally patching Nginx vhost: $STATE_NGINX_VHOST_FILE (backup: $_ng_bak)..."
    _ng_rc=0
    "$STATE_PHP_BIN" -r '
        $f = $argv[1]; $blk = $argv[2];
        $s = file_get_contents($f);
        if ($s === false) exit(1);
        if (strpos($s, "BEGIN setup-php autonomous") !== false) exit(0);
        // Inject before the first `location /` block inside `server {`, or before the final closing `}` of server block
        if (preg_match("/\n([ \t]*location[ \t]+\/[ \t]*\{)/", $s)) {
            $out = preg_replace("/\n([ \t]*location[ \t]+\/[ \t]*\{)/", "\n" . $blk . "\n$1", $s, 1);
        } else {
            $pos = strrpos($s, "}");
            if ($pos === false) exit(2);
            $out = substr($s, 0, $pos) . "\n" . $blk . "\n" . substr($s, $pos);
        }
        if (file_put_contents($f, $out) === false) exit(1);
    ' "$STATE_NGINX_VHOST_FILE" "$_php_block" || _ng_rc=$?

    if [ "$_ng_rc" -ne 0 ]; then
        cp "$_ng_bak" "$STATE_NGINX_VHOST_FILE" 2>/dev/null || true
        rm -f "$_ng_bak" 2>/dev/null || true
        STATE_NGINX_BACKUP_FILE=""
        STATE_NGINX_PATCH_STATUS="SKIPPED (unrecognized vhost layout)"
        return 0
    fi

    # Validate syntax via `nginx -t` before reloading; instant rollback on failure!
    if command -v nginx >/dev/null 2>&1; then
        _ng_test_cmd="nginx -t"
        [ -n "$STATE_NGINX_CONF" ] && _ng_test_cmd="nginx -t -c $STATE_NGINX_CONF"
        # shellcheck disable=SC2086
        if ! $_ng_test_cmd >/dev/null 2>&1; then
            log_warn "nginx -t validation failed after auto-patch! Rolling back $STATE_NGINX_VHOST_FILE immediately..."
            cp "$_ng_bak" "$STATE_NGINX_VHOST_FILE" 2>/dev/null || true
            rm -f "$_ng_bak" 2>/dev/null || true
            STATE_NGINX_BACKUP_FILE=""
            STATE_NGINX_PATCH_STATUS="ROLLED BACK (nginx -t failed; original config intact)"
            return 0
        fi
        if [ -n "$STATE_NGINX_PID" ]; then
            # shellcheck disable=SC2086
            if nginx -s reload >/dev/null 2>&1 || kill -HUP "$STATE_NGINX_PID" 2>/dev/null; then
                log_ok "Nginx validated (nginx -t) and gracefully reloaded!"
                STATE_NGINX_PATCH_STATUS="PATCHED & RELOADED ($STATE_NGINX_VHOST_FILE)"
                return 0
            fi
        fi
    fi

    STATE_NGINX_PATCH_STATUS="PATCHED ($STATE_NGINX_VHOST_FILE)"
    log_ok "Patched Nginx config: $STATE_NGINX_VHOST_FILE"
}

bridge_patch_caddy_config() {
    [ "$CFG_PATCH_WEB" = "1" ] || return 0
    [ -n "$STATE_CADDY_CONF" ] && [ -f "$STATE_CADDY_CONF" ] || return 0

    if grep -Eq 'php_fastcgi|reverse_proxy[[:space:]]+@phpFiles' "$STATE_CADDY_CONF" 2>/dev/null; then
        log_ok "Caddyfile already contains PHP routing: $STATE_CADDY_CONF"
        STATE_CADDY_PATCH_STATUS="BOUND TO EXISTING CADDYFILE ($STATE_CADDY_CONF)"
        return 0
    fi
    [ -w "$STATE_CADDY_CONF" ] || { STATE_CADDY_PATCH_STATUS="READ-ONLY ($STATE_CADDY_CONF)"; return 0; }

    _cd_bak="${STATE_CADDY_CONF}.setup-php.${CFG_PORT}.bak"
    [ -f "$_cd_bak" ] || cp "$STATE_CADDY_CONF" "$_cd_bak"
    STATE_CADDY_BACKUP_FILE="$_cd_bak"

    if [ "$CFG_WITH_FPM" = "1" ]; then
        if [ "$STATE_FPM_LISTEN_MODE" = "unix" ]; then
            _cd_pass="unix/${STATE_FPM_LISTEN_TARGET}"
        else
            _cd_pass="${STATE_FPM_LISTEN_TARGET}"
        fi
        _cd_blk="    # BEGIN setup-php autonomous (${CFG_PORT})
    root * ${CFG_DOCROOT}
    php_fastcgi ${_cd_pass}
    # END setup-php autonomous (${CFG_PORT})"
    else
        _ch="$(proc_connect_host "$CFG_HOST")"
        _cd_blk="    # BEGIN setup-php autonomous (${CFG_PORT})
    @phpFiles path *.php
    reverse_proxy @phpFiles ${_ch}:${CFG_PORT}
    # END setup-php autonomous (${CFG_PORT})"
    fi

    log_info "Transactionally patching Caddyfile: $STATE_CADDY_CONF (backup: $_cd_bak)..."
    _cd_rc=0
    "$STATE_PHP_BIN" -r '
        $f = $argv[1]; $blk = $argv[2];
        $s = file_get_contents($f);
        if ($s === false) exit(1);
        $pos = strpos($s, "{");
        if ($pos === false) {
            $out = $blk . "\n" . $s;
        } else {
            $out = substr($s, 0, $pos + 1) . "\n" . $blk . "\n" . substr($s, $pos + 1);
        }
        if (file_put_contents($f, $out) === false) exit(1);
    ' "$STATE_CADDY_CONF" "$_cd_blk" || _cd_rc=$?

    if [ "$_cd_rc" -ne 0 ]; then
        cp "$_cd_bak" "$STATE_CADDY_CONF" 2>/dev/null || true
        rm -f "$_cd_bak" 2>/dev/null || true
        STATE_CADDY_BACKUP_FILE=""
        STATE_CADDY_PATCH_STATUS="SKIPPED"
        return 0
    fi

    if command -v caddy >/dev/null 2>&1; then
        if ! caddy validate --config "$STATE_CADDY_CONF" >/dev/null 2>&1; then
            log_warn "caddy validate failed after auto-patch! Rolling back $STATE_CADDY_CONF..."
            cp "$_cd_bak" "$STATE_CADDY_CONF" 2>/dev/null || true
            rm -f "$_cd_bak" 2>/dev/null || true
            STATE_CADDY_BACKUP_FILE=""
            STATE_CADDY_PATCH_STATUS="ROLLED BACK (caddy validate failed)"
            return 0
        fi
        if [ -n "$STATE_CADDY_PID" ]; then
            caddy reload --config "$STATE_CADDY_CONF" >/dev/null 2>&1 && {
                STATE_CADDY_PATCH_STATUS="PATCHED & RELOADED ($STATE_CADDY_CONF)"
                log_ok "Caddyfile validated and reloaded!"
                return 0
            } || true
        fi
    fi
    STATE_CADDY_PATCH_STATUS="PATCHED ($STATE_CADDY_CONF)"
}

bridge_patch_all() {
    bridge_patch_vite_config
    bridge_patch_nginx_config
    bridge_patch_caddy_config
}

# Persist state manifest so --status, --stop, and --revert know exact autonomous decisions & backups!
manifest_write() {
    cat << MANIFEST > "$STATE_MANIFEST_FILE"
MANIFEST_VERSION="${SCRIPT_VERSION}"
MANIFEST_TOPOLOGY="${STATE_TOPOLOGY_ID}"
MANIFEST_HOST="${CFG_HOST}"
MANIFEST_PORT="${CFG_PORT}"
MANIFEST_DOCROOT="${CFG_DOCROOT}"
MANIFEST_RUN_BUILTIN="${STATE_RUN_BUILTIN}"
MANIFEST_WITH_FPM="${CFG_WITH_FPM}"
MANIFEST_FPM_LISTEN="${STATE_FPM_LISTEN_TARGET}"
MANIFEST_VITE_CONFIG="${STATE_VITE_CONFIG_FOUND}"
MANIFEST_VITE_BACKUP="${STATE_VITE_BACKUP_FILE}"
MANIFEST_NGINX_VHOST="${STATE_NGINX_VHOST_FILE}"
MANIFEST_NGINX_BACKUP="${STATE_NGINX_BACKUP_FILE}"
MANIFEST_CADDY_CONF="${STATE_CADDY_CONF}"
MANIFEST_CADDY_BACKUP="${STATE_CADDY_BACKUP_FILE}"
MANIFEST
}

manifest_revert_patches() {
    _mfile="$1"
    [ -f "$_mfile" ] || return 0
    _vbak="$(sed -n 's/^MANIFEST_VITE_BACKUP="\(.*\)"$/\1/p' "$_mfile" 2>/dev/null || true)"
    _vcfg="$(sed -n 's/^MANIFEST_VITE_CONFIG="\(.*\)"$/\1/p' "$_mfile" 2>/dev/null || true)"
    if [ -n "$_vbak" ] && [ -f "$_vbak" ] && [ -n "$_vcfg" ]; then
        cp "$_vbak" "$_vcfg" && rm -f "$_vbak"
        log_ok "Reverted Vite config from backup -> $_vcfg"
    fi

    _nbak="$(sed -n 's/^MANIFEST_NGINX_BACKUP="\(.*\)"$/\1/p' "$_mfile" 2>/dev/null || true)"
    _ncfg="$(sed -n 's/^MANIFEST_NGINX_VHOST="\(.*\)"$/\1/p' "$_mfile" 2>/dev/null || true)"
    if [ -n "$_nbak" ] && [ -f "$_nbak" ] && [ -n "$_ncfg" ]; then
        cp "$_nbak" "$_ncfg" && rm -f "$_nbak"
        if command -v nginx >/dev/null 2>&1; then
            nginx -t >/dev/null 2>&1 && nginx -s reload >/dev/null 2>&1 || true
        fi
        log_ok "Reverted Nginx vhost from backup -> $_ncfg"
    fi

    _cbak="$(sed -n 's/^MANIFEST_CADDY_BACKUP="\(.*\)"$/\1/p' "$_mfile" 2>/dev/null || true)"
    _ccfg="$(sed -n 's/^MANIFEST_CADDY_CONF="\(.*\)"$/\1/p' "$_mfile" 2>/dev/null || true)"
    if [ -n "$_cbak" ] && [ -f "$_cbak" ] && [ -n "$_ccfg" ]; then
        cp "$_cbak" "$_ccfg" && rm -f "$_cbak"
        if command -v caddy >/dev/null 2>&1; then
            caddy reload --config "$_ccfg" >/dev/null 2>&1 || true
        fi
        log_ok "Reverted Caddyfile from backup -> $_ccfg"
    fi
}

# Optional Non-Fatal Front-Door Ingress Probe (verifies Vite :5173 or Nginx :80 forwards *.php end-to-end when active)
test_frontdoor_ingress_probe() {
    [ "$CFG_SKIP_SELFTEST" != "1" ] && [ -w "$CFG_DOCROOT" ] || return 0
    _ing_url=""
    if [ -n "$STATE_VITE_PID" ] && [ -n "$STATE_VITE_PORT" ] && proc_is_port_busy "127.0.0.1" "$STATE_VITE_PORT"; then
        _ing_url="http://127.0.0.1:${STATE_VITE_PORT}"
    elif [ -n "$STATE_NGINX_PID" ] && proc_is_port_busy "127.0.0.1" "80"; then
        _ing_url="http://127.0.0.1:80"
    fi
    [ -n "$_ing_url" ] || return 0

    _itok="ing_$$_$(date +%s 2>/dev/null || echo 99)"
    _iname=".__php_ingress_${_itok}.php"
    _ipath="${CFG_DOCROOT%/}/${_iname}"
    register_cleanup "$_ipath"
    printf '<?php echo "INGRESS_OK:%s";\n' "$_itok" > "$_ipath"
    chmod 644 "$_ipath" 2>/dev/null || true

    # Allow brief moment for Vite HMR config reload or Nginx worker reload
    sleep_brief
    _iresp="$(test_http_fetch "${_ing_url}/${_iname}" || true)"
    rm -f "$_ipath" 2>/dev/null || true

    case "$_iresp" in
        *"INGRESS_OK:${_itok}"*)
            STATE_INGRESS_STATUS="VERIFIED (${_ing_url} -> PHP 200 OK)"
            log_ok "Front-door ingress proxy verified via ${_ing_url}!"
            ;;
        *)
            STATE_INGRESS_STATUS="PENDING RELOAD (${_ing_url}; restart frontend server if needed)"
            log_dbg "Front-door ingress probe did not match immediately on ${_ing_url} (may require dev-server restart)."
            ;;
    esac
}

test_http_fetch() {
    _test_url="$1"
    if [ -n "$STATE_PHP_BIN" ] && [ -x "$STATE_PHP_BIN" ]; then
        _ini_opt=""
        [ -n "$STATE_CUSTOM_INI_FILE" ] && _ini_opt="-c $STATE_CUSTOM_INI_FILE"
        # shellcheck disable=SC2086
        _out="$("$STATE_PHP_BIN" $_ini_opt -r '
            $ctx = stream_context_create(["http" => ["timeout" => 3, "ignore_errors" => true]]);
            $res = @file_get_contents($argv[1], false, $ctx);
            if ($res === false) exit(1);
            echo $res;
        ' "$_test_url" 2>/dev/null || true)"
        if [ -n "$_out" ]; then
            printf '%s' "$_out"
            return 0
        fi
    fi
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --connect-timeout 2 --max-time 4 "$_test_url" 2>/dev/null && return 0
    fi
    if command -v wget >/dev/null 2>&1; then
        wget -q -T 4 -O - "$_test_url" 2>/dev/null && return 0
    fi
    return 1
}

test_http_selftest() {
    [ "$STATE_RUN_BUILTIN" = "1" ] || return 0
    if [ "$CFG_SKIP_SELFTEST" = "1" ]; then
        STATE_SELFTEST_STATUS="SKIPPED (--skip-selftest)"
        return 0
    fi
    if [ ! -w "$CFG_DOCROOT" ]; then
        log_warn "Docroot '$CFG_DOCROOT' is read-only; skipping temporary file HTTP probe."
        STATE_SELFTEST_STATUS="SKIPPED (read-only docroot)"
        return 0
    fi

    _token="probe_$$_$(date +%s 2>/dev/null || echo 99)"
    _probe_name=".__php_selftest_${_token}.php"
    _probe_path="${CFG_DOCROOT%/}/${_probe_name}"
    register_cleanup "$_probe_path"

    cat << PROBE > "$_probe_path"
<?php
@session_start();
\$_SESSION['probe'] = '${_token}';
\$sess_ok = (session_status() === PHP_SESSION_ACTIVE) ? 'OK' : 'FAIL';
header('Content-Type: text/plain');
echo "SELFTEST_OK:${_token}|ver=" . PHP_VERSION . "|sess=" . \$sess_ok;
PROBE

    _target_host="$(proc_connect_host "$CFG_HOST")"
    case "$_target_host" in
        *:*) _url_host="[${_target_host#[}]"; _url_host="${_url_host%%]}]*}]" ;;
        *)   _url_host="$_target_host" ;;
    esac
    _probe_url="http://${_url_host}:${CFG_PORT}/${_probe_name}"

    log_info "Running end-to-end HTTP self-test against ${_probe_url}..."
    _resp=""
    _attempt=0
    while [ "$_attempt" -lt 5 ]; do
        _resp="$(test_http_fetch "$_probe_url" || true)"
        case "$_resp" in
            *"SELFTEST_OK:${_token}"*) break ;;
        esac
        sleep_brief
        _attempt=$((_attempt + 1))
    done

    rm -f "$_probe_path" 2>/dev/null || true

    case "$_resp" in
        *"SELFTEST_OK:${_token}"*"sess=OK"*)
            STATE_SELFTEST_STATUS="200 OK (HTTP PHP + session verified)"
            log_ok "HTTP self-test passed: $_resp"
            return 0 ;;
        *"SELFTEST_OK:${_token}"*)
            STATE_SELFTEST_STATUS="200 OK (HTTP PHP ok, session warning)"
            log_warn "HTTP probe executed with session warning: $_resp"
            return 0 ;;
        *)
            log_err "End-to-end HTTP self-test FAILED on ${_probe_url}."
            cat "$CFG_LOG_FILE" >&2 2>/dev/null || true
            exit 1 ;;
    esac
}

test_fcgi_request() {
    _fcgi_addr="$1"
    _script_file="$2"
    _doc_dir="$(dirname "$_script_file")"
    "$STATE_PHP_BIN" -r '
        $addr = $argv[1]; $script = $argv[2]; $docroot = $argv[3];
        $fp = @stream_socket_client($addr, $errno, $errstr, 3);
        if (!$fp) { fwrite(STDERR, "connect: $errstr\n"); exit(1); }
        stream_set_timeout($fp, 3);
        $rec = function($type, $content, $reqId = 1) {
            $len = strlen($content);
            $pad = (8 - ($len % 8)) % 8;
            return pack("CCnnCC", 1, $type, $reqId, $len, $pad, 0) . $content . str_repeat("\0", $pad);
        };
        $nv = function($k, $v) {
            $kl = strlen($k); $vl = strlen($v);
            $kp = $kl < 128 ? chr($kl) : pack("N", $kl | 0x80000000);
            $vp = $vl < 128 ? chr($vl) : pack("N", $vl | 0x80000000);
            return $kp . $vp . $k . $v;
        };
        $sname = "/" . basename($script);
        $params = $nv("GATEWAY_INTERFACE", "FastCGI/1.0")
                . $nv("REQUEST_METHOD", "GET")
                . $nv("SCRIPT_FILENAME", $script)
                . $nv("SCRIPT_NAME", $sname)
                . $nv("REQUEST_URI", $sname)
                . $nv("DOCUMENT_ROOT", $docroot)
                . $nv("SERVER_PROTOCOL", "HTTP/1.1")
                . $nv("SERVER_SOFTWARE", "setup-php-selftest")
                . $nv("REMOTE_ADDR", "127.0.0.1")
                . $nv("QUERY_STRING", "");
        $pkt = $rec(1, pack("nCCCCCC", 1, 0, 0, 0, 0, 0, 0))
             . $rec(4, $params) . $rec(4, "")
             . $rec(5, "");
        fwrite($fp, $pkt);
        $out = "";
        while (!feof($fp)) {
            $hdr = fread($fp, 8);
            if ($hdr === false || strlen($hdr) < 8) break;
            $h = unpack("Cver/Ctype/nreq/nlen/Cpad/Cres", $hdr);
            $body = "";
            $rem = $h["len"];
            while ($rem > 0 && !feof($fp)) {
                $chunk = fread($fp, $rem);
                if ($chunk === false || $chunk === "") break;
                $body .= $chunk; $rem -= strlen($chunk);
            }
            if ($h["pad"] > 0) fread($fp, $h["pad"]);
            if ($h["type"] === 6 || $h["type"] === 7) $out .= $body;
            if ($h["type"] === 3) break;
        }
        fclose($fp);
        echo $out;
    ' "$_fcgi_addr" "$_script_file" "$_doc_dir" 2>/dev/null || true
}

test_fpm_fastcgi_selftest() {
    [ "$CFG_WITH_FPM" = "1" ] || return 0
    if [ "$CFG_SKIP_SELFTEST" = "1" ]; then
        STATE_FPM_SELFTEST_STATUS="SKIPPED (--skip-selftest)"
        return 0
    fi

    _probe_dir="$CFG_DOCROOT"
    [ -w "$_probe_dir" ] || _probe_dir="$STATE_RUNTIME_DIR"
    _token="fcgi_$$_$(date +%s 2>/dev/null || echo 99)"
    _probe_path="${_probe_dir%/}/.__fpm_selftest_${_token}.php"
    register_cleanup "$_probe_path"

    cat << FPROBE > "$_probe_path"
<?php
@session_start();
\$s = (session_status() === PHP_SESSION_ACTIVE) ? 'OK' : 'FAIL';
echo "FCGI_OK:${_token}|sapi=" . PHP_SAPI . "|sess=" . \$s;
FPROBE
    chmod 644 "$_probe_path" 2>/dev/null || true

    if [ "$STATE_FPM_LISTEN_MODE" = "unix" ]; then
        _fcgi_addr="unix://${STATE_FPM_LISTEN_TARGET}"
    else
        _fh="$(proc_connect_host "${STATE_FPM_LISTEN_TARGET%:*}")"
        _fp="${STATE_FPM_LISTEN_TARGET##*:}"
        _fcgi_addr="tcp://${_fh}:${_fp}"
    fi

    log_info "Running FastCGI protocol self-test against ${_fcgi_addr}..."
    _fcgi_resp="$(test_fcgi_request "$_fcgi_addr" "$_probe_path")"
    rm -f "$_probe_path" 2>/dev/null || true

    case "$_fcgi_resp" in
        *"Primary script unknown"*|*"Access denied"*)
            if [ "$_probe_dir" != "$STATE_RUNTIME_DIR" ] && [ -n "$STATE_FPM_USER" ]; then
                log_warn "FPM worker user '${STATE_FPM_USER}' cannot traverse '$CFG_DOCROOT'; verifying FPM engine via /tmp..."
                _alt_probe="${STATE_RUNTIME_DIR}/.__fpm_selftest_${_token}.php"
                register_cleanup "$_alt_probe"
                cat << FPROBE2 > "$_alt_probe"
<?php
@session_start();
\$s = (session_status() === PHP_SESSION_ACTIVE) ? 'OK' : 'FAIL';
echo "FCGI_OK:${_token}|sapi=" . PHP_SAPI . "|sess=" . \$s;
FPROBE2
                chmod 644 "$_alt_probe" 2>/dev/null || true
                _fcgi_resp="$(test_fcgi_request "$_fcgi_addr" "$_alt_probe")"
                rm -f "$_alt_probe" 2>/dev/null || true
                case "$_fcgi_resp" in
                    *"FCGI_OK:${_token}"*)
                        STATE_FPM_SELFTEST_STATUS="FASTCGI OK (grant +x traverse on $CFG_DOCROOT to $STATE_FPM_USER)"
                        log_warn "FPM engine healthy, but '${STATE_FPM_USER}' needs +x traverse permission on '$CFG_DOCROOT'."
                        return 0 ;;
                esac
            fi
            ;;
    esac

    case "$_fcgi_resp" in
        *"FCGI_OK:${_token}"*"sess=OK"*)
            STATE_FPM_SELFTEST_STATUS="FASTCGI OK (fpm-fcgi + session verified)"
            log_ok "FastCGI self-test passed!"
            return 0 ;;
        *"FCGI_OK:${_token}"*)
            STATE_FPM_SELFTEST_STATUS="FASTCGI OK (fpm-fcgi ok, session warning)"
            log_warn "FastCGI self-test executed with session warning."
            return 0 ;;
        *)
            log_err "FastCGI self-test FAILED against ${_fcgi_addr}."
            [ -n "$_fcgi_resp" ] && log_err "Raw FastCGI output: $_fcgi_resp"
            cat "$STATE_FPM_LOG_FILE" >&2 2>/dev/null || true
            exit 1 ;;
    esac
}

test_verify_runtime() {
    if [ "$STATE_RUN_BUILTIN" = "1" ]; then
        if [ -z "$STATE_SERVER_PID" ] || ! proc_is_pid_alive "$STATE_SERVER_PID"; then
            log_err "CLI Server process failed to stay alive. Log ($CFG_LOG_FILE):"
            cat "$CFG_LOG_FILE" >&2 || true
            exit 1
        fi
        test_http_selftest
    fi

    if [ "$CFG_WITH_FPM" = "1" ]; then
        if ! STATE_FPM_PID="$(proc_read_alive_pid "$STATE_FPM_PID_FILE")"; then
            log_err "PHP-FPM master process not alive. Log ($STATE_FPM_LOG_FILE):"
            cat "$STATE_FPM_LOG_FILE" >&2 || true
            exit 1
        fi
        test_fpm_fastcgi_selftest
    fi

    _ini_flag=""
    [ -n "$STATE_CUSTOM_INI_FILE" ] && _ini_flag="-c $STATE_CUSTOM_INI_FILE"

    # shellcheck disable=SC2086
    _php_ver="$("$STATE_PHP_BIN" $_ini_flag -r 'echo PHP_VERSION;')"
    # shellcheck disable=SC2086
    _https="$("$STATE_PHP_BIN" $_ini_flag -r 'echo in_array("https", stream_get_wrappers()) ? "OK" : "MISSING";')"
    # shellcheck disable=SC2086
    _curl="$("$STATE_PHP_BIN" $_ini_flag -r 'echo extension_loaded("curl") ? "OK" : "MISSING";')"
    # shellcheck disable=SC2086
    _ssl="$("$STATE_PHP_BIN" $_ini_flag -r 'echo extension_loaded("openssl") ? "OK" : "MISSING";')"
    # shellcheck disable=SC2086
    _mb="$("$STATE_PHP_BIN" $_ini_flag -r 'echo extension_loaded("mbstring") ? "OK" : "MISSING";')"

    _ini_src="${STATE_INI_DIR:-$STATE_CUSTOM_INI_FILE}"
    _ca_src="${STATE_CA_FILE:-system-default}"
    _priv_label="root (UID 0)"
    [ "$STATE_UNPRIVILEGED" = "1" ] && _priv_label="unprivileged (UID $(id -u))"
    _rtr_label="off"
    [ "$CFG_USE_ROUTER" = "1" ] && _rtr_label="on ($STATE_ROUTER_FILE)"
    _wd_label="off"
    [ "$CFG_WATCHDOG" = "1" ] && [ -n "$STATE_WATCHDOG_PID" ] && _wd_label="ACTIVE (PID $STATE_WATCHDOG_PID)"

    printf '\n\033[1;36m┌──────────────────────────────────────────────────────────────┐\033[0m\n'
    printf '\033[1;36m│\033[0m  \033[1mPHP Ecosystem Ready\033[0m (v%s)                                \033[1;36m│\033[0m\n' "$SCRIPT_VERSION"
    printf '\033[1;36m├──────────────────────────────────────────────────────────────┤\033[0m\n'
    printf '\033[1;36m│\033[0m  Topology    : [%s] %s\n' "${STATE_TOPOLOGY_ID:-manual}" "${STATE_TOPOLOGY_DESC:-Custom CLI}"
    printf '\033[1;36m│\033[0m  Privilege   : %s | Mode: %s\n' "$_priv_label" "$STATE_PROVISION_MODE"
    if [ "$STATE_RUN_BUILTIN" = "1" ]; then
        printf '\033[1;36m│\033[0m  CLI Server  : \033[1;32mRUNNING\033[0m (PID %s) -> http://%s:%s (%s workers)\n' "$STATE_SERVER_PID" "$CFG_HOST" "$CFG_PORT" "$CFG_WORKERS"
        printf '\033[1;36m│\033[0m  CLI Router  : %s\n' "$_rtr_label"
        printf '\033[1;36m│\033[0m  HTTP Probe  : \033[1;32m%s\033[0m\n' "$STATE_SELFTEST_STATUS"
    fi
    if [ "$CFG_WITH_FPM" = "1" ]; then
        printf '\033[1;36m│\033[0m  FPM Daemon  : \033[1;32mRUNNING\033[0m (PID %s) -> %s (%s)\n' "$STATE_FPM_PID" "$STATE_FPM_LISTEN_TARGET" "$STATE_FPM_LISTEN_MODE"
        printf '\033[1;36m│\033[0m  FCGI Probe  : \033[1;32m%s\033[0m\n' "$STATE_FPM_SELFTEST_STATUS"
    fi
    printf '\033[1;36m│\033[0m  Watchdog    : %s\n' "$_wd_label"
    printf '\033[1;36m│\033[0m  Docroot     : %s (%s)\n' "$CFG_DOCROOT" "$STATE_DOCROOT_SOURCE"
    if [ -n "$STATE_VITE_PATCH_STATUS" ]; then
        printf '\033[1;36m│\033[0m  Vite Bridge : %s\n' "$STATE_VITE_PATCH_STATUS"
    fi
    if [ -n "$STATE_NGINX_PATCH_STATUS" ]; then
        printf '\033[1;36m│\033[0m  Nginx Bridge: %s\n' "$STATE_NGINX_PATCH_STATUS"
    fi
    if [ -n "$STATE_CADDY_PATCH_STATUS" ]; then
        printf '\033[1;36m│\033[0m  Caddy Bridge: %s\n' "$STATE_CADDY_PATCH_STATUS"
    fi
    if [ -n "$STATE_INGRESS_STATUS" ]; then
        printf '\033[1;36m│\033[0m  Front-Door  : %s\n' "$STATE_INGRESS_STATUS"
    fi
    printf '\033[1;36m│\033[0m  PHP Binary  : %s (%s)\n' "$STATE_PHP_BIN" "$_php_ver"
    printf '\033[1;36m│\033[0m  INI Source  : %s\n' "$_ini_src"
    printf '\033[1;36m│\033[0m  TLS CA File : %s\n' "$_ca_src"
    printf '\033[1;36m│\033[0m  Capabilities: https=%s | curl=%s | openssl=%s | mbstring=%s\n' "$_https" "$_curl" "$_ssl" "$_mb"
    printf '\033[1;36m│\033[0m  Error Log   : %s\n' "$CFG_ERR_LOG"
    printf '\033[1;36m└──────────────────────────────────────────────────────────────┘\033[0m\n'

    if [ "$CFG_PRINT_PROXY" = "1" ]; then
        bridge_print_proxy_snippets
    fi
}

# Discover all managed PHP CLI, FPM, and Watchdog PID files across /tmp and user runtime dirs.
proc_discover_all_instances() {
    _disc_any=0
    _seen_files=""

    for _rdir in /tmp "$STATE_RUNTIME_DIR" /tmp/php_rt_*; do
        [ -d "$_rdir" ] || continue

        # 1. CLI Server instances
        for _pf in "${_rdir}"/php_server_*.pid; do
            [ -f "$_pf" ] || continue
            case " $_seen_files " in *" $_pf "*) continue ;; esac
            _seen_files="$_seen_files $_pf"
            _port_num="${_pf##*php_server_}"
            _port_num="${_port_num%.pid}"
            if _cpid="$(proc_read_alive_pid "$_pf")"; then
                _ouid="$(proc_pid_owner_uid "$_cpid")"
                _bind_h="$CFG_HOST"
                if [ -r "/proc/${_cpid}/cmdline" ]; then
                    _b_extract="$(tr '\000' '\n' < "/proc/${_cpid}/cmdline" 2>/dev/null | sed -n 's/^\([^:]*\):'"${_port_num}"'$/\1/p' | head -n 1 || true)"
                    [ -n "$_b_extract" ] && _bind_h="$_b_extract"
                fi
                if proc_is_port_busy "$_bind_h" "$_port_num"; then
                    log_ok "CLI SERVER RUNNING & LISTENING on ${_bind_h}:${_port_num} (PID $_cpid, UID ${_ouid:-?}, file: $_pf)"
                else
                    log_warn "CLI SERVER ALIVE on ${_bind_h}:${_port_num} (PID $_cpid, UID ${_ouid:-?}), socket not responding"
                fi
                _disc_any=1
            fi
        done

        # 2. PHP-FPM instances
        for _fpf in "${_rdir}"/php_fpm_*.pid; do
            [ -f "$_fpf" ] || continue
            case " $_seen_files " in *" $_fpf "*) continue ;; esac
            _seen_files="$_seen_files $_fpf"
            if _fpid="$(proc_read_alive_pid "$_fpf")"; then
                _fouid="$(proc_pid_owner_uid "$_fpid")"
                _fconf="${_fpf%.pid}.conf"
                _flisten="unknown"
                if [ -r "$_fconf" ]; then
                    _flisten="$(sed -n 's/^listen[[:space:]]*=[[:space:]]*//p' "$_fconf" 2>/dev/null | head -n 1 || echo unknown)"
                fi
                log_ok "PHP-FPM RUNNING on ${_flisten} (PID $_fpid, UID ${_fouid:-?}, conf: $_fconf)"
                _disc_any=1
            fi
        done

        # 3. Watchdog instances
        for _wpf in "${_rdir}"/php_watchdog_*.pid; do
            [ -f "$_wpf" ] || continue
            case " $_seen_files " in *" $_wpf "*) continue ;; esac
            _seen_files="$_seen_files $_wpf"
            _wport="${_wpf##*php_watchdog_}"
            _wport="${_wport%.pid}"
            if _wpid="$(proc_read_alive_pid "$_wpf")"; then
                _wouid="$(proc_pid_owner_uid "$_wpid")"
                log_ok "WATCHDOG SUPERVISOR ACTIVE for port ${_wport} (PID $_wpid, UID ${_wouid:-?})"
                _disc_any=1
            fi
        done
    done

    [ "$_disc_any" -eq 1 ] && return 0 || return 1
}

cmd_status() {
    # When --port and --fpm-listen are NOT explicitly passed, scan all active managed instances across the system!
    if [ "$STATE_EXPLICIT_PORT" = "0" ] && [ "$STATE_EXPLICIT_FPM_LISTEN" = "0" ]; then
        if proc_discover_all_instances; then
            return 0
        fi
        if proc_is_port_busy "$CFG_HOST" "$CFG_PORT"; then
            _occ="$(proc_describe_port_owner "$CFG_PORT")"
            log_warn "PORT BUSY on default ${CFG_HOST}:${CFG_PORT} by ${_occ} (no managed setup-php instance active)"
            return 1
        fi
        log_warn "STOPPED (no active managed PHP CLI, FPM, or Watchdog instances found on any port)"
        return 1
    fi

    _any_up=0
    if _cpid="$(proc_find_managed_pids_for_file "$CFG_PID_FILE")"; then
        _ouid="$(proc_pid_owner_uid "${_cpid%% *}")"
        if proc_is_port_busy "$CFG_HOST" "$CFG_PORT"; then
            log_ok "CLI SERVER RUNNING & LISTENING on ${CFG_HOST}:${CFG_PORT} (PID $_cpid, UID ${_ouid:-?})"
        else
            log_warn "CLI SERVER ALIVE (PID $_cpid, UID ${_ouid:-?}) on ${CFG_HOST}:${CFG_PORT}, socket not responding"
        fi
        _any_up=1
    fi

    if _fpid="$(proc_find_managed_pids_for_file "$STATE_FPM_PID_FILE")"; then
        _fouid="$(proc_pid_owner_uid "${_fpid%% *}")"
        log_ok "PHP-FPM RUNNING on ${STATE_FPM_LISTEN_TARGET} (PID $_fpid, UID ${_fouid:-?})"
        _any_up=1
    fi

    if _wpid="$(proc_find_managed_pids_for_file "$STATE_WATCHDOG_PID_FILE")"; then
        _wouid="$(proc_pid_owner_uid "${_wpid%% *}")"
        log_ok "WATCHDOG SUPERVISOR ACTIVE for port ${CFG_PORT} (PID $_wpid, UID ${_wouid:-?})"
        _any_up=1
    fi

    if [ "$_any_up" -eq 1 ]; then
        return 0
    fi

    if proc_is_port_busy "$CFG_HOST" "$CFG_PORT"; then
        _occ="$(proc_describe_port_owner "$CFG_PORT")"
        log_warn "PORT BUSY on ${CFG_HOST}:${CFG_PORT} by ${_occ} (no managed PID)"
        return 1
    fi
    log_warn "STOPPED (no active CLI, FPM, or Watchdog instance for port $CFG_PORT)"
    return 1
}

cmd_stop() {
    # Escalate via passwordless sudo automatically when stopping root-owned instances from non-root shell.
    if [ "$(id -u)" -ne 0 ]; then
        if sys_escalate_if_sudo "$@"; then
            :
        else
            STATE_UNPRIVILEGED="1"
        fi
    else
        STATE_UNPRIVILEGED="0"
    fi
    sys_init_runtime_paths

    # Support stopping ALL managed instances when --all is passed or when no --port was specified and default 9000 isn't the sole target.
    if [ "$CFG_STOP_ALL" = "1" ]; then
        _stopped_any=0
        _failed_any=0
        for _rdir in /tmp "$STATE_RUNTIME_DIR" /tmp/php_rt_*; do
            [ -d "$_rdir" ] || continue
            for _pf in "${_rdir}"/php_server_*.pid "${_rdir}"/php_watchdog_*.pid; do
                [ -f "$_pf" ] || continue
                _pnum="${_pf##*_}"
                _pnum="${_pnum%.pid}"
                is_uint "$_pnum" || continue
                CFG_PORT="$_pnum"
                sys_refresh_port_paths
                if proc_stop_existing; then
                    proc_remove_runtime_artifact "$STATE_ROUTER_FILE"
                    _stopped_any=1
                else
                    _failed_any=1
                fi
            done
            for _fpf in "${_rdir}"/php_fpm_*.pid; do
                [ -f "$_fpf" ] || continue
                if _fp="$(proc_read_alive_pid "$_fpf")"; then
                    log_info "Stopping managed PHP-FPM PID $_fp ($_fpf)..."
                    if proc_terminate_pids "$_fp"; then
                        rm -f "$_fpf" 2>/dev/null || true
                        _stopped_any=1
                    else
                        _failed_any=1
                    fi
                else
                    rm -f "$_fpf" 2>/dev/null || true
                fi
            done
        done
        for _rdir in /tmp "$STATE_RUNTIME_DIR" /tmp/php_rt_*; do
            [ -d "$_rdir" ] || continue
            for _mf in "${_rdir}"/php_manifest_*.env; do
                [ -f "$_mf" ] || continue
                [ "$CFG_REVERT" = "1" ] && manifest_revert_patches "$_mf"
                rm -f "$_mf" 2>/dev/null || true
            done
        done
        [ "$_failed_any" -eq 0 ] || die "Some managed PHP instances could not be stopped (check permissions)."
        if [ "$_stopped_any" -eq 1 ] || [ "$CFG_REVERT" = "1" ]; then
            log_ok "All managed PHP services stopped."
        else
            log_warn "No active managed PHP services found to stop."
        fi
        return 0
    fi

    # If user ran `./setup-php.sh --stop` without `--port`, check if default port 9000 has anything;
    # if not, check how many active ports exist: if exactly 1 non-default port is active, auto-target it!
    if [ "$STATE_EXPLICIT_PORT" = "0" ] && [ "$STATE_EXPLICIT_FPM_LISTEN" = "0" ]; then
        if ! proc_find_managed_pids_for_file "$CFG_PID_FILE" >/dev/null 2>&1 && ! proc_find_managed_pids_for_file "$STATE_FPM_PID_FILE" >/dev/null 2>&1 && ! proc_find_managed_pids_for_file "$STATE_WATCHDOG_PID_FILE" >/dev/null 2>&1; then
            _found_ports=""
            _port_cnt=0
            for _rdir in /tmp "$STATE_RUNTIME_DIR" /tmp/php_rt_*; do
                [ -d "$_rdir" ] || continue
                for _pf in "${_rdir}"/php_server_*.pid "${_rdir}"/php_watchdog_*.pid "${_rdir}"/php_manifest_*.env; do
                    [ -f "$_pf" ] || continue
                    case "$_pf" in
                        *.pid) proc_read_alive_pid "$_pf" >/dev/null 2>&1 || continue ;;
                        *.env) [ "$CFG_REVERT" = "1" ] || continue ;;
                    esac
                    _pnum="${_pf##*_}"
                    _pnum="${_pnum%.pid}"
                    is_uint "$_pnum" || continue
                    case " $_found_ports " in
                        *" $_pnum "*) ;;
                        *) _found_ports="$_found_ports $_pnum"; _port_cnt=$((_port_cnt + 1)) ;;
                    esac
                done
            done
            if [ "$_port_cnt" -eq 1 ]; then
                CFG_PORT="${_found_ports# }"
                sys_refresh_port_paths
                log_info "Auto-targeted active managed PHP instance on port ${CFG_PORT}."
            elif [ "$_port_cnt" -gt 1 ]; then
                die "Multiple active PHP instances found on ports:${_found_ports}. Specify --port PORT or --stop --all."
            fi
        fi
    fi

    if ! proc_stop_existing; then
        die "Failed to stop PHP service on ${CFG_HOST}:${CFG_PORT}."
    fi

    # Post-stop verification: confirm no managed PID or PHP listener remains on target port
    if _rem="$(proc_find_managed_pids_for_file "$CFG_PID_FILE")"; then
        die "PHP CLI server on ${CFG_HOST}:${CFG_PORT} is still alive (PID $_rem)."
    fi
    if [ "$CFG_REVERT" = "1" ]; then
        for _mdir in "$STATE_RUNTIME_DIR" /tmp; do
            [ -f "${_mdir}/php_manifest_${CFG_PORT}.env" ] && manifest_revert_patches "${_mdir}/php_manifest_${CFG_PORT}.env"
        done
    fi
    proc_remove_runtime_artifact "$STATE_MANIFEST_FILE"
    proc_remove_runtime_artifact "$STATE_ROUTER_FILE"
    log_ok "Managed PHP services on port ${CFG_PORT} stopped."
}

cmd_install_and_run() {
    log_info "Initializing PHP ecosystem setup (v$SCRIPT_VERSION)"
    sys_resolve_privilege "$@"
    sys_init_runtime_paths
    auto_print_plan
    pkg_provision
    proc_arbitrate_port
    sys_prepare_workspace
    ini_apply_all
    composer_provision
    [ "$CFG_WITH_FPM" = "1" ] && fpm_start_daemon
    proc_start_builtin
    watchdog_start_daemon
    bridge_patch_all
    manifest_write
    test_frontdoor_ingress_probe
    test_verify_runtime
}

# [8] Entrypoint
main() {
    parse_args "$@"
    case "$CFG_ACTION" in
        help)        print_help ;;
        version)     printf '%s v%s\n' "$SCRIPT_NAME" "$SCRIPT_VERSION" ;;
        plan)        validate_config; auto_print_plan ;;
        print-proxy) validate_config; bridge_print_proxy_snippets ;;
        status)      validate_config; sys_find_existing_php >/dev/null 2>&1 || true; cmd_status ;;
        stop)        validate_config; cmd_stop "$@" ;;
        install)     validate_config; cmd_install_and_run "$@" ;;
        *)           die "Invalid internal action: $CFG_ACTION" ;;
    esac
}

main "$@"
