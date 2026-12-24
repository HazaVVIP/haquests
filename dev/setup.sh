#!/bin/sh
# setup-miner.sh v1.0.0 - Autonomous Cross-Distro GPU Miner Engine (POSIX sh)
# Arsitektur engine diadaptasi dari setup-php.sh v3.0.0 (tanpa insecure TLS / tanpa stealth)

# Guard against sourced execution (`. ./setup-miner.sh`) mutating caller's shell
if [ "${_SETUP_MINER_SUBSHELL:-0}" != "1" ]; then
    _is_sourced=0
    if [ -n "${BASH_SOURCE:-}" ] && [ "${BASH_SOURCE}" != "$0" ]; then
        _is_sourced=1; _src_script="${BASH_SOURCE}"
    elif [ -n "${ZSH_EVAL_CONTEXT:-}" ]; then
        case "$ZSH_EVAL_CONTEXT" in *:file*) _is_sourced=1; _src_script="${0}" ;; esac
    else
        case "${0##*/}" in
            sh|-sh|dash|-dash|ash|-ash|bash|-bash|zsh|-zsh|ksh|-ksh)
                _is_sourced=1; _src_script="./setup-miner.sh" ;;
        esac
    fi
    if [ "$_is_sourced" = "1" ]; then
        unset _is_sourced
        if [ -f "${_src_script:-}" ]; then
            printf '\033[1;33m[WARN]\033[0m Sourced execution detected; isolating in subshell...\n' >&2
            _SETUP_MINER_SUBSHELL=1 /bin/sh "$_src_script" "$@"
            _rc=$?; unset _src_script; return "$_rc"
        else
            printf '\033[1;31m[ERR ]\033[0m Cannot resolve script path when sourced; run /path/to/setup-miner.sh directly.\n' >&2
            unset _src_script; return 1
        fi
    fi
    unset _is_sourced
fi
set -eu

# [0] Global Configuration & Runtime State
SCRIPT_NAME="${0##*/}"
SCRIPT_VERSION="1.0.0"

CFG_ACTION="run"
CFG_WALLET="${WALLET:-}"
CFG_NOCK_ADDR="${NOCK_ADDR:-}"
CFG_WORKER="${WORKER:-}"
CFG_MODE="${MINER_MODE:-prop}"
CFG_POOL="${POOL:-pearl-eu2.luckypool.io:3361}"
CFG_BACKUP_POOL="${BACKUP_POOL:-}"
CFG_AUTO_ROUTE="${AUTO_ROUTE:-1}"
CFG_MINER_VER="${MINER_VER:-3.8.3}"
CFG_MINER_URL="${MINER_URL:-}"
CFG_MINER_SHA256="${MINER_SHA256:-}"
CFG_INSTALL_DIR="${INSTALL_DIR:-auto}"
CFG_AUTO_DEPS="${AUTO_DEPS:-auto}"
CFG_WATCHDOG="${WATCHDOG:-auto}"
CFG_FOREGROUND="${FOREGROUND:-0}"
CFG_SKIP_SELFTEST="${SKIP_SELFTEST:-0}"
CFG_ALLOW_IGPU="${ALLOW_IGPU:-0}"
CFG_STOP_ALL="0"
CFG_DEBUG="${DEBUG:-0}"
CFG_LOG_FILE="${LOG_FILE:-}"
CFG_ERR_LOG="${ERR_LOG:-}"

STATE_EXPLICIT_WORKER="0"
STATE_CUSTOM_LOG="0"
STATE_CUSTOM_ERR="0"
STATE_UNPRIVILEGED="0"
STATE_RUNTIME_DIR="/tmp"
STATE_DISTRO="unknown"
STATE_PKG_MGR="none"
STATE_UID="0"
STATE_USER="root"
STATE_ARCH="unknown"
STATE_KERNEL="unknown"
STATE_OS_NAME="unknown"
STATE_OS_ID="unknown"
STATE_ENV_TYPE="bare-metal/vm"
STATE_CPU_MODEL="unknown"
STATE_CPU_CORES="1"
STATE_MEM_TOTAL_MB="0"
STATE_MEM_AVAIL_MB="0"
STATE_LIBC="unknown"
STATE_GCOMPAT_NOTE=""
STATE_HAS_NVIDIA_PCI="0"
STATE_HAS_AMD_PCI="0"
STATE_HAS_INTEL_PCI="0"
STATE_HAS_VIRTUAL_GPU="0"
STATE_PCI_GPU_COUNT="0"
STATE_DEV_NVIDIA_COUNT="0"
STATE_DEV_DRI_RENDER_COUNT="0"
STATE_DEV_KFD="0"
STATE_NVIDIA_SMI_GPUS="0"
STATE_GPU_SUMMARY="tidak terdeteksi"
STATE_TOPOLOGY_ID=""
STATE_TOPOLOGY_DESC=""
STATE_COMPATIBLE="0"
STATE_INCOMPAT_REASON=""
STATE_INSTALL_DIR=""
STATE_INSTALL_SOURCE="auto"
STATE_MINER_ARCHIVE=""
STATE_MINER_DIR=""
STATE_MINER_BIN=""
STATE_MINER_VER_DASH=""
STATE_MINER_URL_RESOLVED=""
STATE_SELECTED_POOL=""
STATE_POOL_STATUS="belum diuji"
STATE_FULL_WALLET=""
STATE_WORKER_SAFE=""
STATE_RUNNER_SCRIPT=""
STATE_PID_FILE=""
STATE_WATCHDOG_PID_FILE=""
STATE_WATCHDOG_SCRIPT=""
STATE_MANIFEST_FILE=""
STATE_MINER_PID=""
STATE_WATCHDOG_PID=""
STATE_SELFTEST_STATUS="SKIPPED"
STATE_DEVICE_PROBE_COUNT="0"
CLEANUP_FILES=""

[ -n "$CFG_WORKER" ]   && STATE_EXPLICIT_WORKER="1"
[ -n "$CFG_LOG_FILE" ] && STATE_CUSTOM_LOG="1"
[ -n "$CFG_ERR_LOG" ]  && STATE_CUSTOM_ERR="1"

# [1] Core Utilities & Logging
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
    sleep 0.5 2>/dev/null || sleep 1
}

sanitize_id() {
    _raw="$1"
    _clean="$(printf '%s' "$_raw" | tr -c 'A-Za-z0-9_-' '_' | sed 's/^_*//; s/_*$//')"
    [ -n "$_clean" ] && printf '%s' "$_clean" || printf 'rig1'
}

# Strict TLS download (curl -> wget -> python3) tanpa flag bypass sertifikat
net_download() {
    _url="$1"
    _dest="$2"
    log_dbg "Downloading (strict TLS) $_url -> $_dest"

    if command -v curl >/dev/null 2>&1; then
        if try_cmd curl -fSL --connect-timeout 15 --max-time 300 "$_url" -o "$_dest" && [ -s "$_dest" ]; then
            return 0
        fi
    fi
    if command -v wget >/dev/null 2>&1; then
        if try_cmd wget -q -T 30 -O "$_dest" "$_url" && [ -s "$_dest" ]; then
            return 0
        fi
    fi
    if command -v python3 >/dev/null 2>&1; then
        if try_cmd python3 -c "import sys,urllib.request; r=urllib.request.urlopen(sys.argv[1],timeout=45); open(sys.argv[2],'wb').write(r.read())" "$_url" "$_dest" 2>/dev/null && [ -s "$_dest" ]; then
            return 0
        fi
    fi
    rm -f "$_dest" 2>/dev/null || true
    return 1
}

# [2] CLI Parser & Validation
print_help() {
    cat << HELP
$SCRIPT_NAME v$SCRIPT_VERSION - Autonomous Pearl (PRL) GPU Miner Engine

Usage:
  $SCRIPT_NAME --wallet prl1... [OPTIONS]
  $SCRIPT_NAME --plan | --check-only | --status | --stop [--all]

Lifecycle:
  (default)                Sensor -> validasi kelayakan -> pasang/unduh -> probe GPU -> run -> selftest -> watchdog
  --plan, --dry-run        Tampilkan rencana keputusan & spesifikasi tanpa mengubah sistem atau mengunduh
  --check-only             Cek kelayakan mesin; exit 0 jika kompatibel, exit 2 jika tidak kompatibel
  --status                 Cek semua instance miner & watchdog yang dikelola script ini
  --stop [--all]           Hentikan watchdog & miner (gunakan -W WORKER atau --all bila lebih dari 1)
  -h, --help               Tampilkan bantuan
  -v, --version            Tampilkan versi

Options (juga bisa lewat ENV):
  -w, --wallet ADDR        Alamat publik Pearl mainnet (prl1...) [ENV: WALLET]
      --nock ADDR          Alamat native Nockchain opsional (bukan 0x) [ENV: NOCK_ADDR]
  -W, --worker NAME        Nama worker (default: hostname yang disanitasi) [ENV: WORKER]
  -m, --mode MODE          Mode payout: prop | pps | solo (default: $CFG_MODE) [ENV: MINER_MODE]
  -p, --pool HOST:PORT     Pool utama (default: $CFG_POOL) [ENV: POOL]
      --backup-pool H:P    Pool cadangan jika pool utama tak terjangkau [ENV: BACKUP_POOL]
      --no-auto-route      Jangan otomatis beralih ke lproute.com jika luckypool.io terblokir
      --install-dir DIR    Lokasi ekstrak miner (default: auto -> /var/tmp atau ~/.local/share) [ENV: INSTALL_DIR]
      --miner-ver VER      Versi SRBMiner-Multi (default: $CFG_MINER_VER) [ENV: MINER_VER]
      --miner-url URL      Override URL download arsip Linux tar.gz [ENV: MINER_URL]
      --sha256 HASH        Verifikasi checksum SHA-256 arsip sebelum diekstrak [ENV: MINER_SHA256]
      --auto-deps          Otomatis pasang utilitas dasar (root + apt/dnf/pacman/zypper)
      --no-auto-deps       Lewati instalasi utilitas OS
      --watchdog           Aktifkan watchdog supervisor (default: auto di background)
      --no-watchdog        Nonaktifkan watchdog supervisor
      --foreground         Jalankan miner langsung di terminal (mematikan watchdog)
      --skip-selftest      Lewati pemeriksaan log awal setelah launch
      --allow-igpu         Izinkan percobaan pada Intel iGPU saja (tetap ditolak pada musl/non-x86_64/CPU-only)
      --log-file PATH      Path file log miner [ENV: LOG_FILE]
      --err-log PATH       Path file log watchdog/error [ENV: ERR_LOG]
      --debug              Aktifkan trace debug (set -x) [ENV: DEBUG=1]
HELP
}

parse_args() {
    while [ $# -gt 0 ]; do
        case "$1" in
            --plan|--dry-run) CFG_ACTION="plan"; shift ;;
            --check-only)     CFG_ACTION="check"; shift ;;
            --status)         CFG_ACTION="status"; shift ;;
            --stop)           CFG_ACTION="stop"; shift ;;
            --all)            CFG_STOP_ALL="1"; shift ;;
            -h|--help)        CFG_ACTION="help"; shift ;;
            -v|--version)     CFG_ACTION="version"; shift ;;
            -w|--wallet)
                [ $# -ge 2 ] || die "Option $1 membutuhkan alamat wallet."
                CFG_WALLET="$2"; shift 2 ;;
            --wallet=*)       CFG_WALLET="${1#*=}"; shift ;;
            --nock)
                [ $# -ge 2 ] || die "Option $1 membutuhkan alamat Nockchain."
                CFG_NOCK_ADDR="$2"; shift 2 ;;
            --nock=*)         CFG_NOCK_ADDR="${1#*=}"; shift ;;
            -W|--worker)
                [ $# -ge 2 ] || die "Option $1 membutuhkan nama worker."
                CFG_WORKER="$2"; STATE_EXPLICIT_WORKER="1"; shift 2 ;;
            --worker=*)       CFG_WORKER="${1#*=}"; STATE_EXPLICIT_WORKER="1"; shift ;;
            -m|--mode)
                [ $# -ge 2 ] || die "Option $1 membutuhkan mode (prop|pps|solo)."
                CFG_MODE="$2"; shift 2 ;;
            --mode=*)         CFG_MODE="${1#*=}"; shift ;;
            -p|--pool)
                [ $# -ge 2 ] || die "Option $1 membutuhkan HOST:PORT."
                CFG_POOL="$2"; shift 2 ;;
            --pool=*)         CFG_POOL="${1#*=}"; shift ;;
            --backup-pool)
                [ $# -ge 2 ] || die "Option $1 membutuhkan HOST:PORT."
                CFG_BACKUP_POOL="$2"; shift 2 ;;
            --backup-pool=*)  CFG_BACKUP_POOL="${1#*=}"; shift ;;
            --no-auto-route)  CFG_AUTO_ROUTE="0"; shift ;;
            --install-dir)
                [ $# -ge 2 ] || die "Option $1 membutuhkan PATH."
                CFG_INSTALL_DIR="$2"; STATE_INSTALL_SOURCE="cli"; shift 2 ;;
            --install-dir=*)  CFG_INSTALL_DIR="${1#*=}"; STATE_INSTALL_SOURCE="cli"; shift ;;
            --miner-ver)
                [ $# -ge 2 ] || die "Option $1 membutuhkan versi (mis. 3.8.3)."
                CFG_MINER_VER="$2"; shift 2 ;;
            --miner-ver=*)    CFG_MINER_VER="${1#*=}"; shift ;;
            --miner-url)
                [ $# -ge 2 ] || die "Option $1 membutuhkan URL."
                CFG_MINER_URL="$2"; shift 2 ;;
            --miner-url=*)    CFG_MINER_URL="${1#*=}"; shift ;;
            --sha256)
                [ $# -ge 2 ] || die "Option $1 membutuhkan hash SHA-256."
                CFG_MINER_SHA256="$2"; shift 2 ;;
            --sha256=*)       CFG_MINER_SHA256="${1#*=}"; shift ;;
            --auto-deps)      CFG_AUTO_DEPS="1"; shift ;;
            --no-auto-deps)   CFG_AUTO_DEPS="0"; shift ;;
            --watchdog)       CFG_WATCHDOG="1"; shift ;;
            --no-watchdog)    CFG_WATCHDOG="0"; shift ;;
            --foreground)     CFG_FOREGROUND="1"; shift ;;
            --skip-selftest)  CFG_SKIP_SELFTEST="1"; shift ;;
            --allow-igpu)     CFG_ALLOW_IGPU="1"; shift ;;
            --log-file)
                [ $# -ge 2 ] || die "Option $1 membutuhkan PATH."
                CFG_LOG_FILE="$2"; STATE_CUSTOM_LOG="1"; shift 2 ;;
            --log-file=*)     CFG_LOG_FILE="${1#*=}"; STATE_CUSTOM_LOG="1"; shift ;;
            --err-log)
                [ $# -ge 2 ] || die "Option $1 membutuhkan PATH."
                CFG_ERR_LOG="$2"; STATE_CUSTOM_ERR="1"; shift 2 ;;
            --err-log=*)      CFG_ERR_LOG="${1#*=}"; STATE_CUSTOM_ERR="1"; shift ;;
            --debug)          CFG_DEBUG="1"; shift ;;
            --)               shift; break ;;
            -*)               die "Option tidak dikenal: $1 (lihat --help)" ;;
            *)                die "Argumen tak terduga: $1 (lihat --help)" ;;
        esac
    done
}

sys_init_runtime_paths() {
    STATE_UID="$(id -u 2>/dev/null || printf '0')"
    STATE_USER="$(id -un 2>/dev/null || printf 'unknown')"
    if [ "$STATE_UID" -eq 0 ]; then
        STATE_UNPRIVILEGED="0"
        STATE_RUNTIME_DIR="/tmp"
    else
        STATE_UNPRIVILEGED="1"
        STATE_RUNTIME_DIR="/tmp/miner_rt_${STATE_UID}"
    fi

    if [ -z "$CFG_WORKER" ]; then
        _hn="$(hostname 2>/dev/null || uname -n 2>/dev/null || printf 'rig1')"
        CFG_WORKER="$(sanitize_id "${_hn%%.*}")"
    fi
    STATE_WORKER_SAFE="$(sanitize_id "$CFG_WORKER")"
    CFG_WORKER="$STATE_WORKER_SAFE"

    [ "$STATE_CUSTOM_LOG" = "1" ] || CFG_LOG_FILE="${STATE_RUNTIME_DIR}/srbminer_${STATE_WORKER_SAFE}.log"
    [ "$STATE_CUSTOM_ERR" = "1" ] || CFG_ERR_LOG="${STATE_RUNTIME_DIR}/srbminer_wd_${STATE_WORKER_SAFE}.log"
    CFG_PID_FILE="${STATE_RUNTIME_DIR}/srbminer_${STATE_WORKER_SAFE}.pid"
    STATE_WATCHDOG_PID_FILE="${STATE_RUNTIME_DIR}/srbminer_wd_${STATE_WORKER_SAFE}.pid"
    STATE_WATCHDOG_SCRIPT="${STATE_RUNTIME_DIR}/srbminer_wd_${STATE_WORKER_SAFE}.sh"
    STATE_MANIFEST_FILE="${STATE_RUNTIME_DIR}/miner_manifest_${STATE_WORKER_SAFE}.env"
}

sys_refresh_install_paths() {
    STATE_MINER_VER_DASH="$(printf '%s' "$CFG_MINER_VER" | tr '.' '-')"
    if [ -n "$CFG_MINER_URL" ]; then
        STATE_MINER_URL_RESOLVED="$CFG_MINER_URL"
    else
        STATE_MINER_URL_RESOLVED="https://github.com/doktor83/SRBMiner-Multi/releases/download/${CFG_MINER_VER}/SRBMiner-Multi-${STATE_MINER_VER_DASH}-Linux.tar.gz"
    fi
    STATE_MINER_ARCHIVE="${STATE_INSTALL_DIR%/}/SRBMiner-Multi-${STATE_MINER_VER_DASH}-Linux.tar.gz"
    STATE_MINER_DIR="${STATE_INSTALL_DIR%/}/SRBMiner-Multi-${STATE_MINER_VER_DASH}"
    STATE_MINER_BIN="${STATE_MINER_DIR}/SRBMiner-MULTI"
    STATE_RUNNER_SCRIPT="${STATE_INSTALL_DIR%/}/run_${STATE_WORKER_SAFE}.sh"
}

# [3] Autonomous Telemetry Sensor & Decision Engine
vendor_name() {
    case "$1" in
        0x10de|0x10DE) printf 'NVIDIA' ;;
        0x1002)        printf 'AMD/ATI' ;;
        0x8086)        printf 'Intel' ;;
        0x1af4)        printf 'Virtio (Virtual)' ;;
        0x1234)        printf 'QEMU/Bochs (Virtual)' ;;
        0x1b36)        printf 'QXL (Virtual)' ;;
        0x15ad)        printf 'VMware (Virtual)' ;;
        0x1013)        printf 'Cirrus (Virtual)' ;;
        0x80ee)        printf 'VirtualBox (Virtual)' ;;
        0x1414)        printf 'Hyper-V (Virtual)' ;;
        0x1a03)        printf 'ASPEED BMC' ;;
        0x102b)        printf 'Matrox' ;;
        *)             printf 'Unknown(%s)' "$1" ;;
    esac
}

mark_vendor() {
    case "$1" in
        0x10de|0x10DE) STATE_HAS_NVIDIA_PCI="1" ;;
        0x1002)        STATE_HAS_AMD_PCI="1" ;;
        0x8086)        STATE_HAS_INTEL_PCI="1" ;;
        0x1af4|0x1234|0x1b36|0x15ad|0x1013|0x80ee|0x1414) STATE_HAS_VIRTUAL_GPU="1" ;;
    esac
}

auto_sense_system() {
    STATE_ARCH="$(uname -m 2>/dev/null || printf 'unknown')"
    case "$STATE_ARCH" in
        amd64) STATE_ARCH="x86_64" ;;
    esac
    STATE_KERNEL="$(uname -r 2>/dev/null || printf 'unknown')"

    if [ -r /etc/os-release ]; then
        STATE_OS_NAME="$(grep -m1 '^PRETTY_NAME=' /etc/os-release | cut -d= -f2- | tr -d '"' || true)"
        [ -z "$STATE_OS_NAME" ] && STATE_OS_NAME="$(grep -m1 '^NAME=' /etc/os-release | cut -d= -f2- | tr -d '"' || true)"
        STATE_OS_ID="$(grep -m1 '^ID=' /etc/os-release | cut -d= -f2- | tr -d '"' || true)"
    fi

    STATE_ENV_TYPE="Bare-metal / VM"
    if [ -f /.dockerenv ] || [ -f /run/.containerenv ]; then
        STATE_ENV_TYPE="Container"
    elif [ -r /proc/1/cgroup ] && grep -qiE 'docker|containerd|kubepods|lxc|podman' /proc/1/cgroup 2>/dev/null; then
        STATE_ENV_TYPE="Container"
    fi
    if command -v systemd-detect-virt >/dev/null 2>&1; then
        _v="$(systemd-detect-virt 2>/dev/null || true)"
        [ -n "$_v" ] && STATE_ENV_TYPE="${STATE_ENV_TYPE} (virt=${_v})"
    fi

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
    fi

    STATE_CPU_MODEL="$(grep -m1 -E '^(model name|Hardware|Processor)' /proc/cpuinfo 2>/dev/null | cut -d: -f2- | sed 's/^[[:space:]]*//' || true)"
    [ -n "$STATE_CPU_MODEL" ] || STATE_CPU_MODEL="unknown"
    STATE_CPU_CORES="$(command -v nproc >/dev/null 2>&1 && nproc 2>/dev/null || grep -c '^processor' /proc/cpuinfo 2>/dev/null || true)"
    is_uint "$STATE_CPU_CORES" || STATE_CPU_CORES="1"

    if [ -r /proc/meminfo ]; then
        _mt_kb="$(awk '/^MemTotal:/ {print $2; exit}' /proc/meminfo 2>/dev/null || true)"
        _ma_kb="$(awk '/^MemAvailable:/ {print $2; exit}' /proc/meminfo 2>/dev/null || true)"
        [ -z "$_ma_kb" ] && _ma_kb="$(awk '/^MemFree:/ {print $2; exit}' /proc/meminfo 2>/dev/null || true)"
        is_uint "${_mt_kb:-}" && STATE_MEM_TOTAL_MB=$(( _mt_kb / 1024 ))
        is_uint "${_ma_kb:-}" && STATE_MEM_AVAIL_MB=$(( _ma_kb / 1024 ))
    fi
}

auto_sense_libc() {
    STATE_LIBC="unknown"
    STATE_GCOMPAT_NOTE=""

    if command -v ldd >/dev/null 2>&1; then
        _ldd_ver="$(ldd --version 2>&1 | head -n 2 || true)"
        if printf '%s' "$_ldd_ver" | grep -qiE 'glibc|gnu libc'; then
            STATE_LIBC="glibc"
        elif printf '%s' "$_ldd_ver" | grep -qi 'musl'; then
            STATE_LIBC="musl"
        fi
    fi

    if [ "$STATE_LIBC" = "unknown" ]; then
        if [ -e /lib/x86_64-linux-gnu/libc.so.6 ] || [ -e /lib64/libc.so.6 ]; then
            STATE_LIBC="glibc"
        else
            for _m in /lib/ld-musl-*.so*; do
                [ -e "$_m" ] && STATE_LIBC="musl" && break
            done
        fi
    fi

    if [ "$STATE_LIBC" = "musl" ]; then
        for _ldr in /lib64/ld-linux-x86-64.so.2 /lib/ld-linux-x86-64.so.2; do
            if [ -e "$_ldr" ] || [ -L "$_ldr" ]; then
                STATE_GCOMPAT_NOTE="gcompat/stub terdeteksi (bukan GNU glibc penuh)"
                break
            fi
        done
    fi
}

auto_sense_gpu() {
    STATE_HAS_NVIDIA_PCI="0"
    STATE_HAS_AMD_PCI="0"
    STATE_HAS_INTEL_PCI="0"
    STATE_HAS_VIRTUAL_GPU="0"
    STATE_PCI_GPU_COUNT="0"
    STATE_DEV_NVIDIA_COUNT="0"
    STATE_DEV_DRI_RENDER_COUNT="0"
    STATE_DEV_KFD="0"
    STATE_NVIDIA_SMI_GPUS="0"
    _summary=""

    for _dev in /sys/bus/pci/devices/*; do
        [ -r "${_dev}/class" ] || continue
        _cls="$(cat "${_dev}/class" 2>/dev/null || true)"
        case "$_cls" in 0x03*) ;; *) continue ;; esac
        STATE_PCI_GPU_COUNT=$((STATE_PCI_GPU_COUNT + 1))
        _vnd="$(cat "${_dev}/vendor" 2>/dev/null || printf '?')"
        _did="$(cat "${_dev}/device" 2>/dev/null || printf '?')"
        mark_vendor "$_vnd"
        _vn="$(vendor_name "$_vnd")"
        _summary="${_summary}${_summary:+, }PCI:${_vn}(${_vnd}:${_did})"
    done

    for _d in /sys/class/drm/card* /sys/class/drm/renderD*; do
        [ -e "$_d" ] || continue
        _nm="${_d##*/}"
        case "$_nm" in
            *-Virtual-*)
                STATE_HAS_VIRTUAL_GPU="1"
                _summary="${_summary}${_summary:+, }DRM:${_nm}"
                ;;
            card[0-9]*|renderD[0-9]*)
                case "$_nm" in *-[A-Za-z]*) continue ;; esac
                if [ -r "${_d}/device/vendor" ]; then
                    _vnd="$(cat "${_d}/device/vendor" 2>/dev/null || printf '?')"
                    mark_vendor "$_vnd"
                fi
                ;;
        esac
    done

    for _n in /dev/nvidia[0-9]*; do [ -c "$_n" ] && STATE_DEV_NVIDIA_COUNT=$((STATE_DEV_NVIDIA_COUNT + 1)); done
    for _r in /dev/dri/renderD*; do [ -c "$_r" ] && STATE_DEV_DRI_RENDER_COUNT=$((STATE_DEV_DRI_RENDER_COUNT + 1)); done
    [ -c /dev/kfd ] && STATE_DEV_KFD="1"

    if command -v nvidia-smi >/dev/null 2>&1; then
        _nout="$(nvidia-smi -L 2>/dev/null || true)"
        if [ -n "$_nout" ]; then
            STATE_NVIDIA_SMI_GPUS="$(printf '%s\n' "$_nout" | grep -c '^GPU ' || true)"
            is_uint "$STATE_NVIDIA_SMI_GPUS" || STATE_NVIDIA_SMI_GPUS="0"
            if [ "$STATE_NVIDIA_SMI_GPUS" -gt 0 ]; then
                _nnames="$(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -n 2 | tr '\n' ',' | sed 's/,$//' || true)"
                _summary="NVIDIA x${STATE_NVIDIA_SMI_GPUS}${_nnames:+ (${_nnames})}"
            fi
        fi
    fi

    [ -n "$_summary" ] && STATE_GPU_SUMMARY="$_summary" || STATE_GPU_SUMMARY="tidak terdeteksi (CPU-only)"
}

# Read-only mount check untuk --plan; probe tulis/exec aktual saat eksekusi
dir_mount_is_noexec() {
    _check_path="$1"
    while [ ! -e "$_check_path" ] && [ "$_check_path" != "/" ]; do
        _check_path="$(dirname "$_check_path")"
    done
    _mp="$(df -P "$_check_path" 2>/dev/null | awk 'NR==2 {print $6}' || true)"
    [ -n "$_mp" ] && [ -r /proc/mounts ] || return 1
    _opts="$(awk -v mp="$_mp" '$2 == mp {print $4; exit}' /proc/mounts 2>/dev/null || true)"
    case ",${_opts}," in
        *,noexec,*) return 0 ;;
        *) return 1 ;;
    esac
}

dir_avail_mb() {
    _check_path="$1"
    while [ ! -e "$_check_path" ] && [ "$_check_path" != "/" ]; do
        _check_path="$(dirname "$_check_path")"
    done
    _kb="$(df -Pk "$_check_path" 2>/dev/null | awk 'NR==2 {print $4}' || true)"
    if is_uint "${_kb:-}"; then
        printf '%s' "$(( _kb / 1024 ))"
    else
        printf '0'
    fi
}

dir_probe_exec_write() {
    _d="$1"
    mkdir -p "$_d" 2>/dev/null || return 1
    [ -w "$_d" ] || return 1
    _f="${_d%/}/.exec_probe_$$"
    if ! printf '#!/bin/sh\nexit 0\n' > "$_f" 2>/dev/null; then
        rm -f "$_f" 2>/dev/null || true
        return 1
    fi
    chmod +x "$_f" 2>/dev/null || true
    if "$_f" 2>/dev/null; then
        rm -f "$_f" 2>/dev/null || true
        return 0
    fi
    rm -f "$_f" 2>/dev/null || true
    return 1
}

auto_choose_install_dir() {
    if [ "$CFG_INSTALL_DIR" != "auto" ]; then
        STATE_INSTALL_DIR="$CFG_INSTALL_DIR"
        sys_refresh_install_paths
        return 0
    fi

    _cands=""
    if [ "$STATE_UNPRIVILEGED" = "0" ]; then
        _cands="/var/tmp/srbminer /opt/srbminer /tmp/srbminer"
    else
        [ -n "${HOME:-}" ] && _cands="${HOME}/.local/share/srbminer"
        _cands="$_cands /var/tmp/srbminer_u${STATE_UID} /tmp/srbminer_u${STATE_UID}"
    fi

    for _cand in $_cands; do
        _mb="$(dir_avail_mb "$_cand")"
        if [ "$_mb" -lt 250 ]; then
            continue
        fi
        if dir_mount_is_noexec "$_cand"; then
            continue
        fi
        if [ "$CFG_ACTION" = "run" ]; then
            dir_probe_exec_write "$_cand" || continue
        else
            _anc="$_cand"
            while [ ! -e "$_anc" ] && [ "$_anc" != "/" ]; do _anc="$(dirname "$_anc")"; done
            [ -w "$_anc" ] || continue
        fi
        STATE_INSTALL_DIR="$_cand"
        STATE_INSTALL_SOURCE="auto (exec OK, ${_mb} MB bebas)"
        sys_refresh_install_paths
        return 0
    done

    STATE_INSTALL_DIR="${STATE_RUNTIME_DIR}/srbminer"
    STATE_INSTALL_SOURCE="fallback"
    sys_refresh_install_paths
}

# Uji konektivitas TCP ke HOST:PORT (return 0=reachable, 1=unreachable, 2=unknown)
net_tcp_reachable() {
    _hp="${1#stratum+tcp://}"
    _hp="${_hp#stratum+ssl://}"
    _hp="${_hp#ssl://}"
    _host="${_hp%:*}"
    _port="${_hp##*:}"
    is_uint "$_port" || return 2

    if command -v python3 >/dev/null 2>&1; then
        python3 -c "import socket,sys; h,p=sys.argv[1],int(sys.argv[2]); s=socket.socket(socket.AF_INET,socket.SOCK_STREAM); s.settimeout(3); rc=s.connect_ex((h,p)); s.close(); sys.exit(0 if rc==0 else 1)" "$_host" "$_port" >/dev/null 2>&1 && return 0 || return 1
    fi
    if command -v curl >/dev/null 2>&1; then
        _out="$(curl -s --connect-timeout 3 --max-time 3 "telnet://${_host}:${_port}" </dev/null 2>&1 || true)"
        case "$_out" in
            *"Connected"*|*"Empty reply"*|*"Operation timed out"*|*"recv failure"*)
                printf '%s' "$_out" | grep -qiE 'refused|could not resolve|failed to connect|timed out' && return 1 || return 0
                ;;
        esac
    fi
    return 2
}

auto_decide_pool() {
    STATE_SELECTED_POOL="$CFG_POOL"
    _rc=0
    net_tcp_reachable "$CFG_POOL" || _rc=$?
    case "$_rc" in
        0)
            STATE_POOL_STATUS="REACHABLE"
            return 0 ;;
        2)
            STATE_POOL_STATUS="SKIPPED (no TCP probe tool)"
            return 0 ;;
    esac

    STATE_POOL_STATUS="UNREACHABLE"
    if [ "$CFG_AUTO_ROUTE" != "1" ]; then
        return 0
    fi

    _fb_list=""
    [ -n "$CFG_BACKUP_POOL" ] && _fb_list="$CFG_BACKUP_POOL"
    case "$CFG_POOL" in
        *luckypool.io:*)
            _lp_route="$(printf '%s' "$CFG_POOL" | sed 's/luckypool\.io/lproute.com/')"
            _fb_list="${_fb_list}${_fb_list:+ }${_lp_route}"
            ;;
    esac

    for _fb in $_fb_list; do
        if net_tcp_reachable "$_fb"; then
            log_warn "Pool utama ($CFG_POOL) tak terjangkau; beralih ke fallback ($_fb)."
            STATE_SELECTED_POOL="$_fb"
            STATE_POOL_STATUS="FALLBACK REACHABLE (dari $CFG_POOL)"
            return 0
        fi
    done
}

auto_decide_execution_plan() {
    auto_sense_system
    auto_sense_libc
    auto_sense_gpu

    STATE_COMPATIBLE="0"
    STATE_INCOMPAT_REASON=""

    if [ "$STATE_ARCH" != "x86_64" ]; then
        STATE_TOPOLOGY_ID="T5"
        STATE_TOPOLOGY_DESC="Arsitektur Tidak Didukung (${STATE_ARCH})"
        STATE_INCOMPAT_REASON="SRBMiner-Multi Linux hanya menyediakan binary x86_64 (terdeteksi: ${STATE_ARCH})."
    elif [ "$STATE_LIBC" = "musl" ]; then
        STATE_TOPOLOGY_ID="T5"
        STATE_TOPOLOGY_DESC="Alpine / musl libc (${STATE_OS_ID})"
        STATE_INCOMPAT_REASON="Binary tertutup SRBMiner-MULTI membutuhkan GNU glibc penuh; musl${STATE_GCOMPAT_NOTE:+ + gcompat} menyebabkan Bus error."
    elif [ "$STATE_NVIDIA_SMI_GPUS" -gt 1 ]; then
        STATE_TOPOLOGY_ID="T1"
        STATE_TOPOLOGY_DESC="Multi-GPU NVIDIA (${STATE_NVIDIA_SMI_GPUS} unit siap)"
        STATE_COMPATIBLE="1"
    elif [ "$STATE_NVIDIA_SMI_GPUS" -eq 1 ]; then
        STATE_TOPOLOGY_ID="T2"
        STATE_TOPOLOGY_DESC="Single-GPU NVIDIA (1 unit siap)"
        STATE_COMPATIBLE="1"
    elif [ "$STATE_HAS_AMD_PCI" = "1" ] && { [ "$STATE_DEV_KFD" = "1" ] || [ "$STATE_DEV_DRI_RENDER_COUNT" -gt 0 ]; }; then
        STATE_TOPOLOGY_ID="T3"
        STATE_TOPOLOGY_DESC="GPU AMD Diskrit + Device Node (OpenCL/ROCm)"
        STATE_COMPATIBLE="1"
    elif [ "$STATE_HAS_NVIDIA_PCI" = "1" ]; then
        STATE_TOPOLOGY_ID="T4"
        STATE_TOPOLOGY_DESC="GPU NVIDIA di PCI, Driver/Passthrough Belum Siap"
        STATE_INCOMPAT_REASON="PCI NVIDIA terdeteksi tetapi nvidia-smi / /dev/nvidia* tidak aktif. Pasang driver NVIDIA atau aktifkan --gpus all pada container."
    elif [ "$STATE_HAS_AMD_PCI" = "1" ]; then
        STATE_TOPOLOGY_ID="T4"
        STATE_TOPOLOGY_DESC="GPU AMD di PCI, Device Node Belum Diteruskan"
        STATE_INCOMPAT_REASON="PCI AMD terdeteksi tetapi /dev/kfd dan /dev/dri/renderD* tidak tersedia. Pasang driver/ROCm atau teruskan device ke container."
    elif [ "$STATE_HAS_INTEL_PCI" = "1" ]; then
        STATE_TOPOLOGY_ID="T4"
        STATE_TOPOLOGY_DESC="Intel GPU/iGPU Terdeteksi"
        if [ "$CFG_ALLOW_IGPU" = "1" ]; then
            STATE_COMPATIBLE="1"
        else
            STATE_INCOMPAT_REASON="Hanya GPU Intel (umumnya iGPU) terdeteksi. Tidak optimal untuk pearlhash (pakai --allow-igpu jika tetap ingin mencoba)."
        fi
    elif [ "$STATE_DEV_DRI_RENDER_COUNT" -gt 0 ] && [ "$STATE_HAS_VIRTUAL_GPU" = "0" ]; then
        STATE_TOPOLOGY_ID="T3"
        STATE_TOPOLOGY_DESC="DRI Render Node Ada (Vendor PCI Tersembunyi — butuh probe)"
        STATE_COMPATIBLE="1"
    else
        STATE_TOPOLOGY_ID="T5"
        STATE_TOPOLOGY_DESC="CPU-only / Display Virtual (${STATE_ENV_TYPE})"
        STATE_INCOMPAT_REASON="Tidak ada GPU fisik NVIDIA/AMD yang siap dipakai untuk algoritma GPU pearlhash."
    fi

    auto_choose_install_dir
    if [ "$CFG_ACTION" = "plan" ] || [ "$CFG_ACTION" = "check" ] || [ "$STATE_COMPATIBLE" = "1" ]; then
        auto_decide_pool
    fi

    if [ "$CFG_AUTO_DEPS" = "auto" ]; then
        if [ "$STATE_COMPATIBLE" = "1" ] && [ "$STATE_UNPRIVILEGED" = "0" ] && [ "$STATE_PKG_MGR" != "none" ] && [ "$STATE_LIBC" = "glibc" ]; then
            CFG_AUTO_DEPS="1"
        else
            CFG_AUTO_DEPS="0"
        fi
    fi

    if [ "$CFG_FOREGROUND" = "1" ]; then
        CFG_WATCHDOG="0"
    elif [ "$CFG_WATCHDOG" = "auto" ]; then
        CFG_WATCHDOG="1"
    fi
}

auto_print_plan() {
    _verdict="\033[1;31mTIDAK KOMPATIBEL (STOP)\033[0m"
    [ "$STATE_COMPATIBLE" = "1" ] && _verdict="\033[1;32mKOMPATIBEL (LANJUT)\033[0m"
    _wdisplay="${CFG_WALLET:-(belum diisi — wajib saat run)}"
    [ -n "$CFG_NOCK_ADDR" ] && _wdisplay="${_wdisplay}+${CFG_NOCK_ADDR}"

    printf '\n\033[1;34m┌──────────────────────────────────────────────────────────────┐\033[0m\n' >&2
    printf '\033[1;34m│\033[0m  \033[1mAutonomous Miner Engine Plan\033[0m (v%s)                       \033[1;34m│\033[0m\n' "$SCRIPT_VERSION" >&2
    printf '\033[1;34m├──────────────────────────────────────────────────────────────┤\033[0m\n' >&2
    printf '\033[1;34m│\033[0m  Topology    : \033[1;36m[%s]\033[0m %s\n' "$STATE_TOPOLOGY_ID" "$STATE_TOPOLOGY_DESC" >&2
    printf '\033[1;34m│\033[0m  Verdict     : %b\n' "$_verdict" >&2
    [ -n "$STATE_INCOMPAT_REASON" ] && printf '\033[1;34m│\033[0m  Alasan      : %s\n' "$STATE_INCOMPAT_REASON" >&2
    printf '\033[1;34m│\033[0m  OS / Env    : %s | %s | %s\n' "$STATE_OS_NAME" "$STATE_ARCH" "$STATE_ENV_TYPE" >&2
    printf '\033[1;34m│\033[0m  Libc        : %s%s\n' "$STATE_LIBC" "${STATE_GCOMPAT_NOTE:+ (${STATE_GCOMPAT_NOTE})}" >&2
    printf '\033[1;34m│\033[0m  CPU / RAM   : %s (%s vCPU) | %s/%s MB bebas\n' "$STATE_CPU_MODEL" "$STATE_CPU_CORES" "$STATE_MEM_AVAIL_MB" "$STATE_MEM_TOTAL_MB" >&2
    printf '\033[1;34m│\033[0m  GPU         : %s\n' "$STATE_GPU_SUMMARY" >&2
    printf '\033[1;34m│\033[0m  DevNodes    : /dev/nvidia*=%s | /dev/dri/renderD*=%s | /dev/kfd=%s\n' "$STATE_DEV_NVIDIA_COUNT" "$STATE_DEV_DRI_RENDER_COUNT" "$STATE_DEV_KFD" >&2
    printf '\033[1;34m│\033[0m  Install Dir : %s (%s)\n' "$STATE_INSTALL_DIR" "$STATE_INSTALL_SOURCE" >&2
    printf '\033[1;34m│\033[0m  Miner       : SRBMiner-Multi v%s (pearlhash)\n' "$CFG_MINER_VER" >&2
    printf '\033[1;34m│\033[0m  Pool        : %s (%s)\n' "$STATE_SELECTED_POOL" "$STATE_POOL_STATUS" >&2
    printf '\033[1;34m│\033[0m  Mode/Worker : %s | worker=%s | watchdog=%s | auto-deps=%s\n' "$CFG_MODE" "$CFG_WORKER" "$CFG_WATCHDOG" "$CFG_AUTO_DEPS" >&2
    printf '\033[1;34m│\033[0m  Wallet      : %s\n' "$_wdisplay" >&2
    printf '\033[1;34m└──────────────────────────────────────────────────────────────┘\033[0m\n' >&2
}

validate_wallet_and_mode() {
    # Izinkan pengguna memasukkan awalan pps: atau solo: langsung di --wallet
    case "$CFG_WALLET" in
        pps:*)  CFG_MODE="pps";  CFG_WALLET="${CFG_WALLET#pps:}" ;;
        solo:*) CFG_MODE="solo"; CFG_WALLET="${CFG_WALLET#solo:}" ;;
    esac

    case "$CFG_MODE" in
        prop|pps|solo) ;;
        *) die "Mode tidak valid: '$CFG_MODE' (pilih: prop, pps, atau solo)." ;;
    esac

    [ -n "$CFG_WALLET" ] || die "Wajib menyertakan --wallet prl1... (atau ENV WALLET) untuk memulai mining."

    case "$CFG_WALLET" in
        tprl1*|rprl1*) die "Alamat '$CFG_WALLET' adalah jaringan TESTNET. Gunakan alamat mainnet berawalan prl1..." ;;
        0x*|0X*)       die "Alamat 0x... tidak didukung untuk Pearl mainnet. Gunakan alamat native berawalan prl1..." ;;
        prl1*)         ;;
        *)             die "Format alamat wallet tidak sesuai Pearl mainnet (harus berawalan prl1...): $CFG_WALLET" ;;
    esac

    case "$CFG_WALLET" in
        *[!A-Za-z0-9]*) die "Alamat wallet mengandung karakter tidak valid: $CFG_WALLET" ;;
    esac

    if [ -n "$CFG_NOCK_ADDR" ]; then
        case "$CFG_NOCK_ADDR" in
            0x*|0X*) die "Nockchain merge mining wajib memakai alamat native Nockchain, bukan token Base 0x..." ;;
            *[!A-Za-z0-9_-]*) die "Alamat Nockchain mengandung karakter tidak valid." ;;
        esac
    fi

    STATE_FULL_WALLET="$CFG_WALLET"
    [ -n "$CFG_NOCK_ADDR" ] && STATE_FULL_WALLET="${STATE_FULL_WALLET}+${CFG_NOCK_ADDR}"
    case "$CFG_MODE" in
        pps)  STATE_FULL_WALLET="pps:${STATE_FULL_WALLET}" ;;
        solo) STATE_FULL_WALLET="solo:${STATE_FULL_WALLET}" ;;
    esac
}

# [4] Provisioning Engine (Minimal Dependencies + Verified Binary)
pkg_install_minimal_deps() {
    [ "$CFG_AUTO_DEPS" = "1" ] || return 0
    _need=""
    command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1 || _need="${_need} curl"
    command -v tar >/dev/null 2>&1  || _need="${_need} tar"
    command -v gzip >/dev/null 2>&1 || _need="${_need} gzip"
    command -v lspci >/dev/null 2>&1 || _need="${_need} pciutils"
    if [ "$STATE_HAS_AMD_PCI" = "1" ] && ! command -v clinfo >/dev/null 2>&1; then
        _need="${_need} clinfo"
    fi
    [ -n "$_need" ] || return 0

    log_info "Memasang utilitas dasar yang kurang:${_need} (${STATE_PKG_MGR})..."
    case "$STATE_DISTRO" in
        debian)
            export DEBIAN_FRONTEND=noninteractive
            try_cmd apt-get update -y >/dev/null 2>&1 || true
            # shellcheck disable=SC2086
            try_cmd apt-get install -y --no-install-recommends ca-certificates $_need >/dev/null 2>&1 || \
                log_warn "Sebagian paket apt gagal dipasang; melanjutkan jika tool inti tersedia."
            ;;
        rhel)
            # shellcheck disable=SC2086
            try_cmd "$STATE_PKG_MGR" install -y ca-certificates $_need >/dev/null 2>&1 || true
            ;;
        arch)
            # shellcheck disable=SC2086
            try_cmd pacman -S --noconfirm --needed ca-certificates $_need >/dev/null 2>&1 || true
            ;;
        suse)
            # shellcheck disable=SC2086
            try_cmd zypper --non-interactive install -y ca-certificates $_need >/dev/null 2>&1 || true
            ;;
    esac
}

archive_verify_tgz() {
    _arch_file="$1"
    [ -s "$_arch_file" ] || return 1

    if command -v file >/dev/null 2>&1; then
        _ftype="$(file -b "$_arch_file" 2>/dev/null || true)"
        case "$_ftype" in
            *HTML*|*ASCII*|*UTF-8*)
                log_err "File terunduh bukan arsip gzip melainkan teks/HTML: $_ftype (cek URL rilis/404)"
                return 1 ;;
        esac
    else
        _head="$(head -c 256 "$_arch_file" 2>/dev/null || true)"
        if printf '%s' "$_head" | grep -qiE '<!doctype|<html|404 not found'; then
            log_err "File terunduh berisi halaman HTML/error, bukan arsip tar.gz."
            return 1
        fi
    fi

    if [ -n "$CFG_MINER_SHA256" ]; then
        command -v sha256sum >/dev/null 2>&1 || die "sha256sum tidak tersedia untuk verifikasi --sha256."
        _actual="$(sha256sum "$_arch_file" | awk '{print $1}')"
        if [ "$_actual" != "$CFG_MINER_SHA256" ]; then
            die "Checksum SHA-256 tidak cocok! Diharapkan: $CFG_MINER_SHA256 | Aktual: $_actual"
        fi
        log_ok "Checksum SHA-256 cocok."
    fi

    if ! tar -tzf "$_arch_file" >/dev/null 2>&1; then
        log_err "Arsip '$_arch_file' gagal diverifikasi dengan tar -tzf (rusak atau bukan gzip)."
        return 1
    fi
    return 0
}

miner_provision_binary() {
    mkdir -p "$STATE_RUNTIME_DIR" "$STATE_INSTALL_DIR" || die "Gagal membuat direktori: $STATE_INSTALL_DIR"
    dir_probe_exec_write "$STATE_INSTALL_DIR" || die "Direktori '$STATE_INSTALL_DIR' tidak bisa ditulis atau di-mount noexec. Gunakan --install-dir ke partisi exec."

    _mb="$(dir_avail_mb "$STATE_INSTALL_DIR")"
    [ "$_mb" -ge 150 ] || die "Ruang disk di '$STATE_INSTALL_DIR' terlalu kecil (${_mb} MB, butuh >=150 MB)."

    if [ -x "$STATE_MINER_BIN" ]; then
        log_ok "Binary SRBMiner-MULTI sudah tersedia: $STATE_MINER_BIN"
        return 0
    fi

    if [ -s "$STATE_MINER_ARCHIVE" ] && archive_verify_tgz "$STATE_MINER_ARCHIVE"; then
        log_info "Menggunakan arsip lokal yang valid: $STATE_MINER_ARCHIVE"
    else
        rm -f "$STATE_MINER_ARCHIVE" 2>/dev/null || true
        log_info "Mengunduh SRBMiner-Multi v${CFG_MINER_VER}: $STATE_MINER_URL_RESOLVED"
        net_download "$STATE_MINER_URL_RESOLVED" "$STATE_MINER_ARCHIVE" || die "Gagal mengunduh arsip dari $STATE_MINER_URL_RESOLVED"
        if ! archive_verify_tgz "$STATE_MINER_ARCHIVE"; then
            rm -f "$STATE_MINER_ARCHIVE" 2>/dev/null || true
            die "Unduhan gagal verifikasi arsip tar.gz."
        fi
    fi

    log_info "Mengekstrak arsip ke $STATE_INSTALL_DIR ..."
    tar -xzf "$STATE_MINER_ARCHIVE" -C "$STATE_INSTALL_DIR" || die "Gagal mengekstrak $STATE_MINER_ARCHIVE"

    if [ ! -f "$STATE_MINER_BIN" ]; then
        _found="$(find "$STATE_INSTALL_DIR" -maxdepth 3 -name 'SRBMiner-MULTI' -type f 2>/dev/null | head -n 1 || true)"
        [ -n "$_found" ] || die "Binary SRBMiner-MULTI tidak ditemukan setelah ekstrak di $STATE_INSTALL_DIR."
        STATE_MINER_BIN="$_found"
        STATE_MINER_DIR="$(dirname "$_found")"
    fi
    chmod +x "$STATE_MINER_BIN"
    log_ok "SRBMiner-MULTI siap: $STATE_MINER_BIN"
}

miner_probe_devices() {
    _probe_out="${STATE_RUNTIME_DIR}/srb_probe_$$.log"
    register_cleanup "$_probe_out"

    log_info "Memvalidasi binary & deteksi perangkat dengan --list-devices..."
    _rc=0
    (cd "$STATE_MINER_DIR" && "$STATE_MINER_BIN" --list-devices > "$_probe_out" 2>&1) || _rc=$?

    if [ "$_rc" -ge 128 ]; then
        log_err "SRBMiner-MULTI crash dengan sinyal (exit=$_rc):"
        cat "$_probe_out" >&2 2>/dev/null || true
        die "Binary crash pada host ini (incompatibilitas runtime/driver/CPU)."
    fi

    if grep -qiE 'Bus error|Segmentation fault|Exec format error|not found' "$_probe_out" 2>/dev/null; then
        cat "$_probe_out" >&2 2>/dev/null || true
        die "Binary gagal dieksekusi saat probe perangkat."
    fi

    _gpu_hits="$(grep -ciE 'GPU[[:space:]]*[0-9]|GeForce|RTX|GTX|Tesla|Quadro|Radeon|AMD|NVIDIA|Device[[:space:]]*#' "$_probe_out" 2>/dev/null || true)"
    is_uint "$_gpu_hits" || _gpu_hits="0"
    STATE_DEVICE_PROBE_COUNT="$_gpu_hits"

    if grep -qiE 'no gpu|0 gpu|no devices|no opencl platforms|cuda driver version is insufficient' "$_probe_out" 2>/dev/null || [ "$_gpu_hits" -eq 0 ]; then
        log_err "SRBMiner-MULTI tidak mendeteksi GPU yang didukung untuk pearlhash:"
        cat "$_probe_out" >&2 2>/dev/null || true
        die "Konfigurasi & launch dibatalkan agar tidak menjalankan proses sia-sia."
    fi

    log_ok "Probe GPU lolos (baris terdeteksi: $_gpu_hits):"
    sed 's/^/  | /' "$_probe_out" >&2 | head -n 20
}

# [5] Process Hygiene, Runner Script & Watchdog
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
    _uniq=""
    for _tp in $_pids; do
        is_uint "$_tp" || continue
        case " $_uniq " in *" $_tp "*) continue ;; esac
        if [ "$STATE_UNPRIVILEGED" = "1" ] && proc_is_pid_alive "$_tp"; then
            _ouid="$(proc_pid_owner_uid "$_tp")"
            if [ -n "$_ouid" ] && [ "$_ouid" != "$STATE_UID" ]; then
                log_err "Tidak punya izin menghentikan PID $_tp (milik UID $_ouid)."
                return 1
            fi
        fi
        _uniq="$_uniq $_tp"
    done
    [ -n "$_uniq" ] || return 0

    for _tp in $_uniq; do kill "$_tp" 2>/dev/null || true; done
    _i=0
    while [ "$_i" -lt 10 ]; do
        _alive=""
        for _tp in $_uniq; do
            proc_is_pid_alive "$_tp" && _alive="$_alive $_tp" || true
        done
        [ -z "$_alive" ] && return 0
        sleep_brief
        _i=$((_i + 1))
    done

    for _tp in ${_alive:-}; do kill -9 "$_tp" 2>/dev/null || true; done
    sleep_brief
    for _tp in $_uniq; do
        proc_is_pid_alive "$_tp" && return 1 || true
    done
    return 0
}

proc_match_miner_pids() {
    _wk="$1"
    for _pd in /proc/[0-9]*; do
        [ -s "${_pd}/cmdline" ] || continue
        _cpid="${_pd#/proc/}"
        [ "$_cpid" != "$$" ] || continue
        [ "$STATE_UNPRIVILEGED" = "1" ] && [ ! -O "$_pd" ] && continue
        _cmd="$(tr '\000' ' ' < "${_pd}/cmdline" 2>/dev/null || true) "
        case "$_cmd" in
            *"SRBMiner-MULTI"*" --worker ${_wk} "*)
                proc_is_pid_alive "$_cpid" && printf '%s\n' "$_cpid" || true ;;
        esac
    done
}

proc_match_watchdog_pids() {
    _wds="$1"
    for _pd in /proc/[0-9]*; do
        [ -s "${_pd}/cmdline" ] || continue
        _cpid="${_pd#/proc/}"
        [ "$_cpid" != "$$" ] || continue
        [ "$STATE_UNPRIVILEGED" = "1" ] && [ ! -O "$_pd" ] && continue
        _cmd="$(tr '\000' ' ' < "${_pd}/cmdline" 2>/dev/null || true)"
        case "$_cmd" in
            *"$_wds"*)
                proc_is_pid_alive "$_cpid" && printf '%s\n' "$_cpid" || true ;;
        esac
    done
}

proc_stop_worker() {
    _rc=0
    # 1. Hentikan watchdog terlebih dahulu agar tidak melakukan respawn saat shutdown
    _w_targets=""
    for _rdir in "$STATE_RUNTIME_DIR" /tmp; do
        _wp="$(proc_read_alive_pid "${_rdir}/srbminer_wd_${STATE_WORKER_SAFE}.pid" || true)"
        [ -n "$_wp" ] && _w_targets="$_w_targets $_wp"
        _ws="$(proc_match_watchdog_pids "${_rdir}/srbminer_wd_${STATE_WORKER_SAFE}.sh" | tr '\n' ' ' || true)"
        [ -n "$_ws" ] && _w_targets="$_w_targets $_ws"
    done
    if [ -n "$_w_targets" ]; then
        log_info "Menghentikan watchdog untuk worker '${STATE_WORKER_SAFE}'..."
        proc_terminate_pids "$_w_targets" || _rc=1
    fi
    for _rdir in "$STATE_RUNTIME_DIR" /tmp; do
        rm -f "${_rdir}/srbminer_wd_${STATE_WORKER_SAFE}.pid" "${_rdir}/srbminer_wd_${STATE_WORKER_SAFE}.sh" 2>/dev/null || true
    done

    # 2. Hentikan proses SRBMiner-MULTI untuk worker terkait
    _m_targets=""
    for _rdir in "$STATE_RUNTIME_DIR" /tmp; do
        _mp="$(proc_read_alive_pid "${_rdir}/srbminer_${STATE_WORKER_SAFE}.pid" || true)"
        [ -n "$_mp" ] && _m_targets="$_m_targets $_mp"
    done
    _ms="$(proc_match_miner_pids "$STATE_WORKER_SAFE" | tr '\n' ' ' || true)"
    [ -n "$_ms" ] && _m_targets="$_m_targets $_ms"
    if [ -n "$_m_targets" ]; then
        log_info "Menghentikan SRBMiner-MULTI untuk worker '${STATE_WORKER_SAFE}'..."
        proc_terminate_pids "$_m_targets" || _rc=1
    fi
    for _rdir in "$STATE_RUNTIME_DIR" /tmp; do
        rm -f "${_rdir}/srbminer_${STATE_WORKER_SAFE}.pid" 2>/dev/null || true
    done
    return "$_rc"
}

miner_write_runner() {
    log_info "Membuat runner script: $STATE_RUNNER_SCRIPT"
    cat << RUNNER > "$STATE_RUNNER_SCRIPT"
#!/bin/sh
# Runner transparan hasil generate setup-miner.sh v${SCRIPT_VERSION}
cd '${STATE_MINER_DIR}' || exit 1
exec '${STATE_MINER_BIN}' \\
  --algorithm pearlhash \\
  --pool '${STATE_SELECTED_POOL}' \\
  --wallet '${STATE_FULL_WALLET}' \\
  --worker '${STATE_WORKER_SAFE}'
RUNNER
    chmod +x "$STATE_RUNNER_SCRIPT"
}

miner_start() {
    mkdir -p "$(dirname "$CFG_LOG_FILE")" "$(dirname "$CFG_ERR_LOG")" 2>/dev/null || true
    if [ "$CFG_FOREGROUND" = "1" ]; then
        log_info "Menjalankan SRBMiner-MULTI di foreground (Ctrl+C untuk berhenti)..."
        manifest_write
        exec /bin/sh "$STATE_RUNNER_SCRIPT"
    fi

    log_info "Menjalankan SRBMiner-MULTI di background (log: $CFG_LOG_FILE)..."
    nohup /bin/sh "$STATE_RUNNER_SCRIPT" > "$CFG_LOG_FILE" 2>&1 &
    STATE_MINER_PID=$!
    printf '%s\n' "$STATE_MINER_PID" > "$CFG_PID_FILE"
}

test_verify_runtime() {
    if [ "$CFG_SKIP_SELFTEST" = "1" ]; then
        STATE_SELFTEST_STATUS="SKIPPED (--skip-selftest)"
        return 0
    fi

    log_info "Menjalankan self-test startup (memantau proses & log awal)..."
    _t=0
    while [ "$_t" -lt 6 ]; do
        if ! proc_is_pid_alive "$STATE_MINER_PID"; then
            log_err "Miner berhenti prematur pada detik ke-$_t. Isi log ($CFG_LOG_FILE):"
            tail -n 30 "$CFG_LOG_FILE" >&2 2>/dev/null || true
            rm -f "$CFG_PID_FILE" 2>/dev/null || true
            exit 1
        fi
        sleep 1
        _t=$((_t + 1))
    done

    if grep -qiE 'Bus error|Segmentation fault|Exec format error|not found|Permission denied|No devices found|No GPU|0 GPU|No OpenCL platforms|CUDA driver version is insufficient' "$CFG_LOG_FILE" 2>/dev/null; then
        log_err "Terdeteksi error fatal di log miner ($CFG_LOG_FILE):"
        tail -n 30 "$CFG_LOG_FILE" >&2 2>/dev/null || true
        proc_stop_worker || true
        exit 1
    fi

    STATE_SELFTEST_STATUS="RUNNING (PID ${STATE_MINER_PID} stabil >=6s tanpa error fatal)"
    log_ok "Self-test awal lolos."
}

watchdog_start_daemon() {
    [ "$CFG_WATCHDOG" = "1" ] || return 0
    log_info "Menjalankan watchdog supervisor dengan circuit breaker (${STATE_WATCHDOG_PID_FILE})..."
    cat << WDSCRIPT > "$STATE_WATCHDOG_SCRIPT"
#!/bin/sh
# Auto-generated watchdog oleh setup-miner.sh (worker: ${STATE_WORKER_SAFE})
trap 'rm -f "${STATE_WATCHDOG_PID_FILE}" 2>/dev/null || true; exit 0' INT TERM

wd_pid_alive() {
    [ -n "\$1" ] && kill -0 "\$1" 2>/dev/null || return 1
    if [ -r "/proc/\$1/status" ]; then
        grep -Eq '^State:[[:space:]]+Z' "/proc/\$1/status" 2>/dev/null && return 1
    fi
    return 0
}

_crash_cnt=0
_win_start="\$(date +%s 2>/dev/null || echo 0)"

while :; do
    sleep 5
    _mpid=""
    [ -f "${CFG_PID_FILE}" ] && _mpid="\$(cat "${CFG_PID_FILE}" 2>/dev/null || true)"
    if ! wd_pid_alive "\$_mpid"; then
        _now="\$(date +%s 2>/dev/null || echo 0)"
        if [ "\$_now" -gt 0 ] 2>/dev/null && [ "\$_win_start" -gt 0 ] 2>/dev/null; then
            if [ \$(( _now - _win_start )) -gt 60 ]; then
                _win_start="\$_now"
                _crash_cnt=0
            fi
        fi
        _crash_cnt=\$(( _crash_cnt + 1 ))
        if [ "\$_crash_cnt" -gt 5 ]; then
            printf '[%s] [WATCHDOG] [ERR] Circuit breaker aktif (>5 restart beruntun); menghentikan respawn.\\n' "\$(date -u '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || echo now)" >> "${CFG_ERR_LOG}"
            rm -f "${STATE_WATCHDOG_PID_FILE}" 2>/dev/null || true
            exit 1
        fi
        printf '[%s] [WATCHDOG] Miner (PID %s) mati; restart #%s...\\n' "\$(date -u '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || echo now)" "\${_mpid:-none}" "\$_crash_cnt" >> "${CFG_ERR_LOG}"
        nohup /bin/sh "${STATE_RUNNER_SCRIPT}" >> "${CFG_LOG_FILE}" 2>&1 &
        printf '%s\\n' "\$!" > "${CFG_PID_FILE}"
    fi
done
WDSCRIPT
    chmod +x "$STATE_WATCHDOG_SCRIPT"
    nohup /bin/sh "$STATE_WATCHDOG_SCRIPT" >/dev/null 2>&1 &
    STATE_WATCHDOG_PID=$!
    printf '%s\n' "$STATE_WATCHDOG_PID" > "$STATE_WATCHDOG_PID_FILE"
}

# [6] Manifest, Status & Stop Lifecycle
manifest_write() {
    cat << MANIFEST > "$STATE_MANIFEST_FILE"
MANIFEST_VERSION="${SCRIPT_VERSION}"
MANIFEST_TOPOLOGY="${STATE_TOPOLOGY_ID}"
MANIFEST_WORKER="${STATE_WORKER_SAFE}"
MANIFEST_MODE="${CFG_MODE}"
MANIFEST_POOL="${STATE_SELECTED_POOL}"
MANIFEST_WALLET="${STATE_FULL_WALLET}"
MANIFEST_INSTALL_DIR="${STATE_INSTALL_DIR}"
MANIFEST_MINER_BIN="${STATE_MINER_BIN}"
MANIFEST_RUNNER="${STATE_RUNNER_SCRIPT}"
MANIFEST_LOG="${CFG_LOG_FILE}"
MANIFEST_ERR_LOG="${CFG_ERR_LOG}"
MANIFEST_PID_FILE="${CFG_PID_FILE}"
MANIFEST_WD_PID_FILE="${STATE_WATCHDOG_PID_FILE}"
MANIFEST
}

print_ready_banner() {
    _wd_label="off"
    [ "$CFG_WATCHDOG" = "1" ] && [ -n "$STATE_WATCHDOG_PID" ] && _wd_label="ACTIVE (PID $STATE_WATCHDOG_PID)"

    printf '\n\033[1;36m┌──────────────────────────────────────────────────────────────┐\033[0m\n'
    printf '\033[1;36m│\033[0m  \033[1mPearl GPU Miner Running\033[0m (v%s)                            \033[1;36m│\033[0m\n' "$SCRIPT_VERSION"
    printf '\033[1;36m├──────────────────────────────────────────────────────────────┤\033[0m\n'
    printf '\033[1;36m│\033[0m  Topology    : [%s] %s\n' "$STATE_TOPOLOGY_ID" "$STATE_TOPOLOGY_DESC"
    printf '\033[1;36m│\033[0m  Miner PID   : \033[1;32mRUNNING\033[0m (PID %s) | Worker: %s\n' "$STATE_MINER_PID" "$STATE_WORKER_SAFE"
    printf '\033[1;36m│\033[0m  Watchdog    : %s\n' "$_wd_label"
    printf '\033[1;36m│\033[0m  Pool        : %s (%s)\n' "$STATE_SELECTED_POOL" "$STATE_POOL_STATUS"
    printf '\033[1;36m│\033[0m  Mode/Wallet : %s | %s\n' "$CFG_MODE" "$STATE_FULL_WALLET"
    printf '\033[1;36m│\033[0m  Binary      : %s\n' "$STATE_MINER_BIN"
    printf '\033[1;36m│\033[0m  Runner      : %s\n' "$STATE_RUNNER_SCRIPT"
    printf '\033[1;36m│\033[0m  Self-test   : %s\n' "$STATE_SELFTEST_STATUS"
    printf '\033[1;36m│\033[0m  Log Miner   : %s\n' "$CFG_LOG_FILE"
    printf '\033[1;36m│\033[0m  Log Watchdog: %s\n' "$CFG_ERR_LOG"
    printf '\033[1;36m└──────────────────────────────────────────────────────────────┘\033[0m\n'
}

cmd_status() {
    _any=0
    _seen=""
    for _rdir in /tmp "$STATE_RUNTIME_DIR" /tmp/miner_rt_*; do
        [ -d "$_rdir" ] || continue
        for _pf in "${_rdir}"/srbminer_*.pid; do
            [ -f "$_pf" ] || continue
            case "$_pf" in */srbminer_wd_*.pid) continue ;; esac
            case " $_seen " in *" $_pf "*) continue ;; esac
            _seen="$_seen $_pf"
            _wk="${_pf##*srbminer_}"
            _wk="${_wk%.pid}"
            if _mp="$(proc_read_alive_pid "$_pf")"; then
                log_ok "MINER RUNNING worker=${_wk} (PID $_mp, UID $(proc_pid_owner_uid "$_mp" || printf '?'))"
                _any=1
            fi
        done
        for _wpf in "${_rdir}"/srbminer_wd_*.pid; do
            [ -f "$_wpf" ] || continue
            case " $_seen " in *" $_wpf "*) continue ;; esac
            _seen="$_seen $_wpf"
            _wk="${_wpf##*srbminer_wd_}"
            _wk="${_wk%.pid}"
            if _wp="$(proc_read_alive_pid "$_wpf")"; then
                log_ok "WATCHDOG ACTIVE worker=${_wk} (PID $_wp)"
                _any=1
            fi
        done
    done
    [ "$_any" -eq 1 ] && return 0
    log_warn "STOPPED (tidak ada instance miner/watchdog yang dikelola aktif)"
    return 1
}

cmd_stop() {
    if [ "$CFG_STOP_ALL" = "1" ]; then
        _workers=""
        for _rdir in /tmp "$STATE_RUNTIME_DIR" /tmp/miner_rt_*; do
            [ -d "$_rdir" ] || continue
            for _mf in "${_rdir}"/miner_manifest_*.env; do
                [ -f "$_mf" ] || continue
                _wk="${_mf##*miner_manifest_}"; _wk="${_wk%.env}"
                case " $_workers " in *" $_wk "*) ;; *) _workers="$_workers $_wk" ;; esac
            done
            for _pf in "${_rdir}"/srbminer_*.pid; do
                [ -f "$_pf" ] || continue
                case "$_pf" in */srbminer_wd_*.pid) continue ;; esac
                _wk="${_pf##*srbminer_}"; _wk="${_wk%.pid}"
                case " $_workers " in *" $_wk "*) ;; *) _workers="$_workers $_wk" ;; esac
            done
            for _wpf in "${_rdir}"/srbminer_wd_*.pid; do
                [ -f "$_wpf" ] || continue
                _wk="${_wpf##*srbminer_wd_}"; _wk="${_wk%.pid}"
                case " $_workers " in *" $_wk "*) ;; *) _workers="$_workers $_wk" ;; esac
            done
        done
        [ -n "$_workers" ] || { log_warn "Tidak ada instance yang ditemukan."; return 0; }
        _fail=0
        for _w in $_workers; do
            STATE_WORKER_SAFE="$_w"
            proc_stop_worker || _fail=1
            for _rdir in /tmp "$STATE_RUNTIME_DIR"; do
                rm -f "${_rdir}/miner_manifest_${_w}.env" 2>/dev/null || true
            done
        done
        [ "$_fail" -eq 0 ] || die "Sebagian proses gagal dihentikan (cek izin user)."
        log_ok "Semua instance miner yang dikelola telah dihentikan."
        return 0
    fi

    if [ "$STATE_EXPLICIT_WORKER" = "0" ]; then
        _found=""
        _cnt=0
        for _rdir in /tmp "$STATE_RUNTIME_DIR" /tmp/miner_rt_*; do
            [ -d "$_rdir" ] || continue
            for _pf in "${_rdir}"/srbminer_*.pid "${_rdir}"/srbminer_wd_*.pid; do
                [ -f "$_pf" ] || continue
                proc_read_alive_pid "$_pf" >/dev/null 2>&1 || continue
                case "$_pf" in
                    */srbminer_wd_*.pid) _wk="${_pf##*srbminer_wd_}" ;;
                    *)                   _wk="${_pf##*srbminer_}" ;;
                esac
                _wk="${_wk%.pid}"
                case " $_found " in *" $_wk "*) ;; *) _found="$_found $_wk"; _cnt=$((_cnt + 1)) ;; esac
            done
        done
        if [ "$_cnt" -eq 1 ]; then
            STATE_WORKER_SAFE="${_found# }"
            log_info "Auto-target worker aktif: ${STATE_WORKER_SAFE}"
        elif [ "$_cnt" -gt 1 ]; then
            die "Ditemukan lebih dari 1 worker aktif:${_found}. Tentukan --worker NAME atau --stop --all."
        fi
    fi

    proc_stop_worker || die "Gagal menghentikan worker '${STATE_WORKER_SAFE}'."
    for _rdir in /tmp "$STATE_RUNTIME_DIR"; do
        rm -f "${_rdir}/miner_manifest_${STATE_WORKER_SAFE}.env" 2>/dev/null || true
    done
    log_ok "Worker '${STATE_WORKER_SAFE}' berhasil dihentikan."
}

cmd_run() {
    auto_decide_execution_plan
    auto_print_plan

    if [ "$STATE_COMPATIBLE" != "1" ]; then
        die "Mesin tidak kompatibel: ${STATE_INCOMPAT_REASON}"
    fi

    validate_wallet_and_mode
    pkg_install_minimal_deps
    miner_provision_binary
    miner_probe_devices
    proc_stop_worker || die "Gagal membersihkan proses lama worker '${STATE_WORKER_SAFE}'."
    miner_write_runner
    miner_start
    test_verify_runtime
    watchdog_start_daemon
    manifest_write
    print_ready_banner
}

# [7] Entrypoint
main() {
    parse_args "$@"
    [ "$CFG_DEBUG" = "1" ] && set -x || true
    sys_init_runtime_paths

    case "$CFG_ACTION" in
        help)    print_help ;;
        version) printf '%s v%s\n' "$SCRIPT_NAME" "$SCRIPT_VERSION" ;;
        status)  cmd_status ;;
        stop)    cmd_stop ;;
        plan)    auto_decide_execution_plan; auto_print_plan ;;
        check)
            auto_decide_execution_plan
            auto_print_plan
            [ "$STATE_COMPATIBLE" = "1" ] && exit 0 || exit 2
            ;;
        run)     cmd_run ;;
        *)       die "Action internal tidak valid: $CFG_ACTION" ;;
    esac
}

main "$@"