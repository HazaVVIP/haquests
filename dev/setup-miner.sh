#!/bin/sh
# setup-miner.sh v2.1.0 - Autonomous Cross-Distro Hybrid GPU (Pearl) / CPU (XMR) Miner Engine (POSIX sh)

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
SCRIPT_VERSION="2.1.0"

DEFAULT_WALLET="prl1plssdy0svhpyc0zg5sqeeg2q7aup95050c5dn5hvv8qpygewrrrwqfkak9x"
DEFAULT_XMR_WALLET="48t3TCMUH2ZGxVERP5ThUT43U7JCMXLk4aFgt2sMLtqU7EU5S7YqH2P2Aiwps1KmYwXkRcgCowa6ARe3EaQ77dAR9PR7RGM"

CFG_ACTION="run"
CFG_ENGINE="${ENGINE:-auto}"                # auto | gpu | cpu
CFG_WALLET="${WALLET:-$DEFAULT_WALLET}"
CFG_XMR_WALLET="${XMR_WALLET:-$DEFAULT_XMR_WALLET}"
CFG_NOCK_ADDR="${NOCK_ADDR:-}"
CFG_WORKER="${WORKER:-}"
CFG_MODE="${MINER_MODE:-prop}"
CFG_POOL="${POOL:-pearl-eu2.luckypool.io:3361}"
CFG_BACKUP_POOL="${BACKUP_POOL:-}"
CFG_XMR_POOL="${XMR_POOL:-pool.supportxmr.com:443}"
CFG_XMR_BACKUP_POOL="${XMR_BACKUP_POOL:-gulf.moneroocean.stream:10128}"
CFG_XMR_TLS="${XMR_TLS:-auto}"              # auto | 1 | 0
CFG_XMR_THREADS="${XMR_THREADS:-0}"         # 0 = auto
CFG_XMR_MAX_HINT="${XMR_MAX_HINT:-100}"     # cpu-max-threads-hint %
CFG_XMR_DONATE="${XMR_DONATE:-1}"
CFG_XMR_HUGEPAGES="${XMR_HUGEPAGES:-auto}"  # auto | 1 | 0
CFG_AUTO_ROUTE="${AUTO_ROUTE:-1}"
CFG_AUTO_CPU_FALLBACK="${AUTO_CPU_FALLBACK:-1}"
CFG_MINER_VER="${MINER_VER:-3.8.3}"
CFG_MINER_URL="${MINER_URL:-}"
CFG_MINER_SHA256="${MINER_SHA256:-}"
CFG_XMRIG_VER="${XMRIG_VER:-6.22.2}"
CFG_XMRIG_URL="${XMRIG_URL:-}"
CFG_XMRIG_SHA256="${XMRIG_SHA256:-}"
CFG_INSTALL_DIR="${INSTALL_DIR:-auto}"
CFG_AUTO_DEPS="${AUTO_DEPS:-auto}"
CFG_WATCHDOG="${WATCHDOG:-auto}"
CFG_AUTOSTART="${AUTOSTART:-auto}"               # auto | 1 | 0
CFG_AUTOSTART_METHOD="${AUTOSTART_METHOD:-auto}" # auto | systemd | systemd-user | openrc | rc-local | cron | none
CFG_DISABLE_AUTOSTART="0"
CFG_FOREGROUND="${FOREGROUND:-0}"
CFG_SKIP_SELFTEST="${SKIP_SELFTEST:-0}"
CFG_ALLOW_IGPU="${ALLOW_IGPU:-0}"
CFG_STOP_ALL="0"
CFG_DEBUG="${DEBUG:-0}"
CFG_LOG_FILE="${LOG_FILE:-}"
CFG_ERR_LOG="${ERR_LOG:-}"

STATE_WALLET_SOURCE="default"
STATE_XMR_WALLET_SOURCE="default"
STATE_EXPLICIT_WORKER="0"
STATE_CUSTOM_LOG="0"
STATE_CUSTOM_ERR="0"
STATE_UNPRIVILEGED="0"
STATE_RUNTIME_DIR="/tmp"
STATE_DATA_DIR="/var/lib/srbminer"
STATE_DATA_VOLATILE="0"
STATE_INSTALL_VOLATILE="0"
STATE_DISTRO="unknown"
STATE_PKG_MGR="none"
STATE_UID="0"
STATE_USER="root"
STATE_USER_GROUPS="-"
STATE_SUDO_INFO="non-root"
STATE_ARCH="unknown"
STATE_KERNEL="unknown"
STATE_INIT_SYS="unknown"
STATE_OS_NAME="unknown"
STATE_OS_ID="unknown"
STATE_ENV_TYPE="Bare-metal"
STATE_ENV_IS_VIRT="0"
STATE_ENV_IS_CONTAINER="0"
STATE_UPTIME_STR="-"
STATE_LOAD_STR="-"
STATE_CPU_MODEL="unknown"
STATE_CPU_CORES="1"
STATE_CPU_FLAGS="none"
STATE_MEM_TOTAL_KB="0"
STATE_MEM_USED_KB="0"
STATE_MEM_AVAIL_KB="0"
STATE_MEM_PCT="0"
STATE_MEM_TOTAL_MB="0"
STATE_MEM_AVAIL_MB="0"
STATE_SWAP_TOTAL_KB="0"
STATE_SWAP_FREE_KB="0"
STATE_CGROUP_LIMIT_MB=""
STATE_LIBC="unknown"
STATE_LIBC_DETAIL=""
STATE_GCOMPAT_NOTE=""
STATE_RUNTIME_LIBS=""
STATE_DISK_REPORT=""
STATE_LOCAL_IP="-"
STATE_DNS_SERVERS="-"
STATE_TCP_PROBE_TOOL="none"
STATE_TOOLS_AVAIL="none"
STATE_TOOLS_MISS="none"
STATE_HAS_NVIDIA_PCI="0"
STATE_HAS_AMD_PCI="0"
STATE_HAS_AMD_DGPU="0"
STATE_HAS_AMD_IGPU="0"
STATE_HAS_INTEL_PCI="0"
STATE_HAS_INTEL_DGPU="0"
STATE_HAS_INTEL_IGPU="0"
STATE_HAS_VIRTUAL_GPU="0"
STATE_HAS_BMC_DISPLAY="0"
STATE_HAS_EGPU="0"
STATE_HAS_TB_DEVICE="0"
STATE_HAS_VGPU_NVIDIA="0"
STATE_PCI_GPU_COUNT="0"
STATE_PCI_GPU_LINES=""
STATE_LSPCI_LINES=""
STATE_DEV_NVIDIA_COUNT="0"
STATE_NVIDIA_RW_COUNT="0"
STATE_DEV_DRI_RENDER_COUNT="0"
STATE_RENDER_RW_COUNT="0"
STATE_DEV_KFD="0"
STATE_KFD_RW="0"
STATE_DEV_DXG="0"
STATE_NVIDIA_SMI_GPUS="0"
STATE_NVIDIA_DETAIL=""
STATE_NVIDIA_VIRT_MODE=""
STATE_NVIDIA_MIG_INFO=""
STATE_ROCM_DETAIL=""
STATE_OPENCL_DETAIL=""
STATE_GPU_SUMMARY="tidak terdeteksi"
STATE_TOPOLOGY_ID=""
STATE_TOPOLOGY_DESC=""
STATE_ACTIVE_ENGINE="gpu"
STATE_GPU_COMPATIBLE="0"
STATE_CPU_COMPATIBLE="0"
STATE_COMPATIBLE="0"
STATE_FALLBACK_REASON=""
STATE_INCOMPAT_REASONS=""
STATE_WARN_NOTES=""
STATE_INSTALL_DIR=""
STATE_INSTALL_SOURCE="auto"
STATE_MINER_ARCHIVE=""
STATE_MINER_DIR=""
STATE_MINER_BIN=""
STATE_MINER_VER_DASH=""
STATE_MINER_URL_RESOLVED=""
STATE_XMRIG_ARCHIVE=""
STATE_XMRIG_DIR=""
STATE_XMRIG_BIN=""
STATE_XMRIG_URL_RESOLVED=""
STATE_SELECTED_POOL=""
STATE_POOL_STATUS="belum diuji"
STATE_XMR_TLS_RESOLVED="0"
STATE_XMR_THREADS_RESOLVED="0"
STATE_FULL_WALLET=""
STATE_WORKER_SAFE=""
STATE_RUNNER_SCRIPT=""
STATE_BOOT_SCRIPT=""
CFG_PID_FILE=""
STATE_WATCHDOG_PID_FILE=""
STATE_WATCHDOG_SCRIPT=""
STATE_MANIFEST_FILE=""
STATE_MINER_PID=""
STATE_WATCHDOG_PID=""
STATE_SELFTEST_STATUS="SKIPPED"
STATE_DEVICE_PROBE_COUNT="0"
STATE_AUTOSTART_METHOD="none"
STATE_AUTOSTART_REF="-"
STATE_AUTOSTART_STATUS="off"
STATE_AUTOSTART_NOTE=""
STATE_AUTOSTART_INSTALLED="0"
STATE_HUGEPAGES_PERSIST="0"
STATE_SERVICE_MANAGED="0"
CLEANUP_FILES=""

if [ -n "${WALLET:-}" ]; then STATE_WALLET_SOURCE="env"; fi
if [ -n "${XMR_WALLET:-}" ]; then STATE_XMR_WALLET_SOURCE="env"; fi
if [ -n "$CFG_WORKER" ]; then STATE_EXPLICIT_WORKER="1"; fi
if [ -n "$CFG_LOG_FILE" ]; then STATE_CUSTOM_LOG="1"; fi
if [ -n "$CFG_ERR_LOG" ]; then STATE_CUSTOM_ERR="1"; fi

# [1] Core Utilities & Logging
log_info() { printf '\033[1;34m[INFO]\033[0m %s\n' "$*" >&2; }
log_ok()   { printf '\033[1;32m[ OK ]\033[0m %s\n' "$*" >&2; }
log_warn() { printf '\033[1;33m[WARN]\033[0m %s\n' "$*" >&2; }
log_err()  { printf '\033[1;31m[ERR ]\033[0m %s\n' "$*" >&2; }
log_dbg()  { if [ "$CFG_DEBUG" = "1" ]; then printf '\033[0;36m[DBG ]\033[0m %s\n' "$*" >&2; fi; }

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
    if "$@"; then return 0; else return $?; fi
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
    if [ -n "$_clean" ]; then printf '%s' "$_clean"; else printf 'rig1'; fi
}

sh_quote() {
    printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

fmt_kb() {
    awk -v kb="${1:-0}" 'BEGIN {
        if (kb >= 1048576) printf "%.1f GiB", kb/1048576;
        else if (kb >= 1024) printf "%.0f MiB", kb/1024;
        else printf "%d KiB", kb;
    }'
}

add_blocker() {
    if [ -z "$STATE_INCOMPAT_REASONS" ]; then
        STATE_INCOMPAT_REASONS="$1"
    else
        STATE_INCOMPAT_REASONS="${STATE_INCOMPAT_REASONS}
$1"
    fi
}

add_warn_note() {
    if [ -z "$STATE_WARN_NOTES" ]; then
        STATE_WARN_NOTES="$1"
    else
        STATE_WARN_NOTES="${STATE_WARN_NOTES}
$1"
    fi
}

# Strict TLS download (curl -> wget -> python3)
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
$SCRIPT_NAME v$SCRIPT_VERSION - Autonomous Hybrid GPU (Pearl) / CPU (XMR) Miner Engine

Usage:
  $SCRIPT_NAME [OPTIONS]
  $SCRIPT_NAME --plan | --check-only | --status | --stop [--all]

Default Wallets:
  GPU (Pearl / PRL) : $DEFAULT_WALLET
  CPU (Monero / XMR): $DEFAULT_XMR_WALLET

Lifecycle:
  (default)                  Sensor -> validasi -> pilih engine -> pasang -> probe -> run -> selftest -> autostart/watchdog
  --plan, --dry-run          Tampilkan spesifikasi lengkap, klasifikasi GPU, & rencana engine/autostart tanpa mengubah sistem
  --check-only               Cek kelayakan mesin; exit 0 jika kompatibel (GPU atau fallback CPU), exit 2 jika tidak
  --status                   Cek instance miner, watchdog, & status auto-start boot yang dikelola script ini
  --stop [--all]             Hentikan service/watchdog/miner (tambahkan --disable-autostart untuk hapus boot)
  --disable-autostart        Hapus konfigurasi auto-start boot (alias: --remove-autostart)
  -h, --help                 Tampilkan bantuan
  -v, --version              Tampilkan versi

Engine Selection:
  --engine MODE              auto (default) | gpu | cpu [ENV: ENGINE]
  --cpu-only                 Alias untuk --engine cpu (mining XMR)
  --gpu-only                 Alias untuk --engine gpu (nonaktifkan fallback CPU)
  --no-cpu-fallback          Jangan otomatis fallback ke CPU XMR jika GPU tidak kompatibel

Options - GPU Pearl (juga bisa lewat ENV):
  -w, --wallet ADDR          Override alamat wallet Pearl mainnet [ENV: WALLET]
      --nock ADDR            Alamat native Nockchain opsional (bukan 0x) [ENV: NOCK_ADDR]
  -m, --mode MODE            Mode payout: prop | pps | solo (default: $CFG_MODE) [ENV: MINER_MODE]
  -p, --pool HOST:PORT       Pool utama Pearl (default: $CFG_POOL) [ENV: POOL]
      --backup-pool H:P      Pool cadangan Pearl [ENV: BACKUP_POOL]
      --no-auto-route        Jangan otomatis fallback ke lproute.com
      --miner-ver VER        Versi SRBMiner-Multi (default: $CFG_MINER_VER) [ENV: MINER_VER]
      --miner-url URL        Override URL arsip Linux tar.gz SRBMiner-Multi [ENV: MINER_URL]
      --sha256 HASH          Verifikasi SHA-256 arsip SRBMiner-Multi [ENV: MINER_SHA256]
      --allow-igpu           Izinkan percobaan GPU pada iGPU AMD/Intel atau GPU Intel Arc [alias: --allow-intel]

Options - CPU Monero / XMR (juga bisa lewat ENV):
      --xmr-wallet ADDR      Override alamat wallet Monero (4.../8...) [ENV: XMR_WALLET]
      --xmr-pool HOST:PORT   Pool utama XMR (default: $CFG_XMR_POOL) [ENV: XMR_POOL]
      --xmr-backup-pool H:P  Pool cadangan XMR (default: $CFG_XMR_BACKUP_POOL) [ENV: XMR_BACKUP_POOL]
      --xmr-tls              Paksa TLS pada koneksi pool XMR [ENV: XMR_TLS=1]
      --xmr-no-tls           Nonaktifkan TLS pada koneksi pool XMR [ENV: XMR_TLS=0]
      --xmr-threads N        Jumlah thread CPU XMR (default: 0 = auto) [ENV: XMR_THREADS]
      --xmr-max-hint PCT     Batas persentase thread CPU (1-100, default: $CFG_XMR_MAX_HINT) [ENV: XMR_MAX_HINT]
      --xmr-donate PCT       Persentase donasi XMRig (default: $CFG_XMR_DONATE) [ENV: XMR_DONATE]
      --xmr-hugepages        Aktifkan & persistensi vm.nr_hugepages jika root
      --no-xmr-hugepages     Lewati pengaturan hugepages
      --xmrig-ver VER        Versi XMRig (default: $CFG_XMRIG_VER) [ENV: XMRIG_VER]
      --xmrig-url URL        Override URL arsip Linux tar.gz XMRig [ENV: XMRIG_URL]
      --xmrig-sha256 HASH    Verifikasi SHA-256 arsip XMRig [ENV: XMRIG_SHA256]

Options - Umum:
  -W, --worker NAME          Nama worker (default: hostname) [ENV: WORKER]
      --autostart            Aktifkan auto-start saat boot/reboot (default: auto di background) [ENV: AUTOSTART]
      --no-autostart         Nonaktifkan auto-start saat boot/reboot
      --autostart-method M   auto | systemd | systemd-user | openrc | rc-local | cron | none [ENV: AUTOSTART_METHOD]
      --install-dir DIR      Lokasi ekstrak miner (default: auto persisten) [ENV: INSTALL_DIR]
      --auto-deps            Otomatis pasang utilitas dasar (root + apt/dnf/pacman/zypper)
      --no-auto-deps         Lewati instalasi utilitas OS
      --watchdog             Aktifkan watchdog supervisor (default: auto di background)
      --no-watchdog          Nonaktifkan watchdog supervisor
      --foreground           Jalankan di foreground (mematikan watchdog & autostart)
      --skip-selftest        Lewati cek log awal setelah launch
      --log-file PATH        Path file log miner [ENV: LOG_FILE]
      --err-log PATH         Path file log watchdog/error [ENV: ERR_LOG]
      --debug                Aktifkan trace debug (set -x) [ENV: DEBUG=1]
HELP
}

parse_args() {
    while [ $# -gt 0 ]; do
        case "$1" in
            --plan|--dry-run)   CFG_ACTION="plan"; shift ;;
            --check-only)       CFG_ACTION="check"; shift ;;
            --status)           CFG_ACTION="status"; shift ;;
            --stop)             CFG_ACTION="stop"; shift ;;
            --disable-autostart|--remove-autostart) CFG_DISABLE_AUTOSTART="1"; shift ;;
            --all)              CFG_STOP_ALL="1"; shift ;;
            -h|--help)          CFG_ACTION="help"; shift ;;
            -v|--version)       CFG_ACTION="version"; shift ;;
            --engine)
                [ $# -ge 2 ] || die "Option $1 membutuhkan nilai (auto|gpu|cpu)."
                CFG_ENGINE="$2"; shift 2 ;;
            --engine=*)         CFG_ENGINE="${1#*=}"; shift ;;
            --cpu-only)         CFG_ENGINE="cpu"; shift ;;
            --gpu-only)         CFG_ENGINE="gpu"; CFG_AUTO_CPU_FALLBACK="0"; shift ;;
            --no-cpu-fallback)  CFG_AUTO_CPU_FALLBACK="0"; shift ;;
            -w|--wallet)
                [ $# -ge 2 ] || die "Option $1 membutuhkan alamat wallet."
                CFG_WALLET="$2"; STATE_WALLET_SOURCE="cli"; shift 2 ;;
            --wallet=*)         CFG_WALLET="${1#*=}"; STATE_WALLET_SOURCE="cli"; shift ;;
            --xmr-wallet)
                [ $# -ge 2 ] || die "Option $1 membutuhkan alamat wallet XMR."
                CFG_XMR_WALLET="$2"; STATE_XMR_WALLET_SOURCE="cli"; shift 2 ;;
            --xmr-wallet=*)     CFG_XMR_WALLET="${1#*=}"; STATE_XMR_WALLET_SOURCE="cli"; shift ;;
            --xmr-pool)
                [ $# -ge 2 ] || die "Option $1 membutuhkan HOST:PORT."
                CFG_XMR_POOL="$2"; shift 2 ;;
            --xmr-pool=*)       CFG_XMR_POOL="${1#*=}"; shift ;;
            --xmr-backup-pool)
                [ $# -ge 2 ] || die "Option $1 membutuhkan HOST:PORT."
                CFG_XMR_BACKUP_POOL="$2"; shift 2 ;;
            --xmr-backup-pool=*) CFG_XMR_BACKUP_POOL="${1#*=}"; shift ;;
            --xmr-tls)          CFG_XMR_TLS="1"; shift ;;
            --xmr-no-tls)       CFG_XMR_TLS="0"; shift ;;
            --xmr-threads)
                [ $# -ge 2 ] || die "Option $1 membutuhkan angka thread."
                CFG_XMR_THREADS="$2"; shift 2 ;;
            --xmr-threads=*)    CFG_XMR_THREADS="${1#*=}"; shift ;;
            --xmr-max-hint)
                [ $# -ge 2 ] || die "Option $1 membutuhkan persentase (1-100)."
                CFG_XMR_MAX_HINT="$2"; shift 2 ;;
            --xmr-max-hint=*)   CFG_XMR_MAX_HINT="${1#*=}"; shift ;;
            --xmr-donate)
                [ $# -ge 2 ] || die "Option $1 membutuhkan persentase donasi."
                CFG_XMR_DONATE="$2"; shift 2 ;;
            --xmr-donate=*)     CFG_XMR_DONATE="${1#*=}"; shift ;;
            --xmr-hugepages)    CFG_XMR_HUGEPAGES="1"; shift ;;
            --no-xmr-hugepages) CFG_XMR_HUGEPAGES="0"; shift ;;
            --xmrig-ver)
                [ $# -ge 2 ] || die "Option $1 membutuhkan versi XMRig (mis. 6.22.2)."
                CFG_XMRIG_VER="$2"; shift 2 ;;
            --xmrig-ver=*)      CFG_XMRIG_VER="${1#*=}"; shift ;;
            --xmrig-url)
                [ $# -ge 2 ] || die "Option $1 membutuhkan URL."
                CFG_XMRIG_URL="$2"; shift 2 ;;
            --xmrig-url=*)      CFG_XMRIG_URL="${1#*=}"; shift ;;
            --xmrig-sha256)
                [ $# -ge 2 ] || die "Option $1 membutuhkan hash SHA-256."
                CFG_XMRIG_SHA256="$2"; shift 2 ;;
            --xmrig-sha256=*)   CFG_XMRIG_SHA256="${1#*=}"; shift ;;
            --nock)
                [ $# -ge 2 ] || die "Option $1 membutuhkan alamat Nockchain."
                CFG_NOCK_ADDR="$2"; shift 2 ;;
            --nock=*)           CFG_NOCK_ADDR="${1#*=}"; shift ;;
            -W|--worker)
                [ $# -ge 2 ] || die "Option $1 membutuhkan nama worker."
                CFG_WORKER="$2"; STATE_EXPLICIT_WORKER="1"; shift 2 ;;
            --worker=*)         CFG_WORKER="${1#*=}"; STATE_EXPLICIT_WORKER="1"; shift ;;
            -m|--mode)
                [ $# -ge 2 ] || die "Option $1 membutuhkan mode (prop|pps|solo)."
                CFG_MODE="$2"; shift 2 ;;
            --mode=*)           CFG_MODE="${1#*=}"; shift ;;
            -p|--pool)
                [ $# -ge 2 ] || die "Option $1 membutuhkan HOST:PORT."
                CFG_POOL="$2"; shift 2 ;;
            --pool=*)           CFG_POOL="${1#*=}"; shift ;;
            --backup-pool)
                [ $# -ge 2 ] || die "Option $1 membutuhkan HOST:PORT."
                CFG_BACKUP_POOL="$2"; shift 2 ;;
            --backup-pool=*)    CFG_BACKUP_POOL="${1#*=}"; shift ;;
            --no-auto-route)    CFG_AUTO_ROUTE="0"; shift ;;
            --install-dir)
                [ $# -ge 2 ] || die "Option $1 membutuhkan PATH."
                CFG_INSTALL_DIR="$2"; STATE_INSTALL_SOURCE="cli"; shift 2 ;;
            --install-dir=*)    CFG_INSTALL_DIR="${1#*=}"; STATE_INSTALL_SOURCE="cli"; shift ;;
            --miner-ver)
                [ $# -ge 2 ] || die "Option $1 membutuhkan versi (mis. 3.8.3)."
                CFG_MINER_VER="$2"; shift 2 ;;
            --miner-ver=*)      CFG_MINER_VER="${1#*=}"; shift ;;
            --miner-url)
                [ $# -ge 2 ] || die "Option $1 membutuhkan URL."
                CFG_MINER_URL="$2"; shift 2 ;;
            --miner-url=*)      CFG_MINER_URL="${1#*=}"; shift ;;
            --sha256)
                [ $# -ge 2 ] || die "Option $1 membutuhkan hash SHA-256."
                CFG_MINER_SHA256="$2"; shift 2 ;;
            --sha256=*)         CFG_MINER_SHA256="${1#*=}"; shift ;;
            --auto-deps)        CFG_AUTO_DEPS="1"; shift ;;
            --no-auto-deps)     CFG_AUTO_DEPS="0"; shift ;;
            --autostart)        CFG_AUTOSTART="1"; shift ;;
            --no-autostart)     CFG_AUTOSTART="0"; shift ;;
            --autostart-method)
                [ $# -ge 2 ] || die "Option $1 membutuhkan nilai (auto|systemd|systemd-user|openrc|rc-local|cron|none)."
                CFG_AUTOSTART_METHOD="$2"; shift 2 ;;
            --autostart-method=*) CFG_AUTOSTART_METHOD="${1#*=}"; shift ;;
            --watchdog)         CFG_WATCHDOG="1"; shift ;;
            --no-watchdog)      CFG_WATCHDOG="0"; shift ;;
            --foreground)       CFG_FOREGROUND="1"; shift ;;
            --skip-selftest)    CFG_SKIP_SELFTEST="1"; shift ;;
            --allow-igpu|--allow-intel) CFG_ALLOW_IGPU="1"; shift ;;
            --log-file)
                [ $# -ge 2 ] || die "Option $1 membutuhkan PATH."
                CFG_LOG_FILE="$2"; STATE_CUSTOM_LOG="1"; shift 2 ;;
            --log-file=*)       CFG_LOG_FILE="${1#*=}"; STATE_CUSTOM_LOG="1"; shift ;;
            --err-log)
                [ $# -ge 2 ] || die "Option $1 membutuhkan PATH."
                CFG_ERR_LOG="$2"; STATE_CUSTOM_ERR="1"; shift 2 ;;
            --err-log=*)        CFG_ERR_LOG="${1#*=}"; STATE_CUSTOM_ERR="1"; shift ;;
            --debug)            CFG_DEBUG="1"; shift ;;
            --)                 shift; break ;;
            -*)                 die "Option tidak dikenal: $1 (lihat --help)" ;;
            *)                  die "Argumen tak terduga: $1 (lihat --help)" ;;
        esac
    done

    case "$CFG_ENGINE" in
        auto|gpu|cpu) ;;
        *) die "Nilai --engine tidak valid: '$CFG_ENGINE' (pilih: auto, gpu, cpu)." ;;
    esac
    case "$CFG_AUTOSTART" in
        auto|1|0) ;;
        *) die "Nilai AUTOSTART tidak valid: '$CFG_AUTOSTART' (pilih: auto, 1, 0)." ;;
    esac
    case "$CFG_AUTOSTART_METHOD" in
        auto|systemd|systemd-user|openrc|rc-local|cron|none) ;;
        *) die "Nilai --autostart-method tidak valid: '$CFG_AUTOSTART_METHOD'." ;;
    esac
    if [ "$CFG_ACTION" = "run" ] && [ "$CFG_DISABLE_AUTOSTART" = "1" ]; then
        CFG_ACTION="disable_autostart"
    fi
    is_uint "$CFG_XMR_THREADS" || die "Nilai --xmr-threads harus berupa angka bulat >= 0."
    is_uint "$CFG_XMR_MAX_HINT" && [ "$CFG_XMR_MAX_HINT" -ge 1 ] && [ "$CFG_XMR_MAX_HINT" -le 100 ] || \
        die "Nilai --xmr-max-hint harus antara 1 dan 100."
    is_uint "$CFG_XMR_DONATE" || die "Nilai --xmr-donate harus berupa angka bulat >= 0."
}

dir_mount_info() {
    _cp="$1"
    while [ ! -e "$_cp" ] && [ "$_cp" != "/" ]; do
        _cp="$(dirname "$_cp")"
    done
    _mp="$(df -Pk "$_cp" 2>/dev/null | awk 'NR>=2 && $(NF-1) ~ /%$/ {print $NF; exit}' || true)"
    if [ -z "$_mp" ]; then _mp="/"; fi
    _mmeta="$(awk -v mp="$_mp" '$2 == mp {fst=$3; opt=$4} END {if (fst) print fst "|" opt}' /proc/mounts 2>/dev/null || true)"
    printf '%s|%s' "$_mp" "${_mmeta:-unknown|}"
}

dir_mount_is_noexec() {
    _opts="$(dir_mount_info "$1" | cut -d'|' -f3)"
    case ",${_opts}," in
        *,noexec,*) return 0 ;;
        *) return 1 ;;
    esac
}

dir_is_volatile() {
    _fst="$(dir_mount_info "$1" | cut -d'|' -f2)"
    case "$_fst" in
        tmpfs|ramfs) return 0 ;;
        *) return 1 ;;
    esac
}

dir_is_writable_or_creatable() {
    _anc="$1"
    while [ ! -e "$_anc" ] && [ "$_anc" != "/" ]; do _anc="$(dirname "$_anc")"; done
    [ -w "$_anc" ]
}

sys_init_runtime_paths() {
    STATE_UID="$(id -u 2>/dev/null || printf '0')"
    STATE_USER="$(id -un 2>/dev/null || printf 'unknown')"
    STATE_USER_GROUPS="$(id -Gn 2>/dev/null || printf '-')"
    if [ "$STATE_UID" -eq 0 ]; then
        STATE_UNPRIVILEGED="0"
        STATE_SUDO_INFO="root (penuh)"
        if [ -d /run ] && [ -w /run ]; then
            STATE_RUNTIME_DIR="/run/srbminer"
        else
            STATE_RUNTIME_DIR="/tmp"
        fi
        STATE_DATA_DIR="/var/lib/srbminer"
        if ! dir_is_writable_or_creatable "$STATE_DATA_DIR"; then
            STATE_DATA_DIR="/var/tmp/srbminer_state"
        fi
    else
        STATE_UNPRIVILEGED="1"
        STATE_RUNTIME_DIR="/tmp/miner_rt_${STATE_UID}"
        if command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
            STATE_SUDO_INFO="non-root (sudo tanpa sandi)"
        else
            STATE_SUDO_INFO="non-root"
        fi
        if [ -n "${XDG_STATE_HOME:-}" ] && dir_is_writable_or_creatable "$XDG_STATE_HOME"; then
            STATE_DATA_DIR="${XDG_STATE_HOME%/}/srbminer"
        elif [ -n "${HOME:-}" ] && [ "$HOME" != "/" ] && dir_is_writable_or_creatable "${HOME%/}/.local/state"; then
            STATE_DATA_DIR="${HOME%/}/.local/state/srbminer"
        elif dir_is_writable_or_creatable "/var/tmp/srbminer_state_u${STATE_UID}"; then
            STATE_DATA_DIR="/var/tmp/srbminer_state_u${STATE_UID}"
        else
            STATE_DATA_DIR="$STATE_RUNTIME_DIR"
        fi
    fi

    if dir_is_volatile "$STATE_DATA_DIR"; then STATE_DATA_VOLATILE="1"; else STATE_DATA_VOLATILE="0"; fi

    if [ -z "$CFG_WORKER" ]; then
        _hn="$(hostname 2>/dev/null || uname -n 2>/dev/null || printf 'rig1')"
        CFG_WORKER="$(sanitize_id "${_hn%%.*}")"
    fi
    STATE_WORKER_SAFE="$(sanitize_id "$CFG_WORKER")"
    CFG_WORKER="$STATE_WORKER_SAFE"

    if [ "$STATE_CUSTOM_LOG" != "1" ]; then CFG_LOG_FILE="${STATE_DATA_DIR}/srbminer_${STATE_WORKER_SAFE}.log"; fi
    if [ "$STATE_CUSTOM_ERR" != "1" ]; then CFG_ERR_LOG="${STATE_DATA_DIR}/srbminer_wd_${STATE_WORKER_SAFE}.log"; fi
    CFG_PID_FILE="${STATE_RUNTIME_DIR}/srbminer_${STATE_WORKER_SAFE}.pid"
    STATE_WATCHDOG_PID_FILE="${STATE_RUNTIME_DIR}/srbminer_wd_${STATE_WORKER_SAFE}.pid"
    STATE_WATCHDOG_SCRIPT="${STATE_DATA_DIR}/srbminer_wd_${STATE_WORKER_SAFE}.sh"
    STATE_MANIFEST_FILE="${STATE_DATA_DIR}/miner_manifest_${STATE_WORKER_SAFE}.env"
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

    if [ -n "$CFG_XMRIG_URL" ]; then
        STATE_XMRIG_URL_RESOLVED="$CFG_XMRIG_URL"
    else
        STATE_XMRIG_URL_RESOLVED="https://github.com/xmrig/xmrig/releases/download/v${CFG_XMRIG_VER}/xmrig-${CFG_XMRIG_VER}-linux-static-x64.tar.gz"
    fi
    STATE_XMRIG_ARCHIVE="${STATE_INSTALL_DIR%/}/xmrig-${CFG_XMRIG_VER}-linux-static-x64.tar.gz"
    STATE_XMRIG_DIR="${STATE_INSTALL_DIR%/}/xmrig-${CFG_XMRIG_VER}"
    STATE_XMRIG_BIN="${STATE_XMRIG_DIR}/xmrig"

    STATE_RUNNER_SCRIPT="${STATE_INSTALL_DIR%/}/run_${STATE_WORKER_SAFE}.sh"
    STATE_BOOT_SCRIPT="${STATE_INSTALL_DIR%/}/boot_${STATE_WORKER_SAFE}.sh"
}

# [3] Autonomous Telemetry Sensor & GPU Classifier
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
        0x102b)        printf 'Matrox BMC' ;;
        *)             printf 'Unknown(%s)' "$1" ;;
    esac
}

pci_class_label() {
    case "$1" in
        0x0300*) printf 'VGA' ;;
        0x0301*) printf 'XGA' ;;
        0x0302*) printf '3D-Controller' ;;
        0x0380*) printf 'Display' ;;
        *)       printf 'Class(%s)' "$1" ;;
    esac
}

gpu_line_label() {
    _gn="$1"
    [ -n "$_gn" ] || { printf '-'; return 0; }
    if printf '%s' "$_gn" | grep -qiE 'Tesla|A100|A800|A40|A30|A16|A10\b|H100|H200|H800|B100|B200|GB200|L40S?|L4\b|L2\b|T4\b|P100|P40|P4\b|V100|M60|M40|K80|Instinct|MI[0-9]{2,3}|Data Center GPU|Gaudi|Flex [0-9]'; then
        printf 'DataCenter/AI'
    elif printf '%s' "$_gn" | grep -qiE 'Quadro|RTX PRO|RTX A[0-9]{4}|RTX [2-6]000 Ada|Radeon PRO|FirePro|Arc Pro'; then
        printf 'Workstation'
    elif printf '%s' "$_gn" | grep -qiE 'Laptop GPU|Max-Q|Mobile|MX[0-9]{3}|(GeForce|RTX|GTX) [0-9]{3,4}M\b|RX [0-9]{3,4}[MS]\b|Radeon [0-9]{3}M\b'; then
        printf 'Mobile/Laptop'
    elif printf '%s' "$_gn" | grep -qiE 'GeForce|RTX|GTX|Radeon RX|Radeon VII|Intel Arc|Arc [AB][0-9]{3}'; then
        printf 'Gaming/Consumer'
    else
        printf '-'
    fi
}

pci_is_egpu() {
    _pdir="$1"
    _real="$(readlink -f "$_pdir" 2>/dev/null || printf '%s' "$_pdir")"
    _cur="$_real"
    _lvl=0
    while [ "$_lvl" -lt 6 ] && [ -n "$_cur" ] && [ "$_cur" != "/" ]; do
        case "$_cur" in */pci*) ;; *) break ;; esac
        if [ -r "${_cur}/removable" ]; then
            _rv="$(cat "${_cur}/removable" 2>/dev/null || true)"
            if [ "$_rv" = "removable" ]; then return 0; fi
        fi
        if [ -r "${_cur}/untrusted" ]; then
            _uv="$(cat "${_cur}/untrusted" 2>/dev/null || true)"
            if [ "$_uv" = "1" ]; then return 0; fi
        fi
        _cur="$(dirname "$_cur")"
        _lvl=$((_lvl + 1))
    done
    return 1
}

pci_drm_mem_mb() {
    _pdir="$1"
    _mfile="$2"
    if [ -r "${_pdir}/${_mfile}" ]; then
        _vb="$(cat "${_pdir}/${_mfile}" 2>/dev/null || true)"
        if is_uint "${_vb:-}"; then
            awk -v b="$_vb" 'BEGIN { printf "%d", b/1048576 }'
            return 0
        fi
    fi
    for _cd in "${_pdir}"/drm/card*; do
        if [ -r "${_cd}/${_mfile}" ]; then
            _vb="$(cat "${_cd}/${_mfile}" 2>/dev/null || true)"
            if is_uint "${_vb:-}"; then
                awk -v b="$_vb" 'BEGIN { printf "%d", b/1048576 }'
                return 0
            fi
        fi
    done
    printf ''
}

mark_vendor_basic() {
    case "$1" in
        0x10de|0x10DE) STATE_HAS_NVIDIA_PCI="1" ;;
        0x1002)        STATE_HAS_AMD_PCI="1" ;;
        0x8086)        STATE_HAS_INTEL_PCI="1" ;;
        0x1af4|0x1234|0x1b36|0x15ad|0x1013|0x80ee|0x1414) STATE_HAS_VIRTUAL_GPU="1" ;;
        0x1a03|0x102b) STATE_HAS_BMC_DISPLAY="1" ;;
    esac
}

auto_sense_system() {
    STATE_ARCH="$(uname -m 2>/dev/null || printf 'unknown')"
    case "$STATE_ARCH" in amd64) STATE_ARCH="x86_64" ;; esac
    STATE_KERNEL="$(uname -r 2>/dev/null || printf 'unknown')"
    if [ -r /proc/1/comm ]; then
        STATE_INIT_SYS="$(cat /proc/1/comm 2>/dev/null || printf 'unknown')"
    fi

    if [ -r /etc/os-release ]; then
        STATE_OS_NAME="$(grep -m1 '^PRETTY_NAME=' /etc/os-release | cut -d= -f2- | tr -d '"' || true)"
        if [ -z "$STATE_OS_NAME" ]; then
            STATE_OS_NAME="$(grep -m1 '^NAME=' /etc/os-release | cut -d= -f2- | tr -d '"' || true)"
        fi
        STATE_OS_ID="$(grep -m1 '^ID=' /etc/os-release | cut -d= -f2- | tr -d '"' || true)"
    fi

    STATE_ENV_TYPE="Bare-metal"
    STATE_ENV_IS_VIRT="0"
    STATE_ENV_IS_CONTAINER="0"
    if [ -f /.dockerenv ] || [ -f /run/.containerenv ]; then
        STATE_ENV_TYPE="Container"
        STATE_ENV_IS_VIRT="1"
        STATE_ENV_IS_CONTAINER="1"
    elif [ -r /proc/1/cgroup ] && grep -qiE 'docker|containerd|kubepods|lxc|podman' /proc/1/cgroup 2>/dev/null; then
        STATE_ENV_TYPE="Container"
        STATE_ENV_IS_VIRT="1"
        STATE_ENV_IS_CONTAINER="1"
    fi
    if [ -r /proc/version ] && grep -qiE 'microsoft|wsl' /proc/version 2>/dev/null; then
        STATE_ENV_TYPE="WSL/Hyper-V"
        STATE_ENV_IS_VIRT="1"
    fi
    if command -v systemd-detect-virt >/dev/null 2>&1; then
        _v="$(systemd-detect-virt 2>/dev/null || true)"
        if [ -n "$_v" ] && [ "$_v" != "none" ]; then
            STATE_ENV_IS_VIRT="1"
            if [ "$STATE_ENV_TYPE" = "Container" ] || [ "$STATE_ENV_TYPE" = "WSL/Hyper-V" ]; then
                STATE_ENV_TYPE="${STATE_ENV_TYPE} (virt=${_v})"
            else
                STATE_ENV_TYPE="VM (virt=${_v})"
            fi
        fi
    fi
    if [ "$STATE_ENV_TYPE" = "Bare-metal" ] && [ -r /sys/class/dmi/id/product_name ]; then
        _dp="$(cat /sys/class/dmi/id/product_name 2>/dev/null || true)"
        case "$_dp" in
            *Virtual*|*QEMU*|*KVM*|*VMware*|*Bochs*|*HVM*|*Standard*PC*)
                STATE_ENV_TYPE="VM"
                STATE_ENV_IS_VIRT="1"
                ;;
        esac
    fi
    if [ -r /sys/class/dmi/id/product_name ]; then
        _prod="$(cat /sys/class/dmi/id/product_name 2>/dev/null || true)"
        if [ -n "$_prod" ]; then
            STATE_ENV_TYPE="${STATE_ENV_TYPE} [${_prod}]"
        fi
    fi

    if [ -r /proc/uptime ]; then
        STATE_UPTIME_STR="$(awk '{
            s=int($1); d=int(s/86400); h=int((s%86400)/3600); m=int((s%3600)/60);
            if (d>0) printf "%dd %dh %dm", d, h, m;
            else if (h>0) printf "%dh %dm", h, m;
            else printf "%dm", m;
        }' /proc/uptime 2>/dev/null || printf '-')"
    fi
    if [ -r /proc/loadavg ]; then
        STATE_LOAD_STR="$(awk '{print $1" "$2" "$3}' /proc/loadavg 2>/dev/null || printf '-')"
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
    if [ -z "$STATE_CPU_MODEL" ]; then STATE_CPU_MODEL="unknown"; fi
    STATE_CPU_CORES="$(command -v nproc >/dev/null 2>&1 && nproc 2>/dev/null || grep -c '^processor' /proc/cpuinfo 2>/dev/null || true)"
    if ! is_uint "$STATE_CPU_CORES"; then STATE_CPU_CORES="1"; fi

    _flags="$(grep -m1 '^flags' /proc/cpuinfo 2>/dev/null || true)"
    _fl_out=""
    for _fl in aes avx avx2 avx512f sha_ni; do
        if printf '%s' " $_flags " | grep -q " $_fl "; then
            _fl_out="${_fl_out}${_fl_out:+ }$_fl"
        fi
    done
    STATE_CPU_FLAGS="${_fl_out:-none}"

    if [ -r /proc/meminfo ]; then
        _mem_line="$(awk '
            /^MemTotal:/     { mt=$2 }
            /^MemAvailable:/ { ma=$2; has_ma=1 }
            /^MemFree:/      { mf=$2 }
            /^Buffers:/      { bf=$2 }
            /^Cached:/       { ca=$2 }
            /^SwapTotal:/    { st=$2 }
            /^SwapFree:/     { sf=$2 }
            END {
                if (!has_ma) {
                    ma = mf + bf + ca
                    if (ma > mt) ma = mt
                }
                mu = mt - ma
                if (mu < 0) mu = 0
                pct = (mt > 0) ? int((mu * 100) / mt) : 0
                printf "%d|%d|%d|%d|%d|%d", mt, mu, ma, pct, st, sf
            }
        ' /proc/meminfo 2>/dev/null || true)"
        if [ -n "$_mem_line" ]; then
            STATE_MEM_TOTAL_KB="$(printf '%s' "$_mem_line" | cut -d'|' -f1)"
            STATE_MEM_USED_KB="$(printf '%s' "$_mem_line" | cut -d'|' -f2)"
            STATE_MEM_AVAIL_KB="$(printf '%s' "$_mem_line" | cut -d'|' -f3)"
            STATE_MEM_PCT="$(printf '%s' "$_mem_line" | cut -d'|' -f4)"
            STATE_SWAP_TOTAL_KB="$(printf '%s' "$_mem_line" | cut -d'|' -f5)"
            STATE_SWAP_FREE_KB="$(printf '%s' "$_mem_line" | cut -d'|' -f6)"
            STATE_MEM_TOTAL_MB=$(( STATE_MEM_TOTAL_KB / 1024 ))
            STATE_MEM_AVAIL_MB=$(( STATE_MEM_AVAIL_KB / 1024 ))
        fi
    fi

    STATE_CGROUP_LIMIT_MB=""
    _cg=""
    if [ -r /sys/fs/cgroup/memory.max ]; then
        _cg="$(cat /sys/fs/cgroup/memory.max 2>/dev/null || true)"
    elif [ -r /sys/fs/cgroup/memory/memory.limit_in_bytes ]; then
        _cg="$(cat /sys/fs/cgroup/memory/memory.limit_in_bytes 2>/dev/null || true)"
    fi
    case "$_cg" in
        ''|max|*[!0-9]*) ;;
        *)
            _cg_mb="$(awk -v b="$_cg" 'BEGIN { if (b < 1000000000000000) printf "%d", b/1048576 }')"
            if [ -n "$_cg_mb" ]; then STATE_CGROUP_LIMIT_MB="$_cg_mb"; fi
            ;;
    esac
}

auto_sense_libc() {
    STATE_LIBC="unknown"
    STATE_LIBC_DETAIL=""
    STATE_GCOMPAT_NOTE=""

    if command -v ldd >/dev/null 2>&1; then
        _ldd_ver="$(ldd --version 2>&1 | head -n 2 || true)"
        if printf '%s' "$_ldd_ver" | grep -qiE 'glibc|gnu libc'; then
            STATE_LIBC="glibc"
            STATE_LIBC_DETAIL="$(printf '%s' "$_ldd_ver" | head -n 1)"
        elif printf '%s' "$_ldd_ver" | grep -qi 'musl'; then
            STATE_LIBC="musl"
            STATE_LIBC_DETAIL="$(printf '%s' "$_ldd_ver" | tr '\n' ' ' | sed 's/  */ /g; s/ $//')"
        fi
    fi

    if [ "$STATE_LIBC" = "unknown" ]; then
        if [ -e /lib/x86_64-linux-gnu/libc.so.6 ] || [ -e /lib64/libc.so.6 ]; then
            STATE_LIBC="glibc"
        else
            for _m in /lib/ld-musl-*.so*; do
                if [ -e "$_m" ]; then
                    STATE_LIBC="musl"
                    break
                fi
            done
        fi
    fi

    if [ "$STATE_LIBC" = "musl" ]; then
        for _ldr in /lib64/ld-linux-x86-64.so.2 /lib/ld-linux-x86-64.so.2; do
            if [ -e "$_ldr" ] || [ -L "$_ldr" ]; then
                _sz="$(wc -c < "$_ldr" 2>/dev/null | tr -d ' ' || printf '?')"
                STATE_GCOMPAT_NOTE="gcompat/stub ${_ldr} (${_sz} B)"
                break
            fi
        done
    fi

    _libs=""
    for _pair in 'stdc++:libstdc++.so*' 'gcc_s:libgcc_s.so*' 'OpenCL:libOpenCL.so*' 'CUDA:libcuda.so*'; do
        _label="${_pair%%:*}"
        _pat="${_pair#*:}"
        _hit=""
        for _dir in /lib /lib64 /usr/lib /usr/lib64 /lib/x86_64-linux-gnu /usr/lib/x86_64-linux-gnu /usr/local/cuda/lib64 /lib/aarch64-linux-gnu /usr/lib/aarch64-linux-gnu; do
            if [ ! -d "$_dir" ]; then continue; fi
            for _f in "$_dir"/$_pat; do
                if [ -e "$_f" ]; then
                    _hit="$_f"
                    break 2
                fi
            done
        done
        if [ -n "$_hit" ]; then
            _libs="${_libs}${_libs:+ | }${_label}=OK"
        else
            _libs="${_libs}${_libs:+ | }${_label}=NO"
        fi
    done
    STATE_RUNTIME_LIBS="$_libs"
}



dir_avail_mb() {
    _cp="$1"
    while [ ! -e "$_cp" ] && [ "$_cp" != "/" ]; do
        _cp="$(dirname "$_cp")"
    done
    _kb="$(df -Pk "$_cp" 2>/dev/null | awk 'NR>=2 && $(NF-1) ~ /%$/ {print $(NF-2); exit}' || true)"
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

auto_sense_disk() {
    STATE_DISK_REPORT=""
    _paths="/ /opt /var/lib /tmp /var/tmp /dev/shm"
    if [ -n "${HOME:-}" ] && [ -d "$HOME" ] && [ "$HOME" != "/" ]; then
        _paths="$_paths $HOME"
    fi
    if [ "$CFG_INSTALL_DIR" != "auto" ] && [ -n "$CFG_INSTALL_DIR" ]; then
        _paths="$_paths $CFG_INSTALL_DIR"
    fi

    _seen=""
    for _p in $_paths; do
        _check="$_p"
        while [ ! -e "$_check" ] && [ "$_check" != "/" ]; do
            _check="$(dirname "$_check")"
        done
        case " $_seen " in *" $_p "*) continue ;; esac
        _seen="$_seen $_p"

        _df="$(df -Pk "$_check" 2>/dev/null | awk 'NR>=2 && $(NF-1) ~ /%$/ {printf "%s|%s|%s|%s|%s", $(NF-4), $(NF-3), $(NF-2), $(NF-1), $NF; exit}' || true)"
        if [ -z "$_df" ]; then
            _df="$(df -k "$_check" 2>/dev/null | awk 'NR>=2 && $(NF-1) ~ /%$/ {printf "%s|%s|%s|%s|%s", $(NF-4), $(NF-3), $(NF-2), $(NF-1), $NF; exit}' || true)"
        fi
        if [ -z "$_df" ]; then continue; fi

        _tot="$(printf '%s' "$_df" | cut -d'|' -f1)"
        _usd="$(printf '%s' "$_df" | cut -d'|' -f2)"
        _avl="$(printf '%s' "$_df" | cut -d'|' -f3)"
        _pct="$(printf '%s' "$_df" | cut -d'|' -f4)"
        _mp="$(printf '%s' "$_df" | cut -d'|' -f5)"

        _mmeta="$(awk -v mp="$_mp" '$2 == mp {fst=$3; opt=$4} END {if (fst) print fst "|" opt}' /proc/mounts 2>/dev/null || true)"
        _fst="${_mmeta%%|*}"
        _opt="${_mmeta#*|}"
        if [ -z "$_fst" ]; then _fst="?"; fi

        _rw="rw"
        case ",${_opt}," in *,ro,*) _rw="ro" ;; esac
        _ex="exec"
        case ",${_opt}," in *,noexec,*) _ex="noexec" ;; esac

        _row="$(printf '%-12s %8s tot | %8s used | %8s free (%4s) | %-7s %s,%s [mp=%s]' \
            "$_p" "$(fmt_kb "$_tot")" "$(fmt_kb "$_usd")" "$(fmt_kb "$_avl")" "$_pct" "$_fst" "$_rw" "$_ex" "$_mp")"
        if [ -z "$STATE_DISK_REPORT" ]; then
            STATE_DISK_REPORT="$_row"
        else
            STATE_DISK_REPORT="${STATE_DISK_REPORT}
$_row"
        fi
    done
}

auto_sense_gpu() {
    STATE_HAS_NVIDIA_PCI="0"
    STATE_HAS_AMD_PCI="0"
    STATE_HAS_AMD_DGPU="0"
    STATE_HAS_AMD_IGPU="0"
    STATE_HAS_INTEL_PCI="0"
    STATE_HAS_INTEL_DGPU="0"
    STATE_HAS_INTEL_IGPU="0"
    STATE_HAS_VIRTUAL_GPU="0"
    STATE_HAS_BMC_DISPLAY="0"
    STATE_HAS_EGPU="0"
    STATE_HAS_TB_DEVICE="0"
    STATE_HAS_VGPU_NVIDIA="0"
    STATE_PCI_GPU_COUNT="0"
    STATE_PCI_GPU_LINES=""
    STATE_LSPCI_LINES=""
    STATE_DEV_NVIDIA_COUNT="0"
    STATE_NVIDIA_RW_COUNT="0"
    STATE_DEV_DRI_RENDER_COUNT="0"
    STATE_RENDER_RW_COUNT="0"
    STATE_DEV_KFD="0"
    STATE_KFD_RW="0"
    STATE_DEV_DXG="0"
    STATE_NVIDIA_SMI_GPUS="0"
    STATE_NVIDIA_DETAIL=""
    STATE_NVIDIA_VIRT_MODE=""
    STATE_NVIDIA_MIG_INFO=""
    STATE_ROCM_DETAIL=""
    STATE_OPENCL_DETAIL=""
    _summary=""

    for _tb in /sys/bus/thunderbolt/devices/[0-9]*-[0-9]*; do
        if [ -e "$_tb" ]; then
            STATE_HAS_TB_DEVICE="1"
            break
        fi
    done

    if command -v lspci >/dev/null 2>&1; then
        STATE_LSPCI_LINES="$(lspci 2>/dev/null | grep -iE 'vga|3d|display' || true)"
    fi

    for _dev in /sys/bus/pci/devices/*; do
        if [ ! -r "${_dev}/class" ]; then continue; fi
        _cls="$(cat "${_dev}/class" 2>/dev/null || true)"
        case "$_cls" in 0x03*) ;; *) continue ;; esac

        STATE_PCI_GPU_COUNT=$((STATE_PCI_GPU_COUNT + 1))
        _bdf="${_dev##*/}"
        _vnd="$(cat "${_dev}/vendor" 2>/dev/null || printf '?')"
        _did="$(cat "${_dev}/device" 2>/dev/null || printf '?')"
        _drv="-"
        if [ -L "${_dev}/driver" ]; then
            _drv="$(readlink "${_dev}/driver" 2>/dev/null || printf '-')"
            _drv="${_drv##*/}"
        fi

        _clbl="$(pci_class_label "$_cls")"
        _vn="$(vendor_name "$_vnd")"
        mark_vendor_basic "$_vnd"

        _pname=""
        if command -v lspci >/dev/null 2>&1; then
            _pname="$(lspci -s "$_bdf" 2>/dev/null | cut -d: -f3- | sed 's/^ //' || true)"
            if [ -z "$_pname" ]; then
                _pname="$(lspci -s "${_bdf#0000:}" 2>/dev/null | cut -d: -f3- | sed 's/^ //' || true)"
            fi
        fi

        _vram_mb="$(pci_drm_mem_mb "$_dev" "mem_info_vram_total")"
        _gtt_mb="$(pci_drm_mem_mb "$_dev" "mem_info_gtt_total")"
        _line="$(gpu_line_label "$_pname")"
        _type="Unknown"

        if pci_is_egpu "$_dev"; then
            STATE_HAS_EGPU="1"
            _egpu_tag="/eGPU"
        else
            _egpu_tag=""
        fi

        case "$_vnd" in
            0x10de|0x10DE)
                if [ "$STATE_ENV_IS_VIRT" = "1" ]; then
                    _type="dGPU/Cloud-Passthrough${_egpu_tag}"
                else
                    _type="dGPU${_egpu_tag}"
                fi
                ;;
            0x1002)
                if printf '%s' "$_pname" | grep -qiE 'Instinct|MI[0-9]{2,3}|Radeon PRO|FirePro'; then
                    _type="dGPU${_egpu_tag}"
                    STATE_HAS_AMD_DGPU="1"
                elif printf '%s' "$_pname" | grep -qiE 'Radeon RX|Radeon VII|Vega (56|64)|R9 |R7 |RX [0-9]{3,4}'; then
                    _type="dGPU${_egpu_tag}"
                    STATE_HAS_AMD_DGPU="1"
                elif printf '%s' "$_pname" | grep -qiE 'Renoir|Cezanne|Barcelo|Rembrandt|Phoenix|Hawk Point|Strix|Raphael|Granite Ridge|Picasso|Raven|Lucienne|Mendocino|Kaveri|Carrizo|Stoney|Vega [0-9]{1,2}\b'; then
                    _type="iGPU/APU"
                    STATE_HAS_AMD_IGPU="1"
                elif [ -n "$_vram_mb" ] && is_uint "$_vram_mb" && [ "$_vram_mb" -ge 2048 ]; then
                    _type="dGPU${_egpu_tag}"
                    STATE_HAS_AMD_DGPU="1"
                elif [ -n "$_vram_mb" ] && is_uint "$_vram_mb" && [ "$_vram_mb" -le 512 ] && [ -n "$_gtt_mb" ] && is_uint "$_gtt_mb" && [ "$_gtt_mb" -gt "$_vram_mb" ]; then
                    _type="iGPU/APU"
                    STATE_HAS_AMD_IGPU="1"
                else
                    _type="AMD-GPU(belum pasti)${_egpu_tag}"
                    STATE_HAS_AMD_DGPU="1"
                fi
                if [ "$STATE_ENV_IS_VIRT" = "1" ] && [ "$_type" = "dGPU" ]; then
                    _type="dGPU/Cloud-Passthrough"
                fi
                ;;
            0x8086)
                if printf '%s' "$_pname" | grep -qiE '\bArc\b|\bDG[12]\b|Data Center GPU|Flex [0-9]'; then
                    _type="dGPU(Intel Arc)${_egpu_tag}"
                    STATE_HAS_INTEL_DGPU="1"
                elif printf '%s' "$_did" | grep -qiE '^0x(569|56a|56b|56c|e20|e21)'; then
                    _type="dGPU(Intel Arc)${_egpu_tag}"
                    STATE_HAS_INTEL_DGPU="1"
                else
                    _type="iGPU"
                    STATE_HAS_INTEL_IGPU="1"
                fi
                ;;
            0x1af4|0x1234|0x1b36|0x15ad|0x1013|0x80ee|0x1414)
                _type="Virtual Display"
                ;;
            0x1a03|0x102b)
                _type="BMC Display"
                ;;
        esac

        _extra=""
        if [ -n "$_vram_mb" ] && is_uint "$_vram_mb" && [ "$_vram_mb" -gt 0 ]; then
            _extra=" | vram=${_vram_mb} MiB"
        fi
        _summary="${_summary}${_summary:+, }PCI:${_vn}[${_type}](${_vnd}:${_did})"
        _pline="${_bdf} | ${_clbl} | ${_vn} (${_vnd}:${_did}) | drv=${_drv} | tipe=${_type} | lini=${_line}${_extra}"
        if [ -z "$STATE_PCI_GPU_LINES" ]; then
            STATE_PCI_GPU_LINES="$_pline"
        else
            STATE_PCI_GPU_LINES="${STATE_PCI_GPU_LINES}
$_pline"
        fi
    done

    for _d in /sys/class/drm/card* /sys/class/drm/renderD*; do
        if [ ! -e "$_d" ]; then continue; fi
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
                    mark_vendor_basic "$_vnd"
                    if [ "$_vnd" = "0x1002" ] && [ "$STATE_HAS_AMD_DGPU" = "0" ] && [ "$STATE_HAS_AMD_IGPU" = "0" ]; then
                        STATE_HAS_AMD_DGPU="1"
                    fi
                fi
                ;;
        esac
    done

    for _n in /dev/nvidia[0-9]*; do
        if [ -c "$_n" ]; then
            STATE_DEV_NVIDIA_COUNT=$((STATE_DEV_NVIDIA_COUNT + 1))
            if [ -r "$_n" ] && [ -w "$_n" ]; then
                STATE_NVIDIA_RW_COUNT=$((STATE_NVIDIA_RW_COUNT + 1))
            fi
        fi
    done
    for _r in /dev/dri/renderD*; do
        if [ -c "$_r" ]; then
            STATE_DEV_DRI_RENDER_COUNT=$((STATE_DEV_DRI_RENDER_COUNT + 1))
            if [ -r "$_r" ] && [ -w "$_r" ]; then
                STATE_RENDER_RW_COUNT=$((STATE_RENDER_RW_COUNT + 1))
            fi
        fi
    done
    if [ -c /dev/kfd ]; then
        STATE_DEV_KFD="1"
        if [ -r /dev/kfd ] && [ -w /dev/kfd ]; then
            STATE_KFD_RW="1"
        fi
    fi
    if [ -c /dev/dxg ]; then
        STATE_DEV_DXG="1"
    fi

    if command -v nvidia-smi >/dev/null 2>&1; then
        _nout="$(nvidia-smi -L 2>/dev/null || true)"
        if [ -n "$_nout" ]; then
            STATE_NVIDIA_SMI_GPUS="$(printf '%s\n' "$_nout" | grep -c '^GPU ' || true)"
            if ! is_uint "$STATE_NVIDIA_SMI_GPUS"; then STATE_NVIDIA_SMI_GPUS="0"; fi
            if [ "$STATE_NVIDIA_SMI_GPUS" -gt 0 ]; then
                STATE_NVIDIA_DETAIL="$(nvidia-smi --query-gpu=index,name,memory.total,driver_version,pci.bus_id --format=csv,noheader 2>/dev/null | head -n 8 || true)"
                STATE_NVIDIA_MIG_INFO="$(nvidia-smi --query-gpu=mig.mode.current --format=csv,noheader 2>/dev/null | tr '\n' ',' | sed 's/,$//' || true)"
                _nq="$(nvidia-smi -q 2>/dev/null || true)"
                if [ -n "$_nq" ]; then
                    _vmodes="$(printf '%s\n' "$_nq" | awk -F: '
                        /^[[:space:]]*(Virtualization Mode|vGPU Software Licensed Product|Host VGPU Mode)[[:space:]]*:/ {
                            k=$1; v=$2
                            gsub(/^[ \t]+|[ \t]+$/, "", k)
                            gsub(/^[ \t]+|[ \t]+$/, "", v)
                            if (v != "" && v != "N/A" && v != "None" && v != "[N/A]") print k "=" v
                        }' | head -n 4 | tr '\n' ';' | sed 's/;$//' || true)"
                    if [ -n "$_vmodes" ]; then
                        STATE_NVIDIA_VIRT_MODE="$_vmodes"
                        if printf '%s' "$_vmodes" | grep -qi 'vgpu'; then
                            STATE_HAS_VGPU_NVIDIA="1"
                        fi
                    fi
                fi
                _nnames="$(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -n 2 | tr '\n' ',' | sed 's/,$//' || true)"
                _ntag=""
                if [ "$STATE_HAS_VGPU_NVIDIA" = "1" ]; then
                    _ntag=" [vGPU]"
                elif [ "$STATE_ENV_IS_VIRT" = "1" ]; then
                    _ntag=" [Cloud/Passthrough]"
                elif [ "$STATE_HAS_EGPU" = "1" ]; then
                    _ntag=" [eGPU]"
                fi
                _nline="$(gpu_line_label "${_nnames:-}")"
                _summary="NVIDIA x${STATE_NVIDIA_SMI_GPUS}${_ntag}${_nnames:+ (${_nnames})}${_nline:+ [${_nline}]}"
            fi
        fi
    fi

    if command -v rocm-smi >/dev/null 2>&1; then
        STATE_ROCM_DETAIL="$(rocm-smi --showproductname 2>/dev/null | head -n 6 | tr '\n' ';' || true)"
    fi
    if command -v clinfo >/dev/null 2>&1; then
        STATE_OPENCL_DETAIL="$(clinfo -l 2>/dev/null | head -n 6 || true)"
    fi

    if [ -n "$_summary" ]; then
        STATE_GPU_SUMMARY="$_summary"
    else
        STATE_GPU_SUMMARY="tidak terdeteksi (CPU-only)"
    fi
}

auto_sense_net_and_tools() {
    _ips=""
    if command -v ip >/dev/null 2>&1; then
        _ips="$(ip -4 addr show scope global 2>/dev/null | awk '/inet /{print $2}' | cut -d/ -f1 | tr '\n' ' ' | sed 's/ $//' || true)"
    fi
    if [ -z "$_ips" ] && command -v hostname >/dev/null 2>&1; then
        _hips="$(hostname -I 2>/dev/null || hostname -i 2>/dev/null || true)"
        _filt=""
        for _h in $_hips; do
            case "$_h" in 127.*|::1) ;; *) _filt="${_filt}${_filt:+ }$_h" ;; esac
        done
        _ips="$_filt"
    fi
    if [ -z "$_ips" ] && command -v ifconfig >/dev/null 2>&1; then
        _ips="$(ifconfig 2>/dev/null | awk '/inet /{print $2}' | sed 's/^addr://' | grep -v '^127\.' | tr '\n' ' ' | sed 's/ $//' || true)"
    fi
    STATE_LOCAL_IP="${_ips:--}"

    if [ -r /etc/resolv.conf ]; then
        _ns="$(awk '/^nameserver/{print $2}' /etc/resolv.conf 2>/dev/null | head -n 3 | tr '\n' ' ' | sed 's/ $//' || true)"
        if [ -n "$_ns" ]; then STATE_DNS_SERVERS="$_ns"; fi
    fi

    if command -v python3 >/dev/null 2>&1; then
        STATE_TCP_PROBE_TOOL="python3"
    elif command -v nc >/dev/null 2>&1; then
        STATE_TCP_PROBE_TOOL="nc"
    elif command -v bash >/dev/null 2>&1; then
        STATE_TCP_PROBE_TOOL="bash/tcp"
    elif command -v curl >/dev/null 2>&1; then
        STATE_TCP_PROBE_TOOL="curl"
    else
        STATE_TCP_PROBE_TOOL="none"
    fi

    _av=""
    _ms=""
    for _t in curl wget tar gzip file sha256sum nc lspci nvidia-smi clinfo rocm-smi systemctl rc-update crontab python3 sysctl; do
        if command -v "$_t" >/dev/null 2>&1; then
            _av="${_av}${_av:+ }$_t"
        else
            _ms="${_ms}${_ms:+ }$_t"
        fi
    done
    STATE_TOOLS_AVAIL="${_av:-none}"
    STATE_TOOLS_MISS="${_ms:-none}"
}

auto_choose_install_dir() {
    if [ "$CFG_INSTALL_DIR" != "auto" ]; then
        STATE_INSTALL_DIR="$CFG_INSTALL_DIR"
        if dir_is_volatile "$STATE_INSTALL_DIR"; then
            STATE_INSTALL_VOLATILE="1"
            STATE_INSTALL_SOURCE="cli/env (tmpfs/volatile, $(dir_avail_mb "$CFG_INSTALL_DIR") MiB bebas)"
        else
            STATE_INSTALL_VOLATILE="0"
            STATE_INSTALL_SOURCE="cli/env (persisten, $(dir_avail_mb "$CFG_INSTALL_DIR") MiB bebas)"
        fi
        sys_refresh_install_paths
        return 0
    fi

    _cands=""
    if [ "$STATE_UNPRIVILEGED" = "0" ]; then
        _cands="/opt/srbminer /var/lib/srbminer /var/tmp/srbminer /tmp/srbminer"
    else
        if [ -n "${HOME:-}" ] && [ "$HOME" != "/" ]; then _cands="${HOME%/}/.local/share/srbminer"; fi
        _cands="$_cands /var/tmp/srbminer_u${STATE_UID} /tmp/srbminer_u${STATE_UID}"
    fi

    _first_vol=""
    _first_vol_mb="0"
    for _cand in $_cands; do
        _mb="$(dir_avail_mb "$_cand")"
        if [ "$_mb" -lt 250 ]; then continue; fi
        if dir_mount_is_noexec "$_cand"; then continue; fi
        if [ "$CFG_ACTION" = "run" ]; then
            dir_probe_exec_write "$_cand" || continue
        else
            dir_is_writable_or_creatable "$_cand" || continue
        fi
        if dir_is_volatile "$_cand"; then
            if [ -z "$_first_vol" ]; then
                _first_vol="$_cand"
                _first_vol_mb="$_mb"
            fi
            continue
        fi
        STATE_INSTALL_DIR="$_cand"
        STATE_INSTALL_VOLATILE="0"
        STATE_INSTALL_SOURCE="auto (persisten, exec OK, ${_mb} MiB bebas)"
        sys_refresh_install_paths
        return 0
    done

    if [ -n "$_first_vol" ]; then
        STATE_INSTALL_DIR="$_first_vol"
        STATE_INSTALL_VOLATILE="1"
        STATE_INSTALL_SOURCE="auto (tmpfs/volatile, exec OK, ${_first_vol_mb} MiB bebas)"
        sys_refresh_install_paths
        return 0
    fi

    STATE_INSTALL_DIR="${STATE_RUNTIME_DIR}/srbminer"
    if dir_is_volatile "$STATE_INSTALL_DIR"; then STATE_INSTALL_VOLATILE="1"; else STATE_INSTALL_VOLATILE="0"; fi
    STATE_INSTALL_SOURCE="fallback"
    sys_refresh_install_paths
}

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
    if command -v nc >/dev/null 2>&1; then
        if command -v timeout >/dev/null 2>&1; then
            timeout 4 nc -z -w 3 "$_host" "$_port" >/dev/null 2>&1 && return 0 || return 1
        else
            nc -z -w 3 "$_host" "$_port" >/dev/null 2>&1 && return 0 || return 1
        fi
    fi
    if command -v bash >/dev/null 2>&1; then
        if command -v timeout >/dev/null 2>&1; then
            timeout 4 bash -c "exec 3<>/dev/tcp/${_host}/${_port}" >/dev/null 2>&1 && return 0 || return 1
        else
            bash -c "exec 3<>/dev/tcp/${_host}/${_port}" >/dev/null 2>&1 && return 0 || return 1
        fi
    fi
    if command -v curl >/dev/null 2>&1; then
        _out="$(curl -s --connect-timeout 3 --max-time 3 "telnet://${_host}:${_port}" </dev/null 2>&1 || true)"
        if printf '%s' "$_out" | grep -qiE 'refused|could not resolve|failed to connect|timed out'; then
            return 1
        fi
        case "$_out" in *"Connected"*|*"Empty reply"*) return 0 ;; esac
    fi
    return 2
}

auto_decide_pool() {
    if [ "$STATE_ACTIVE_ENGINE" = "cpu" ]; then
        STATE_SELECTED_POOL="$CFG_XMR_POOL"
        case "$CFG_XMR_TLS" in
            1) STATE_XMR_TLS_RESOLVED="1" ;;
            0) STATE_XMR_TLS_RESOLVED="0" ;;
            auto)
                case "$CFG_XMR_POOL" in
                    *:443|*:2443|*:3334|*:10128|*:9000) STATE_XMR_TLS_RESOLVED="1" ;;
                    *) STATE_XMR_TLS_RESOLVED="0" ;;
                esac
                ;;
        esac
        _rc=0
        net_tcp_reachable "$CFG_XMR_POOL" || _rc=$?
        case "$_rc" in
            0) STATE_POOL_STATUS="REACHABLE via ${STATE_TCP_PROBE_TOOL}"; return 0 ;;
            2) STATE_POOL_STATUS="SKIPPED (no TCP probe tool)"; return 0 ;;
        esac
        STATE_POOL_STATUS="UNREACHABLE via ${STATE_TCP_PROBE_TOOL}"
        if [ -n "$CFG_XMR_BACKUP_POOL" ] && [ "$CFG_AUTO_ROUTE" = "1" ]; then
            if net_tcp_reachable "$CFG_XMR_BACKUP_POOL"; then
                log_warn "Pool XMR utama ($CFG_XMR_POOL) tak terjangkau; beralih ke backup ($CFG_XMR_BACKUP_POOL)."
                STATE_SELECTED_POOL="$CFG_XMR_BACKUP_POOL"
                STATE_POOL_STATUS="FALLBACK REACHABLE (dari $CFG_XMR_POOL)"
                if [ "$CFG_XMR_TLS" = "auto" ]; then
                    case "$CFG_XMR_BACKUP_POOL" in
                        *:443|*:2443|*:3334|*:10128|*:9000) STATE_XMR_TLS_RESOLVED="1" ;;
                        *) STATE_XMR_TLS_RESOLVED="0" ;;
                    esac
                fi
            fi
        fi
        return 0
    fi

    STATE_SELECTED_POOL="$CFG_POOL"
    _rc=0
    net_tcp_reachable "$CFG_POOL" || _rc=$?
    case "$_rc" in
        0)
            STATE_POOL_STATUS="REACHABLE via ${STATE_TCP_PROBE_TOOL}"
            return 0 ;;
        2)
            STATE_POOL_STATUS="SKIPPED (no TCP probe tool)"
            return 0 ;;
    esac

    STATE_POOL_STATUS="UNREACHABLE via ${STATE_TCP_PROBE_TOOL}"
    if [ "$CFG_AUTO_ROUTE" != "1" ]; then return 0; fi

    _fb_list=""
    if [ -n "$CFG_BACKUP_POOL" ]; then _fb_list="$CFG_BACKUP_POOL"; fi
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

# [3b] Autostart Backend Detection
systemd_version_num() {
    _sv="$(systemctl --version 2>/dev/null | awk 'NR==1{print $2}' || printf '0')"
    if is_uint "${_sv:-}"; then printf '%s' "$_sv"; else printf '0'; fi
}

systemd_is_active_pid1() {
    [ -d /run/systemd/system ] && command -v systemctl >/dev/null 2>&1 && systemctl list-units >/dev/null 2>&1
}

systemd_user_available() {
    command -v systemctl >/dev/null 2>&1 && systemctl --user list-units >/dev/null 2>&1
}

systemd_user_linger_enabled() {
    if command -v loginctl >/dev/null 2>&1; then
        _lg="$(loginctl show-user "$STATE_USER" -p Linger 2>/dev/null | cut -d= -f2 || true)"
        [ "$_lg" = "yes" ] && return 0
    fi
    [ -f "/var/lib/systemd/linger/${STATE_USER}" ] && return 0
    return 1
}

openrc_available() {
    [ -x /sbin/openrc-run ] && command -v rc-update >/dev/null 2>&1
}

rclocal_path_resolve() {
    if [ -f /etc/rc.local ]; then
        printf '/etc/rc.local'
    elif [ -f /etc/rc.d/rc.local ]; then
        printf '/etc/rc.d/rc.local'
    else
        printf ''
    fi
}

auto_decide_autostart() {
    STATE_AUTOSTART_METHOD="none"
    STATE_AUTOSTART_NOTE=""

    if [ "$CFG_FOREGROUND" = "1" ] || [ "$CFG_AUTOSTART" = "0" ] || [ "$CFG_AUTOSTART_METHOD" = "none" ]; then
        CFG_AUTOSTART="0"
        STATE_AUTOSTART_METHOD="none"
        return 0
    fi

    if [ "$CFG_AUTOSTART_METHOD" != "auto" ]; then
        case "$CFG_AUTOSTART_METHOD" in
            systemd)
                if [ "$STATE_UNPRIVILEGED" = "0" ] && systemd_is_active_pid1; then
                    STATE_AUTOSTART_METHOD="systemd"
                else
                    STATE_AUTOSTART_METHOD="none"
                    STATE_AUTOSTART_NOTE="systemd system unit butuh root & PID 1 systemd."
                fi
                ;;
            systemd-user)
                if systemd_user_available; then
                    STATE_AUTOSTART_METHOD="systemd-user"
                    if ! systemd_user_linger_enabled; then
                        STATE_AUTOSTART_NOTE="linger belum aktif (jalankan: sudo loginctl enable-linger ${STATE_USER})."
                    fi
                else
                    STATE_AUTOSTART_METHOD="none"
                    STATE_AUTOSTART_NOTE="systemd --user tidak tersedia di sesi ini."
                fi
                ;;
            openrc)
                if [ "$STATE_UNPRIVILEGED" = "0" ] && openrc_available; then
                    STATE_AUTOSTART_METHOD="openrc"
                else
                    STATE_AUTOSTART_METHOD="none"
                    STATE_AUTOSTART_NOTE="OpenRC butuh root, /sbin/openrc-run, & rc-update."
                fi
                ;;
            rc-local)
                if [ "$STATE_UNPRIVILEGED" = "0" ]; then
                    STATE_AUTOSTART_METHOD="rc-local"
                else
                    STATE_AUTOSTART_METHOD="none"
                    STATE_AUTOSTART_NOTE="rc.local butuh hak akses root."
                fi
                ;;
            cron)
                if command -v crontab >/dev/null 2>&1; then
                    STATE_AUTOSTART_METHOD="cron"
                else
                    STATE_AUTOSTART_METHOD="none"
                    STATE_AUTOSTART_NOTE="Perintah crontab tidak ditemukan."
                fi
                ;;
        esac
        if [ "$STATE_AUTOSTART_METHOD" != "none" ]; then CFG_AUTOSTART="1"; else CFG_AUTOSTART="0"; fi
        return 0
    fi

    if [ "$STATE_UNPRIVILEGED" = "0" ]; then
        if systemd_is_active_pid1; then
            STATE_AUTOSTART_METHOD="systemd"
        elif openrc_available; then
            STATE_AUTOSTART_METHOD="openrc"
        elif [ -n "$(rclocal_path_resolve)" ]; then
            STATE_AUTOSTART_METHOD="rc-local"
        elif command -v crontab >/dev/null 2>&1; then
            STATE_AUTOSTART_METHOD="cron"
        else
            STATE_AUTOSTART_METHOD="none"
            STATE_AUTOSTART_NOTE="Tidak ditemukan systemd, OpenRC, rc.local, maupun crontab."
        fi
    else
        if systemd_user_available && systemd_user_linger_enabled; then
            STATE_AUTOSTART_METHOD="systemd-user"
        elif command -v crontab >/dev/null 2>&1; then
            STATE_AUTOSTART_METHOD="cron"
        elif systemd_user_available; then
            STATE_AUTOSTART_METHOD="systemd-user"
            STATE_AUTOSTART_NOTE="linger belum aktif (jalankan: sudo loginctl enable-linger ${STATE_USER})."
        else
            STATE_AUTOSTART_METHOD="none"
            STATE_AUTOSTART_NOTE="Non-root tanpa linger/crontab; jalankan sebagai root atau pasang cron."
        fi
    fi

    if [ "$STATE_AUTOSTART_METHOD" != "none" ]; then CFG_AUTOSTART="1"; else CFG_AUTOSTART="0"; fi
}

auto_decide_execution_plan() {
    auto_sense_system
    auto_sense_libc
    auto_sense_disk
    auto_sense_gpu
    auto_sense_net_and_tools

    STATE_GPU_COMPATIBLE="1"
    STATE_CPU_COMPATIBLE="1"
    STATE_COMPATIBLE="1"
    STATE_ACTIVE_ENGINE="gpu"
    STATE_FALLBACK_REASON=""
    STATE_INCOMPAT_REASONS=""
    STATE_WARN_NOTES=""

    # Evaluasi dasar kelayakan CPU (XMRig static x86_64)
    if [ "$STATE_ARCH" != "x86_64" ]; then
        STATE_CPU_COMPATIBLE="0"
    fi

    # Evaluasi dasar kelayakan GPU (SRBMiner-Multi pearlhash)
    if [ "$STATE_ARCH" != "x86_64" ]; then
        STATE_GPU_COMPATIBLE="0"
        add_blocker "Arsitektur ${STATE_ARCH} tidak didukung (SRBMiner-Multi & XMRig static hanya x86_64)."
    fi

    if [ "$STATE_LIBC" = "musl" ]; then
        STATE_GPU_COMPATIBLE="0"
        add_blocker "C library musl${STATE_GCOMPAT_NOTE:+ (${STATE_GCOMPAT_NOTE})} — binary tertutup SRBMiner-MULTI butuh GNU glibc penuh (rawan Bus error)."
    elif [ "$STATE_LIBC" = "unknown" ]; then
        add_warn_note "C library tidak teridentifikasi; pastikan GNU glibc tersedia untuk mode GPU."
    fi

    # Klasifikasi Topologi GPU
    if [ "$STATE_NVIDIA_SMI_GPUS" -gt 1 ]; then
        STATE_TOPOLOGY_ID="T1"
        STATE_TOPOLOGY_DESC="Multi-GPU NVIDIA (${STATE_NVIDIA_SMI_GPUS} unit siap)"
        if [ "$STATE_HAS_VGPU_NVIDIA" = "1" ]; then
            add_warn_note "Mode NVIDIA vGPU terdeteksi; pastikan profil lisensi/komputasi CUDA diizinkan oleh hypervisor."
        fi
        if [ "$STATE_UNPRIVILEGED" = "1" ] && [ "$STATE_DEV_NVIDIA_COUNT" -gt 0 ] && [ "$STATE_NVIDIA_RW_COUNT" -eq 0 ]; then
            STATE_GPU_COMPATIBLE="0"
            add_blocker "User '${STATE_USER}' tidak punya izin read/write ke /dev/nvidia* (cek grup video/render atau jalankan sebagai root)."
        fi
    elif [ "$STATE_NVIDIA_SMI_GPUS" -eq 1 ]; then
        STATE_TOPOLOGY_ID="T2"
        STATE_TOPOLOGY_DESC="Single-GPU NVIDIA (1 unit siap)"
        if [ "$STATE_HAS_VGPU_NVIDIA" = "1" ]; then
            add_warn_note "Mode NVIDIA vGPU terdeteksi; pastikan profil lisensi/komputasi CUDA diizinkan oleh hypervisor."
        fi
        if [ "$STATE_UNPRIVILEGED" = "1" ] && [ "$STATE_DEV_NVIDIA_COUNT" -gt 0 ] && [ "$STATE_NVIDIA_RW_COUNT" -eq 0 ]; then
            STATE_GPU_COMPATIBLE="0"
            add_blocker "User '${STATE_USER}' tidak punya izin read/write ke /dev/nvidia* (cek grup video/render atau jalankan sebagai root)."
        fi
    elif [ "$STATE_HAS_AMD_DGPU" = "1" ] && { [ "$STATE_DEV_KFD" = "1" ] || [ "$STATE_DEV_DRI_RENDER_COUNT" -gt 0 ]; }; then
        STATE_TOPOLOGY_ID="T3"
        STATE_TOPOLOGY_DESC="GPU AMD + Device Node (OpenCL/ROCm)"
        if [ "$STATE_UNPRIVILEGED" = "1" ] && [ "$STATE_KFD_RW" = "0" ] && [ "$STATE_RENDER_RW_COUNT" -eq 0 ]; then
            STATE_GPU_COMPATIBLE="0"
            add_blocker "User '${STATE_USER}' tidak punya izin read/write ke /dev/kfd maupun /dev/dri/renderD* (tambahkan ke grup video,render atau jalankan sebagai root)."
        fi
    elif [ "$STATE_HAS_NVIDIA_PCI" = "1" ]; then
        STATE_TOPOLOGY_ID="T4"
        STATE_TOPOLOGY_DESC="GPU NVIDIA di PCI, Driver/Passthrough Belum Siap"
        STATE_GPU_COMPATIBLE="0"
        add_blocker "PCI NVIDIA terdeteksi tetapi nvidia-smi / /dev/nvidia* belum aktif (pasang driver NVIDIA atau aktifkan --gpus all)."
    elif [ "$STATE_HAS_AMD_DGPU" = "1" ]; then
        STATE_TOPOLOGY_ID="T4"
        STATE_TOPOLOGY_DESC="GPU AMD di PCI, Device Node Belum Diteruskan"
        STATE_GPU_COMPATIBLE="0"
        add_blocker "PCI AMD terdeteksi tetapi /dev/kfd dan /dev/dri/renderD* kosong (pasang ROCm/OpenCL atau passthrough device)."
    elif [ "$STATE_HAS_AMD_IGPU" = "1" ]; then
        STATE_TOPOLOGY_ID="T4"
        STATE_TOPOLOGY_DESC="AMD iGPU/APU Terdeteksi"
        if [ "$CFG_ALLOW_IGPU" = "1" ]; then
            if [ "$STATE_DEV_KFD" = "0" ] && [ "$STATE_DEV_DRI_RENDER_COUNT" -eq 0 ]; then
                STATE_GPU_COMPATIBLE="0"
                add_blocker "AMD iGPU/APU terdeteksi, tetapi /dev/kfd dan /dev/dri/renderD* belum tersedia."
            elif [ "$STATE_UNPRIVILEGED" = "1" ] && [ "$STATE_KFD_RW" = "0" ] && [ "$STATE_RENDER_RW_COUNT" -eq 0 ]; then
                STATE_GPU_COMPATIBLE="0"
                add_blocker "User '${STATE_USER}' tidak punya izin read/write ke /dev/kfd atau /dev/dri/renderD* (tambahkan ke grup video,render)."
            else
                add_warn_note "Mode --allow-igpu aktif pada AMD iGPU/APU; performa & dukungan pearlhash terbatas."
            fi
        else
            STATE_GPU_COMPATIBLE="0"
            add_blocker "Hanya AMD iGPU/APU terdeteksi (bukan dGPU); gunakan --allow-igpu jika tetap ingin mencoba."
        fi
    elif [ "$STATE_HAS_INTEL_PCI" = "1" ]; then
        STATE_TOPOLOGY_ID="T4"
        if [ "$STATE_HAS_INTEL_DGPU" = "1" ]; then
            STATE_TOPOLOGY_DESC="Intel dGPU (Arc/Data Center) Terdeteksi"
        else
            STATE_TOPOLOGY_DESC="Intel iGPU Terdeteksi"
        fi
        if [ "$CFG_ALLOW_IGPU" = "1" ]; then
            if [ "$STATE_DEV_DRI_RENDER_COUNT" -eq 0 ]; then
                STATE_GPU_COMPATIBLE="0"
                add_blocker "GPU Intel terdeteksi, tetapi /dev/dri/renderD* tidak tersedia (cek driver i915/xe)."
            elif [ "$STATE_UNPRIVILEGED" = "1" ] && [ "$STATE_RENDER_RW_COUNT" -eq 0 ]; then
                STATE_GPU_COMPATIBLE="0"
                add_blocker "User '${STATE_USER}' tidak punya izin read/write ke /dev/dri/renderD* (tambahkan ke grup video,render)."
            else
                add_warn_note "Mode --allow-igpu/--allow-intel aktif; pastikan driver OpenCL Intel terpasang & pearlhash didukung."
            fi
        else
            STATE_GPU_COMPATIBLE="0"
            if [ "$STATE_HAS_INTEL_DGPU" = "1" ]; then
                add_blocker "GPU Intel Arc/dGPU terdeteksi; gunakan --allow-intel (atau --allow-igpu) jika ingin menguji dukungan pearlhash."
            else
                add_blocker "Hanya Intel iGPU terdeteksi; tidak optimal untuk pearlhash (pakai --allow-igpu jika tetap ingin mencoba)."
            fi
        fi
    elif [ "$STATE_DEV_DXG" = "1" ]; then
        STATE_TOPOLOGY_ID="T4"
        STATE_TOPOLOGY_DESC="WSL2 / Hyper-V GPU-PV (/dev/dxg) Belum Terhubung ke CUDA/ROCm"
        STATE_GPU_COMPATIBLE="0"
        add_blocker "/dev/dxg terdeteksi (WSL2/GPU-PV), tetapi nvidia-smi / driver CUDA Linux belum aktif di dalam instance."
    elif [ "$STATE_DEV_DRI_RENDER_COUNT" -gt 0 ] && [ "$STATE_HAS_VIRTUAL_GPU" = "0" ] && [ "$STATE_HAS_BMC_DISPLAY" = "0" ]; then
        STATE_TOPOLOGY_ID="T3"
        STATE_TOPOLOGY_DESC="DRI Render Node Ada (Vendor PCI Tersembunyi — butuh probe)"
        if [ "$STATE_UNPRIVILEGED" = "1" ] && [ "$STATE_RENDER_RW_COUNT" -eq 0 ]; then
            STATE_GPU_COMPATIBLE="0"
            add_blocker "User '${STATE_USER}' tidak punya izin read/write ke /dev/dri/renderD* (tambahkan ke grup video,render)."
        fi
    else
        STATE_TOPOLOGY_ID="T5"
        if [ "$STATE_HAS_BMC_DISPLAY" = "1" ] && [ "$STATE_HAS_VIRTUAL_GPU" = "0" ]; then
            STATE_TOPOLOGY_DESC="CPU-only / BMC Display Saja (${STATE_ENV_TYPE})"
        else
            STATE_TOPOLOGY_DESC="CPU-only / Display Virtual (${STATE_ENV_TYPE})"
        fi
        STATE_GPU_COMPATIBLE="0"
        add_blocker "Tidak ada GPU fisik NVIDIA/AMD siap pakai untuk algoritma GPU pearlhash."
    fi

    if [ "$STATE_ARCH" != "x86_64" ] || [ "$STATE_LIBC" = "musl" ]; then
        STATE_TOPOLOGY_ID="T5"
        if [ "$STATE_ARCH" != "x86_64" ]; then
            STATE_TOPOLOGY_DESC="Arsitektur Tidak Didukung (${STATE_ARCH})"
        else
            STATE_TOPOLOGY_DESC="Alpine / musl libc + $(printf '%s' "$STATE_GPU_SUMMARY" | cut -c1-40)"
        fi
    fi

    # Keputusan engine aktif (GPU vs auto-fallback CPU XMR)
    if [ "$CFG_ENGINE" = "cpu" ]; then
        STATE_ACTIVE_ENGINE="cpu"
        STATE_INCOMPAT_REASONS=""
        STATE_TOPOLOGY_ID="T6"
        STATE_TOPOLOGY_DESC="Mode CPU Dipaksa (--engine cpu / Monero XMR)"
        if [ "$STATE_CPU_COMPATIBLE" = "1" ]; then
            STATE_COMPATIBLE="1"
        else
            STATE_COMPATIBLE="0"
            add_blocker "Arsitektur ${STATE_ARCH} tidak didukung untuk XMRig Linux static (x86_64)."
        fi
    elif [ "$CFG_ENGINE" = "gpu" ]; then
        STATE_ACTIVE_ENGINE="gpu"
        STATE_COMPATIBLE="$STATE_GPU_COMPATIBLE"
    else
        # auto
        if [ "$STATE_GPU_COMPATIBLE" = "1" ]; then
            STATE_ACTIVE_ENGINE="gpu"
            STATE_COMPATIBLE="1"
        elif [ "$CFG_AUTO_CPU_FALLBACK" = "1" ] && [ "$STATE_CPU_COMPATIBLE" = "1" ]; then
            STATE_ACTIVE_ENGINE="cpu"
            STATE_COMPATIBLE="1"
            STATE_FALLBACK_REASON="$(printf '%s' "$STATE_INCOMPAT_REASONS" | tr '\n' '; ' | sed 's/; $//')"
            STATE_INCOMPAT_REASONS=""
            STATE_TOPOLOGY_ID="T6"
            STATE_TOPOLOGY_DESC="Auto-Fallback CPU Mode (Monero XMR / RandomX)"
            add_warn_note "GPU tidak kompatibel (${STATE_FALLBACK_REASON}); otomatis beralih ke mode CPU (XMR)."
            if [ "$STATE_LIBC" = "musl" ]; then
                add_warn_note "Sistem menggunakan musl libc; XMRig static binary (linux-static-x64) tetap dipakai untuk kompatibilitas."
            fi
        else
            STATE_ACTIVE_ENGINE="gpu"
            STATE_COMPATIBLE="0"
        fi
    fi

    # Peringatan spesifik mode CPU RandomX
    if [ "$STATE_ACTIVE_ENGINE" = "cpu" ]; then
        if [ "$STATE_MEM_AVAIL_MB" -gt 0 ] && [ "$STATE_MEM_AVAIL_MB" -lt 2300 ]; then
            add_warn_note "RAM bebas < 2.3 GiB (${STATE_MEM_AVAIL_MB} MiB); RandomX otomatis beralih ke light mode (hashrate lebih rendah, aman dari OOM)."
        fi
        if [ "$STATE_CPU_FLAGS" != "none" ]; then
            case " $STATE_CPU_FLAGS " in
                *" aes "*) ;;
                *) add_warn_note "CPU flag 'aes' tidak terdeteksi; performa RandomX akan jauh lebih rendah." ;;
            esac
        fi
        if [ "$STATE_UNPRIVILEGED" = "1" ]; then
            add_warn_note "User non-root ('${STATE_USER}'); optimasi MSR mod & sysctl hugepages dilewati otomatis."
        fi
    fi

    if [ "$STATE_HAS_EGPU" = "1" ]; then
        add_warn_note "Perangkat PCIe terdeteksi bersifat removable/untrusted (kemungkinan eGPU Thunderbolt/USB4)."
    fi

    auto_choose_install_dir
    _inst_mb="$(dir_avail_mb "$STATE_INSTALL_DIR")"
    _min_disk=150
    if [ "$STATE_ACTIVE_ENGINE" = "cpu" ]; then _min_disk=50; fi
    if [ "$_inst_mb" -lt "$_min_disk" ]; then
        STATE_COMPATIBLE="0"
        add_blocker "Ruang disk di ${STATE_INSTALL_DIR} kurang (${_inst_mb} MiB, minimal ${_min_disk} MiB)."
    elif [ "$_inst_mb" -lt 512 ]; then
        add_warn_note "Ruang disk di ${STATE_INSTALL_DIR} mulai sempit (${_inst_mb} MiB bebas)."
    fi
    if dir_mount_is_noexec "$STATE_INSTALL_DIR"; then
        STATE_COMPATIBLE="0"
        add_blocker "Partisi untuk ${STATE_INSTALL_DIR} di-mount dengan opsi noexec."
    fi

    if [ "$STATE_MEM_AVAIL_MB" -gt 0 ] && [ "$STATE_MEM_AVAIL_MB" -lt 512 ]; then
        add_warn_note "RAM bebas rendah (${STATE_MEM_AVAIL_MB} MiB); rawan OOM saat miner aktif."
    fi
    if [ -n "$STATE_CGROUP_LIMIT_MB" ] && [ "$STATE_CGROUP_LIMIT_MB" -lt 1024 ]; then
        add_warn_note "Limit memori container (cgroup) kecil: ${STATE_CGROUP_LIMIT_MB} MiB."
    fi

    # Hitung thread XMRig
    if [ "$CFG_XMR_THREADS" -gt 0 ]; then
        STATE_XMR_THREADS_RESOLVED="$CFG_XMR_THREADS"
    else
        STATE_XMR_THREADS_RESOLVED="auto (hint=${CFG_XMR_MAX_HINT}%)"
    fi

    if [ "$STATE_ACTIVE_ENGINE" = "cpu" ]; then
        STATE_SELECTED_POOL="$CFG_XMR_POOL"
    else
        STATE_SELECTED_POOL="$CFG_POOL"
    fi

    if [ "$CFG_ACTION" = "plan" ] || [ "$CFG_ACTION" = "check" ] || [ "$STATE_COMPATIBLE" = "1" ]; then
        auto_decide_pool
    else
        STATE_POOL_STATUS="dilewati (host tidak kompatibel)"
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

    auto_decide_autostart
    if [ "$CFG_AUTOSTART" = "1" ]; then
        if [ "$STATE_INSTALL_VOLATILE" = "1" ]; then
            add_warn_note "Install dir '${STATE_INSTALL_DIR}' di tmpfs/ramfs (hilang saat reboot); pakai --install-dir persisten."
        fi
        if [ "$STATE_DATA_VOLATILE" = "1" ]; then
            add_warn_note "State dir '${STATE_DATA_DIR}' di tmpfs/ramfs (manifest/log hilang saat reboot)."
        fi
        if [ "$STATE_ENV_IS_CONTAINER" = "1" ]; then
            add_warn_note "Lingkungan container terdeteksi; autostart reboot host biasanya butuh policy container (mis. --restart=unless-stopped)."
        fi
        if [ -n "$STATE_AUTOSTART_NOTE" ]; then
            add_warn_note "Autostart: ${STATE_AUTOSTART_NOTE}"
        fi
    elif [ -n "$STATE_AUTOSTART_NOTE" ]; then
        add_warn_note "Autostart tidak aktif: ${STATE_AUTOSTART_NOTE}"
    fi
}

auto_print_plan() {
    _verdict="\033[1;31mTIDAK KOMPATIBEL (STOP)\033[0m"
    if [ "$STATE_COMPATIBLE" = "1" ]; then
        if [ "$STATE_ACTIVE_ENGINE" = "cpu" ] && [ -n "$STATE_FALLBACK_REASON" ]; then
            _verdict="\033[1;33mKOMPATIBEL VIA FALLBACK CPU (XMR)\033[0m"
        elif [ "$STATE_ACTIVE_ENGINE" = "cpu" ]; then
            _verdict="\033[1;32mKOMPATIBEL — CPU MODE (XMR)\033[0m"
        else
            _verdict="\033[1;32mKOMPATIBEL — GPU MODE (PRL)\033[0m"
        fi
    fi

    if [ "$STATE_ACTIVE_ENGINE" = "cpu" ]; then
        _wdisplay="${CFG_XMR_WALLET} (${STATE_XMR_WALLET_SOURCE})"
        _miner_label="XMRig v${CFG_XMRIG_VER} (rx/0 - Monero XMR)"
        _mode_label="threads=${STATE_XMR_THREADS_RESOLVED} | tls=${STATE_XMR_TLS_RESOLVED}"
    else
        _wdisplay="${CFG_WALLET} (${STATE_WALLET_SOURCE})"
        if [ -n "$CFG_NOCK_ADDR" ]; then
            _wdisplay="${CFG_WALLET}+${CFG_NOCK_ADDR} (${STATE_WALLET_SOURCE})"
        fi
        _miner_label="SRBMiner-Multi v${CFG_MINER_VER} (pearlhash - Pearl PRL)"
        _mode_label="$CFG_MODE"
    fi

    _kfd_rw_lbl=""
    if [ "$STATE_DEV_KFD" = "1" ]; then
        if [ "$STATE_KFD_RW" = "1" ]; then _kfd_rw_lbl=" (rw)"; else _kfd_rw_lbl=" (no-rw)"; fi
    fi

    _rule="──────────────────────────────────────────────────────────────────────────"
    printf '\n\033[1;34m%s\033[0m\n' "$_rule" >&2
    printf '  \033[1mAutonomous Hybrid Miner Engine Plan\033[0m (v%s)\n' "$SCRIPT_VERSION" >&2
    printf '\033[1;34m%s\033[0m\n' "$_rule" >&2
    printf '  Topology     : \033[1;36m[%s]\033[0m %s\n' "$STATE_TOPOLOGY_ID" "$STATE_TOPOLOGY_DESC" >&2
    printf '  Engine Aktif : \033[1m%s\033[0m (diminta=%s, cpu-fallback=%s)\n' "$STATE_ACTIVE_ENGINE" "$CFG_ENGINE" "$CFG_AUTO_CPU_FALLBACK" >&2
    printf '  Verdict      : %b\n' "$_verdict" >&2

    if [ -n "$STATE_INCOMPAT_REASONS" ]; then
        printf '  Blocker      :\n' >&2
        printf '%s\n' "$STATE_INCOMPAT_REASONS" | while IFS= read -r _r; do
            printf '    - %s\n' "$_r" >&2
        done
    fi
    if [ -n "$STATE_WARN_NOTES" ]; then
        printf '  Peringatan   :\n' >&2
        printf '%s\n' "$STATE_WARN_NOTES" | while IFS= read -r _w; do
            printf '    ! %s\n' "$_w" >&2
        done
    fi

    printf '\n\033[1m[SISTEM & RUNTIME]\033[0m\n' >&2
    printf '  User / Priv  : %s (uid=%s) | %s | grup: %s\n' "$STATE_USER" "$STATE_UID" "$STATE_SUDO_INFO" "$STATE_USER_GROUPS" >&2
    printf '  OS / Kernel  : %s (id=%s) | %s | kernel %s\n' "$STATE_OS_NAME" "$STATE_OS_ID" "$STATE_ARCH" "$STATE_KERNEL" >&2
    printf '  Env / Init   : %s | PID1=%s\n' "$STATE_ENV_TYPE" "$STATE_INIT_SYS" >&2
    printf '  Uptime/Load  : up %s | load %s\n' "$STATE_UPTIME_STR" "$STATE_LOAD_STR" >&2
    printf '  Libc         : %s%s%s\n' "$STATE_LIBC" "${STATE_LIBC_DETAIL:+ — $STATE_LIBC_DETAIL}" "${STATE_GCOMPAT_NOTE:+ | $STATE_GCOMPAT_NOTE}" >&2
    printf '  Runtime Libs : %s\n' "$STATE_RUNTIME_LIBS" >&2

    printf '\n\033[1m[CPU, RAM & SWAP]\033[0m\n' >&2
    printf '  CPU          : %s (%s vCPU)\n' "$STATE_CPU_MODEL" "$STATE_CPU_CORES" >&2
    printf '  CPU Flags    : %s\n' "$STATE_CPU_FLAGS" >&2
    printf '  RAM          : %s total | %s terpakai (%s%%) | %s bebas\n' \
        "$(fmt_kb "$STATE_MEM_TOTAL_KB")" "$(fmt_kb "$STATE_MEM_USED_KB")" "$STATE_MEM_PCT" "$(fmt_kb "$STATE_MEM_AVAIL_KB")" >&2
    _swap_used=$(( STATE_SWAP_TOTAL_KB - STATE_SWAP_FREE_KB ))
    if [ "$_swap_used" -lt 0 ]; then _swap_used=0; fi
    printf '  Swap         : %s total | %s terpakai | %s bebas\n' \
        "$(fmt_kb "$STATE_SWAP_TOTAL_KB")" "$(fmt_kb "$_swap_used")" "$(fmt_kb "$STATE_SWAP_FREE_KB")" >&2
    if [ -n "$STATE_CGROUP_LIMIT_MB" ]; then
        printf '  Cgroup Mem   : limit %s MiB\n' "$STATE_CGROUP_LIMIT_MB" >&2
    fi

    printf '\n\033[1m[DISK & MOUNT]\033[0m\n' >&2
    if [ -n "$STATE_DISK_REPORT" ]; then
        printf '%s\n' "$STATE_DISK_REPORT" | while IFS= read -r _d; do
            printf '  %s\n' "$_d" >&2
        done
    else
        printf '  (df tidak tersedia)\n' >&2
    fi

    printf '\n\033[1m[GPU & AKSELERATOR]\033[0m\n' >&2
    printf '  Ringkasan    : %s\n' "$STATE_GPU_SUMMARY" >&2
    printf '  DevNodes     : /dev/nvidia*=%s (rw=%s) | /dev/dri/renderD*=%s (rw=%s) | /dev/kfd=%s%s | /dev/dxg=%s\n' \
        "$STATE_DEV_NVIDIA_COUNT" "$STATE_NVIDIA_RW_COUNT" \
        "$STATE_DEV_DRI_RENDER_COUNT" "$STATE_RENDER_RW_COUNT" \
        "$STATE_DEV_KFD" "$_kfd_rw_lbl" "$STATE_DEV_DXG" >&2
    if [ "$STATE_HAS_TB_DEVICE" = "1" ]; then
        printf '  Thunderbolt  : perangkat eksternal terhubung (cek kemungkinan eGPU)\n' >&2
    fi
    if [ -n "$STATE_PCI_GPU_LINES" ]; then
        printf '  PCI Class 03 :\n' >&2
        printf '%s\n' "$STATE_PCI_GPU_LINES" | while IFS= read -r _p; do
            printf '    - %s\n' "$_p" >&2
        done
    fi
    if [ -n "$STATE_LSPCI_LINES" ]; then
        printf '  lspci        :\n' >&2
        printf '%s\n' "$STATE_LSPCI_LINES" | while IFS= read -r _l; do
            printf '    - %s\n' "$_l" >&2
        done
    fi
    if [ -n "$STATE_NVIDIA_DETAIL" ]; then
        printf '  nvidia-smi   :\n' >&2
        printf '%s\n' "$STATE_NVIDIA_DETAIL" | while IFS= read -r _n; do
            printf '    - %s\n' "$_n" >&2
        done
    fi
    if [ -n "$STATE_NVIDIA_MIG_INFO" ]; then
        printf '  NVIDIA MIG   : %s\n' "$STATE_NVIDIA_MIG_INFO" >&2
    fi
    if [ -n "$STATE_NVIDIA_VIRT_MODE" ]; then
        printf '  NVIDIA Virt  : %s\n' "$STATE_NVIDIA_VIRT_MODE" >&2
    fi
    if [ -n "$STATE_ROCM_DETAIL" ]; then
        printf '  rocm-smi     : %s\n' "$STATE_ROCM_DETAIL" >&2
    fi
    if [ -n "$STATE_OPENCL_DETAIL" ]; then
        printf '  OpenCL       : %s\n' "$(printf '%s' "$STATE_OPENCL_DETAIL" | tr '\n' '; ')" >&2
    fi

    printf '\n\033[1m[JARINGAN, TOOLS & RENCANA MINING]\033[0m\n' >&2
    printf '  IP / DNS     : %s | DNS: %s\n' "$STATE_LOCAL_IP" "$STATE_DNS_SERVERS" >&2
    printf '  Tools Ada    : %s\n' "$STATE_TOOLS_AVAIL" >&2
    printf '  Tools Kurang : %s\n' "$STATE_TOOLS_MISS" >&2
    _as_lbl="off"
    if [ "$CFG_AUTOSTART" = "1" ]; then
        _as_lbl="ON (${STATE_AUTOSTART_METHOD})"
    elif [ -n "$STATE_AUTOSTART_NOTE" ]; then
        _as_lbl="off (${STATE_AUTOSTART_NOTE})"
    fi
    printf '  Install Dir  : %s (%s)\n' "$STATE_INSTALL_DIR" "$STATE_INSTALL_SOURCE" >&2
    printf '  State Dir    : %s (run=%s)\n' "$STATE_DATA_DIR" "$STATE_RUNTIME_DIR" >&2
    printf '  Miner        : %s\n' "$_miner_label" >&2
    printf '  Pool         : %s (%s)\n' "$STATE_SELECTED_POOL" "$STATE_POOL_STATUS" >&2
    printf '  Mode/Worker  : %s | worker=%s | watchdog=%s | auto-deps=%s\n' "$_mode_label" "$CFG_WORKER" "$CFG_WATCHDOG" "$CFG_AUTO_DEPS" >&2
    printf '  Autostart    : %s\n' "$_as_lbl" >&2
    printf '  Wallet       : %s\n' "$_wdisplay" >&2
    printf '\033[1;34m%s\033[0m\n' "$_rule" >&2
}

validate_wallet_and_mode() {
    if [ "$STATE_ACTIVE_ENGINE" = "cpu" ]; then
        [ -n "$CFG_XMR_WALLET" ] || die "Alamat wallet XMR kosong."
        case "$CFG_XMR_WALLET" in
            4*|8*) ;;
            *) die "Format alamat wallet Monero (XMR) harus berawalan 4... atau 8...: $CFG_XMR_WALLET" ;;
        esac
        case "$CFG_XMR_WALLET" in
            *[!A-Za-z0-9]*) die "Alamat wallet XMR mengandung karakter tidak valid: $CFG_XMR_WALLET" ;;
        esac
        STATE_FULL_WALLET="$CFG_XMR_WALLET"
        return 0
    fi

    case "$CFG_WALLET" in
        pps:*)  CFG_MODE="pps";  CFG_WALLET="${CFG_WALLET#pps:}" ;;
        solo:*) CFG_MODE="solo"; CFG_WALLET="${CFG_WALLET#solo:}" ;;
    esac

    case "$CFG_MODE" in
        prop|pps|solo) ;;
        *) die "Mode tidak valid: '$CFG_MODE' (pilih: prop, pps, atau solo)." ;;
    esac

    [ -n "$CFG_WALLET" ] || die "Alamat wallet kosong."

    case "$CFG_WALLET" in
        tprl1*|rprl1*) die "Alamat '$CFG_WALLET' adalah jaringan TESTNET. Gunakan alamat mainnet berawalan prl1..." ;;
        0x*|0X*)       die "Alamat 0x... tidak didukung untuk Pearl mainnet. Gunakan alamat native berawalan prl1..." ;;
        prl1*)         ;;
        *)             die "Format alamat wallet harus berawalan prl1...: $CFG_WALLET" ;;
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
    if [ -n "$CFG_NOCK_ADDR" ]; then
        STATE_FULL_WALLET="${STATE_FULL_WALLET}+${CFG_NOCK_ADDR}"
    fi
    case "$CFG_MODE" in
        pps)  STATE_FULL_WALLET="pps:${STATE_FULL_WALLET}" ;;
        solo) STATE_FULL_WALLET="solo:${STATE_FULL_WALLET}" ;;
    esac
}

# [4] Provisioning Engine
pkg_install_minimal_deps() {
    if [ "$CFG_AUTO_DEPS" != "1" ]; then return 0; fi
    _need=""
    if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then _need="${_need} curl"; fi
    if ! command -v tar >/dev/null 2>&1; then _need="${_need} tar"; fi
    if ! command -v gzip >/dev/null 2>&1; then _need="${_need} gzip"; fi
    if [ "$STATE_ACTIVE_ENGINE" = "gpu" ]; then
        if ! command -v lspci >/dev/null 2>&1; then _need="${_need} pciutils"; fi
        if [ "$STATE_HAS_AMD_PCI" = "1" ] && ! command -v clinfo >/dev/null 2>&1; then
            _need="${_need} clinfo"
        fi
    fi
    if [ -z "$_need" ]; then return 0; fi

    log_info "Memasang utilitas dasar:${_need} (${STATE_PKG_MGR})..."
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
    _expected_sha="${2:-}"
    [ -s "$_arch_file" ] || return 1

    if command -v file >/dev/null 2>&1; then
        _ftype="$(file -b "$_arch_file" 2>/dev/null || true)"
        case "$_ftype" in
            *HTML*|*ASCII*|*UTF-8*)
                log_err "File terunduh bukan arsip gzip melainkan teks/HTML: $_ftype"
                return 1 ;;
        esac
    else
        _head="$(head -c 256 "$_arch_file" 2>/dev/null || true)"
        if printf '%s' "$_head" | grep -qiE '<!doctype|<html|404 not found'; then
            log_err "File terunduh berisi HTML/error, bukan arsip tar.gz."
            return 1
        fi
    fi

    if [ -n "$_expected_sha" ]; then
        command -v sha256sum >/dev/null 2>&1 || die "sha256sum tidak tersedia untuk verifikasi SHA-256."
        _actual="$(sha256sum "$_arch_file" | awk '{print $1}')"
        if [ "$_actual" != "$_expected_sha" ]; then
            die "Checksum SHA-256 tidak cocok! Diharapkan: $_expected_sha | Aktual: $_actual"
        fi
        log_ok "Checksum SHA-256 cocok."
    fi

    if ! tar -tzf "$_arch_file" >/dev/null 2>&1; then
        log_err "Arsip '$_arch_file' gagal diverifikasi dengan tar -tzf."
        return 1
    fi
    return 0
}

miner_provision_binary() {
    mkdir -p "$STATE_RUNTIME_DIR" "$STATE_DATA_DIR" "$STATE_INSTALL_DIR" || die "Gagal membuat direktori: $STATE_INSTALL_DIR"
    if [ "$STATE_UNPRIVILEGED" = "1" ]; then
        chmod 700 "$STATE_RUNTIME_DIR" "$STATE_DATA_DIR" 2>/dev/null || true
    fi
    dir_probe_exec_write "$STATE_INSTALL_DIR" || die "Direktori '$STATE_INSTALL_DIR' tidak bisa ditulis atau di-mount noexec."

    _mb="$(dir_avail_mb "$STATE_INSTALL_DIR")"
    if [ "$STATE_ACTIVE_ENGINE" = "cpu" ]; then
        [ "$_mb" -ge 50 ] || die "Ruang disk di '$STATE_INSTALL_DIR' kurang (${_mb} MiB, butuh >=50 MiB)."
        if [ -x "$STATE_XMRIG_BIN" ]; then
            log_ok "Binary XMRig sudah tersedia: $STATE_XMRIG_BIN"
            return 0
        fi
        if [ -s "$STATE_XMRIG_ARCHIVE" ] && archive_verify_tgz "$STATE_XMRIG_ARCHIVE" "$CFG_XMRIG_SHA256"; then
            log_info "Menggunakan arsip lokal XMRig yang valid: $STATE_XMRIG_ARCHIVE"
        else
            rm -f "$STATE_XMRIG_ARCHIVE" 2>/dev/null || true
            log_info "Mengunduh XMRig v${CFG_XMRIG_VER}: $STATE_XMRIG_URL_RESOLVED"
            net_download "$STATE_XMRIG_URL_RESOLVED" "$STATE_XMRIG_ARCHIVE" || die "Gagal mengunduh arsip XMRig dari $STATE_XMRIG_URL_RESOLVED"
            if ! archive_verify_tgz "$STATE_XMRIG_ARCHIVE" "$CFG_XMRIG_SHA256"; then
                rm -f "$STATE_XMRIG_ARCHIVE" 2>/dev/null || true
                die "Unduhan XMRig gagal verifikasi arsip tar.gz."
            fi
        fi
        log_info "Mengekstrak arsip XMRig ke $STATE_INSTALL_DIR ..."
        tar -xzf "$STATE_XMRIG_ARCHIVE" -C "$STATE_INSTALL_DIR" || die "Gagal mengekstrak $STATE_XMRIG_ARCHIVE"
        if [ ! -f "$STATE_XMRIG_BIN" ]; then
            _found="$(find "$STATE_INSTALL_DIR" -maxdepth 3 -name 'xmrig' -type f 2>/dev/null | head -n 1 || true)"
            [ -n "$_found" ] || die "Binary xmrig tidak ditemukan di $STATE_INSTALL_DIR."
            STATE_XMRIG_BIN="$_found"
            STATE_XMRIG_DIR="$(dirname "$_found")"
        fi
        chmod +x "$STATE_XMRIG_BIN"
        log_ok "XMRig siap: $STATE_XMRIG_BIN"
        return 0
    fi

    [ "$_mb" -ge 150 ] || die "Ruang disk di '$STATE_INSTALL_DIR' kurang (${_mb} MiB, butuh >=150 MiB)."

    if [ -x "$STATE_MINER_BIN" ]; then
        log_ok "Binary SRBMiner-MULTI sudah tersedia: $STATE_MINER_BIN"
        return 0
    fi

    if [ -s "$STATE_MINER_ARCHIVE" ] && archive_verify_tgz "$STATE_MINER_ARCHIVE" "$CFG_MINER_SHA256"; then
        log_info "Menggunakan arsip lokal yang valid: $STATE_MINER_ARCHIVE"
    else
        rm -f "$STATE_MINER_ARCHIVE" 2>/dev/null || true
        log_info "Mengunduh SRBMiner-Multi v${CFG_MINER_VER}: $STATE_MINER_URL_RESOLVED"
        net_download "$STATE_MINER_URL_RESOLVED" "$STATE_MINER_ARCHIVE" || die "Gagal mengunduh arsip dari $STATE_MINER_URL_RESOLVED"
        if ! archive_verify_tgz "$STATE_MINER_ARCHIVE" "$CFG_MINER_SHA256"; then
            rm -f "$STATE_MINER_ARCHIVE" 2>/dev/null || true
            die "Unduhan gagal verifikasi arsip tar.gz."
        fi
    fi

    log_info "Mengekstrak arsip ke $STATE_INSTALL_DIR ..."
    tar -xzf "$STATE_MINER_ARCHIVE" -C "$STATE_INSTALL_DIR" || die "Gagal mengekstrak $STATE_MINER_ARCHIVE"

    if [ ! -f "$STATE_MINER_BIN" ]; then
        _found="$(find "$STATE_INSTALL_DIR" -maxdepth 3 -name 'SRBMiner-MULTI' -type f 2>/dev/null | head -n 1 || true)"
        [ -n "$_found" ] || die "Binary SRBMiner-MULTI tidak ditemukan di $STATE_INSTALL_DIR."
        STATE_MINER_BIN="$_found"
        STATE_MINER_DIR="$(dirname "$_found")"
    fi
    chmod +x "$STATE_MINER_BIN"
    log_ok "SRBMiner-MULTI siap: $STATE_MINER_BIN"
}

cpu_optimize_hugepages() {
    STATE_HUGEPAGES_PERSIST="0"
    if [ "$STATE_ACTIVE_ENGINE" != "cpu" ]; then return 0; fi
    if [ "$CFG_XMR_HUGEPAGES" = "0" ]; then return 0; fi
    if [ "$STATE_UNPRIVILEGED" != "0" ]; then return 0; fi
    if [ "$STATE_MEM_AVAIL_MB" -gt 0 ] && [ "$STATE_MEM_AVAIL_MB" -lt 2600 ]; then return 0; fi

    if command -v sysctl >/dev/null 2>&1; then
        _cur_hp="$(sysctl -n vm.nr_hugepages 2>/dev/null || printf '0')"
        if is_uint "$_cur_hp" && [ "$_cur_hp" -lt 1168 ]; then
            log_info "Mengaktifkan vm.nr_hugepages=1280 untuk performa RandomX..."
            sysctl -w vm.nr_hugepages=1280 >/dev/null 2>&1 || log_warn "Gagal mengatur vm.nr_hugepages (diabaikan)."
        fi
    fi

    if [ "$CFG_AUTOSTART" = "1" ] && [ -d /etc/sysctl.d ] && [ -w /etc/sysctl.d ]; then
        if printf 'vm.nr_hugepages = 1280\n' > /etc/sysctl.d/99-srbminer-hugepages.conf 2>/dev/null; then
            STATE_HUGEPAGES_PERSIST="1"
        fi
    fi
}

miner_probe_devices() {
    mkdir -p "$STATE_RUNTIME_DIR" 2>/dev/null || true
    _probe_out="${STATE_RUNTIME_DIR}/srb_probe_$$.log"
    register_cleanup "$_probe_out"

    if [ "$STATE_ACTIVE_ENGINE" = "cpu" ]; then
        log_info "Memvalidasi binary XMRig (--version)..."
        _rc=0
        "$STATE_XMRIG_BIN" --version > "$_probe_out" 2>&1 || _rc=$?
        if [ "$_rc" -ge 128 ] || [ "$_rc" -ne 0 ]; then
            cat "$_probe_out" >&2 2>/dev/null || true
            die "XMRig gagal dieksekusi (exit=$_rc)."
        fi
        log_ok "Probe XMRig lolos:"
        sed 's/^/  | /' "$_probe_out" >&2 | head -n 6
        return 0
    fi

    log_info "Memvalidasi binary & GPU dengan --list-devices..."
    _rc=0
    (cd "$STATE_MINER_DIR" && "$STATE_MINER_BIN" --list-devices > "$_probe_out" 2>&1) || _rc=$?

    if [ "$_rc" -ge 128 ]; then
        cat "$_probe_out" >&2 2>/dev/null || true
        die "SRBMiner-MULTI crash dengan sinyal (exit=$_rc)."
    fi

    if grep -qiE 'Bus error|Segmentation fault|Exec format error|not found' "$_probe_out" 2>/dev/null; then
        cat "$_probe_out" >&2 2>/dev/null || true
        die "Binary gagal dieksekusi saat probe perangkat."
    fi

    _gpu_hits="$(grep -ciE 'GPU[[:space:]]*[0-9]|GeForce|RTX|GTX|Tesla|Quadro|Radeon|AMD|NVIDIA|Arc|Device[[:space:]]*#' "$_probe_out" 2>/dev/null || true)"
    if ! is_uint "$_gpu_hits"; then _gpu_hits="0"; fi
    STATE_DEVICE_PROBE_COUNT="$_gpu_hits"

    if grep -qiE 'no gpu|0 gpu|no devices|no opencl platforms|cuda driver version is insufficient' "$_probe_out" 2>/dev/null || [ "$_gpu_hits" -eq 0 ]; then
        cat "$_probe_out" >&2 2>/dev/null || true
        if [ "$CFG_ENGINE" = "auto" ] && [ "$CFG_AUTO_CPU_FALLBACK" = "1" ] && [ "$STATE_CPU_COMPATIBLE" = "1" ]; then
            log_warn "Tidak ada GPU yang didukung oleh SRBMiner-MULTI; otomatis fallback ke mode CPU (XMR)..."
            STATE_ACTIVE_ENGINE="cpu"
            STATE_FALLBACK_REASON="SRBMiner-MULTI --list-devices tidak menemukan GPU kompatibel"
            STATE_TOPOLOGY_ID="T6"
            STATE_TOPOLOGY_DESC="Auto-Fallback CPU Mode (Monero XMR / RandomX)"
            validate_wallet_and_mode
            auto_decide_pool
            miner_provision_binary
            cpu_optimize_hugepages
            miner_probe_devices
            return 0
        fi
        die "Tidak ada GPU yang didukung terdeteksi oleh SRBMiner-MULTI."
    fi

    log_ok "Probe GPU lolos (${_gpu_hits} baris cocok):"
    sed 's/^/  | /' "$_probe_out" >&2 | head -n 20
}

# [5] Process Hygiene, Runner, Watchdog & Boot Autostart
proc_is_pid_alive() {
    _chk_pid="$1"
    is_uint "$_chk_pid" || return 1
    [ "$_chk_pid" -gt 0 ] || return 1
    if [ -r "/proc/${_chk_pid}/status" ]; then
        if grep -Eq '^State:[[:space:]]+Z' "/proc/${_chk_pid}/status" 2>/dev/null; then
            return 1
        fi
        return 0
    fi
    if [ -d "/proc/${_chk_pid}" ]; then return 0; fi
    if kill -0 "$_chk_pid" 2>/dev/null; then return 0; fi
    return 1
}

proc_pid_owner_uid() {
    _opid="$1"
    if [ -r "/proc/${_opid}/status" ]; then
        awk '/^Uid:/ {print $2; exit}' "/proc/${_opid}/status" 2>/dev/null || true
    fi
}

proc_pid_matches_worker() {
    _mpid="$1"
    _mrole="$2" # miner | watchdog
    _mwk="$3"
    proc_is_pid_alive "$_mpid" || return 1
    if [ ! -r "/proc/${_mpid}/cmdline" ]; then
        return 0
    fi
    _mcmd="$(tr '\000' ' ' < "/proc/${_mpid}/cmdline" 2>/dev/null || true) "
    case "$_mrole" in
        miner)
            case "$_mcmd" in
                *"SRBMiner-MULTI"*" --worker ${_mwk} "*|*"xmrig"*" -p ${_mwk} "*|*"run_${_mwk}.sh"*|*"boot_${_mwk}.sh --exec"*) return 0 ;;
                *) return 1 ;;
            esac
            ;;
        watchdog)
            case "$_mcmd" in
                *"srbminer_wd_${_mwk}.sh"*) return 0 ;;
                *) return 1 ;;
            esac
            ;;
    esac
    return 1
}

proc_read_alive_pid() {
    _pf="$1"
    _role="${2:-}"
    _wk="${3:-}"
    if [ -n "$_pf" ] && [ -f "$_pf" ]; then
        _pid="$(cat "$_pf" 2>/dev/null || true)"
        if proc_is_pid_alive "$_pid"; then
            if [ -n "$_role" ] && [ -n "$_wk" ]; then
                proc_pid_matches_worker "$_pid" "$_role" "$_wk" || return 1
            fi
            printf '%s\n' "$_pid"
            return 0
        fi
    fi
    return 1
}

proc_terminate_pids() {
    _pids="$1"
    if [ -z "$_pids" ]; then return 0; fi
    _uniq=""
    for _tp in $_pids; do
        if ! is_uint "$_tp"; then continue; fi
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
    if [ -z "$_uniq" ]; then return 0; fi

    for _tp in $_uniq; do kill "$_tp" 2>/dev/null || true; done
    _i=0
    while [ "$_i" -lt 10 ]; do
        _alive=""
        for _tp in $_uniq; do
            if proc_is_pid_alive "$_tp"; then _alive="$_alive $_tp"; fi
        done
        if [ -z "$_alive" ]; then return 0; fi
        sleep_brief
        _i=$((_i + 1))
    done

    for _tp in ${_alive:-}; do kill -9 "$_tp" 2>/dev/null || true; done
    sleep_brief
    for _tp in $_uniq; do
        if proc_is_pid_alive "$_tp"; then return 1; fi
    done
    return 0
}

proc_match_miner_pids() {
    _wk="$1"
    for _pd in /proc/[0-9]*; do
        if [ ! -s "${_pd}/cmdline" ]; then continue; fi
        _cpid="${_pd#/proc/}"
        if [ "$_cpid" = "$$" ]; then continue; fi
        if [ "$STATE_UNPRIVILEGED" = "1" ] && [ ! -O "$_pd" ]; then continue; fi
        _cmd="$(tr '\000' ' ' < "${_pd}/cmdline" 2>/dev/null || true) "
        case "$_cmd" in
            *"SRBMiner-MULTI"*" --worker ${_wk} "*|*"xmrig"*" -p ${_wk} "*)
                if proc_is_pid_alive "$_cpid"; then printf '%s\n' "$_cpid"; fi ;;
        esac
    done
}

proc_match_watchdog_pids() {
    _wds="$1"
    for _pd in /proc/[0-9]*; do
        if [ ! -s "${_pd}/cmdline" ]; then continue; fi
        _cpid="${_pd#/proc/}"
        if [ "$_cpid" = "$$" ]; then continue; fi
        if [ "$STATE_UNPRIVILEGED" = "1" ] && [ ! -O "$_pd" ]; then continue; fi
        _cmd="$(tr '\000' ' ' < "${_pd}/cmdline" 2>/dev/null || true)"
        case "$_cmd" in
            *"$_wds"*)
                if proc_is_pid_alive "$_cpid"; then printf '%s\n' "$_cpid"; fi ;;
        esac
    done
}

proc_stop_services_for_worker() {
    _swk="$1"
    _unit="srbminer-${_swk}.service"
    if [ "$STATE_UNPRIVILEGED" = "0" ] && systemd_is_active_pid1; then
        if [ -f "/etc/systemd/system/${_unit}" ] || systemctl is-active "$_unit" >/dev/null 2>&1; then
            if systemctl is-active "$_unit" >/dev/null 2>&1; then
                log_info "Menghentikan service systemd ${_unit}..."
                systemctl stop "$_unit" >/dev/null 2>&1 || true
            fi
        fi
    fi
    if systemd_user_available; then
        _ufile="${XDG_CONFIG_HOME:-${HOME:-/tmp}/.config}/systemd/user/${_unit}"
        if [ -f "$_ufile" ] && systemctl --user is-active "$_unit" >/dev/null 2>&1; then
            log_info "Menghentikan service systemd --user ${_unit}..."
            systemctl --user stop "$_unit" >/dev/null 2>&1 || true
        fi
    fi
    if [ "$STATE_UNPRIVILEGED" = "0" ] && [ -x "/etc/init.d/srbminer-${_swk}" ] && command -v rc-service >/dev/null 2>&1; then
        log_info "Menghentikan service OpenRC srbminer-${_swk}..."
        rc-service "srbminer-${_swk}" stop >/dev/null 2>&1 || true
    fi
}

proc_stop_worker() {
    _rc=0
    proc_stop_services_for_worker "$STATE_WORKER_SAFE"

    _w_targets=""
    _m_targets=""
    _home_state=""
    if [ -n "${HOME:-}" ] && [ "$HOME" != "/" ]; then _home_state="${HOME%/}/.local/state/srbminer"; fi
    _seen_d=""
    for _rdir in "$STATE_DATA_DIR" "$STATE_RUNTIME_DIR" /var/lib/srbminer /run/srbminer /tmp "$_home_state" /tmp/miner_rt_*; do
        [ -n "$_rdir" ] && [ -d "$_rdir" ] || continue
        case " $_seen_d " in *" $_rdir "*) continue ;; esac
        _seen_d="$_seen_d $_rdir"
        _wp="$(proc_read_alive_pid "${_rdir}/srbminer_wd_${STATE_WORKER_SAFE}.pid" watchdog "$STATE_WORKER_SAFE" || true)"
        if [ -n "$_wp" ]; then _w_targets="$_w_targets $_wp"; fi
        _mp="$(proc_read_alive_pid "${_rdir}/srbminer_${STATE_WORKER_SAFE}.pid" miner "$STATE_WORKER_SAFE" || true)"
        if [ -n "$_mp" ]; then _m_targets="$_m_targets $_mp"; fi
    done

    _ws="$(proc_match_watchdog_pids "srbminer_wd_${STATE_WORKER_SAFE}.sh" | tr '\n' ' ' || true)"
    if [ -n "$_ws" ]; then _w_targets="$_w_targets $_ws"; fi
    if [ -n "$_w_targets" ]; then
        log_info "Menghentikan watchdog untuk worker '${STATE_WORKER_SAFE}'..."
        proc_terminate_pids "$_w_targets" || _rc=1
    fi

    _ms="$(proc_match_miner_pids "$STATE_WORKER_SAFE" | tr '\n' ' ' || true)"
    if [ -n "$_ms" ]; then _m_targets="$_m_targets $_ms"; fi
    if [ -n "$_m_targets" ]; then
        log_info "Menghentikan miner untuk worker '${STATE_WORKER_SAFE}'..."
        proc_terminate_pids "$_m_targets" || _rc=1
    fi

    _seen_d=""
    for _rdir in "$STATE_DATA_DIR" "$STATE_RUNTIME_DIR" /var/lib/srbminer /run/srbminer /tmp "$_home_state" /tmp/miner_rt_*; do
        [ -n "$_rdir" ] && [ -d "$_rdir" ] || continue
        case " $_seen_d " in *" $_rdir "*) continue ;; esac
        _seen_d="$_seen_d $_rdir"
        rm -f "${_rdir}/srbminer_wd_${STATE_WORKER_SAFE}.pid" "${_rdir}/srbminer_${STATE_WORKER_SAFE}.pid" 2>/dev/null || true
    done
    return "$_rc"
}

miner_write_runner() {
    log_info "Membuat runner script (${STATE_ACTIVE_ENGINE}): $STATE_RUNNER_SCRIPT"
    _q_pool="$(sh_quote "$STATE_SELECTED_POOL")"
    _q_wallet="$(sh_quote "$STATE_FULL_WALLET")"
    _q_worker="$(sh_quote "$STATE_WORKER_SAFE")"
    if [ "$STATE_ACTIVE_ENGINE" = "cpu" ]; then
        _q_dir="$(sh_quote "$STATE_XMRIG_DIR")"
        _q_bin="$(sh_quote "$STATE_XMRIG_BIN")"
        _tls_flag=""
        if [ "$STATE_XMR_TLS_RESOLVED" = "1" ]; then _tls_flag="  --tls \\"; fi
        if [ "$CFG_XMR_THREADS" -gt 0 ]; then
            _thr_flag="  --threads=${CFG_XMR_THREADS} \\"
        else
            _thr_flag="  --cpu-max-threads-hint=${CFG_XMR_MAX_HINT} \\"
        fi
        cat << RUNNER > "$STATE_RUNNER_SCRIPT"
#!/bin/sh
cd ${_q_dir} || exit 1
exec ${_q_bin} \\
  -o ${_q_pool} \\
  -u ${_q_wallet} \\
  -p ${_q_worker} \\
  -a rx/0 \\
  --donate-level=${CFG_XMR_DONATE} \\
RUNNER
        if [ -n "$_tls_flag" ]; then printf '%s\n' "$_tls_flag" >> "$STATE_RUNNER_SCRIPT"; fi
        printf '%s\n' "$_thr_flag" >> "$STATE_RUNNER_SCRIPT"
        printf '  --no-color\n' >> "$STATE_RUNNER_SCRIPT"
    else
        _q_dir="$(sh_quote "$STATE_MINER_DIR")"
        _q_bin="$(sh_quote "$STATE_MINER_BIN")"
        cat << RUNNER > "$STATE_RUNNER_SCRIPT"
#!/bin/sh
cd ${_q_dir} || exit 1
exec ${_q_bin} \\
  --algorithm pearlhash \\
  --pool ${_q_pool} \\
  --wallet ${_q_wallet} \\
  --worker ${_q_worker}
RUNNER
    fi
    chmod +x "$STATE_RUNNER_SCRIPT"
}

watchdog_write_script() {
    mkdir -p "$STATE_DATA_DIR" 2>/dev/null || true
    _q_pid="$(sh_quote "$CFG_PID_FILE")"
    _q_wd_pid="$(sh_quote "$STATE_WATCHDOG_PID_FILE")"
    _q_runner="$(sh_quote "$STATE_RUNNER_SCRIPT")"
    _q_log="$(sh_quote "$CFG_LOG_FILE")"
    _q_err="$(sh_quote "$CFG_ERR_LOG")"
    _q_rt="$(sh_quote "$STATE_RUNTIME_DIR")"
    _q_data="$(sh_quote "$STATE_DATA_DIR")"
    _q_wk="$(sh_quote "$STATE_WORKER_SAFE")"

    cat << WDSCRIPT > "$STATE_WATCHDOG_SCRIPT"
#!/bin/sh
PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin\${PATH:+:\$PATH}"
export PATH
_wd_pid_file=${_q_wd_pid}
trap 'rm -f "\$_wd_pid_file" 2>/dev/null || true; exit 0' INT TERM

wd_miner_alive() {
    _p="\$1"
    [ -n "\$_p" ] || return 1
    case "\$_p" in ''|*[!0-9]*) return 1 ;; esac
    [ "\$_p" -gt 0 ] || return 1
    kill -0 "\$_p" 2>/dev/null || return 1
    if [ -r "/proc/\$_p/status" ]; then
        grep -Eq '^State:[[:space:]]+Z' "/proc/\$_p/status" 2>/dev/null && return 1
    fi
    if [ -r "/proc/\$_p/cmdline" ]; then
        _c="\$(tr '\000' ' ' < "/proc/\$_p/cmdline" 2>/dev/null || true) "
        case "\$_c" in
            *"SRBMiner-MULTI"*" --worker "${_q_wk}" "*|*"xmrig"*" -p "${_q_wk}" "*|*"run_"${_q_wk}".sh"*|*"boot_"${_q_wk}".sh --exec"*) return 0 ;;
            *) return 1 ;;
        esac
    fi
    return 0
}

mkdir -p ${_q_rt} ${_q_data} "\$(dirname ${_q_log})" "\$(dirname ${_q_err})" 2>/dev/null || true
_crash_cnt=0
_win_start="\$(date +%s 2>/dev/null || echo 0)"

while :; do
    sleep 5
    _mpid=""
    if [ -f ${_q_pid} ]; then
        _mpid="\$(cat ${_q_pid} 2>/dev/null || true)"
    fi
    if ! wd_miner_alive "\$_mpid"; then
        _now="\$(date +%s 2>/dev/null || echo 0)"
        if [ "\$_now" -gt 0 ] 2>/dev/null && [ "\$_win_start" -gt 0 ] 2>/dev/null; then
            if [ \$(( _now - _win_start )) -gt 60 ]; then
                _win_start="\$_now"
                _crash_cnt=0
            fi
        fi
        _crash_cnt=\$(( _crash_cnt + 1 ))
        if [ "\$_crash_cnt" -gt 5 ]; then
            printf '[%s] [WATCHDOG] [ERR] Circuit breaker aktif (>5 restart/60s); berhenti.\\n' "\$(date -u '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || echo now)" >> ${_q_err}
            rm -f ${_q_wd_pid} 2>/dev/null || true
            exit 1
        fi
        printf '[%s] [WATCHDOG] Miner (PID %s) mati; restart #%s...\\n' "\$(date -u '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || echo now)" "\${_mpid:-none}" "\$_crash_cnt" >> ${_q_err}
        nohup /bin/sh ${_q_runner} </dev/null >> ${_q_log} 2>&1 &
        printf '%s\\n' "\$!" > ${_q_pid}
    fi
done
WDSCRIPT
    chmod +x "$STATE_WATCHDOG_SCRIPT"
}

boot_write_script() {
    _q_rt="$(sh_quote "$STATE_RUNTIME_DIR")"
    _q_data="$(sh_quote "$STATE_DATA_DIR")"
    _q_pid="$(sh_quote "$CFG_PID_FILE")"
    _q_wd_pid="$(sh_quote "$STATE_WATCHDOG_PID_FILE")"
    _q_runner="$(sh_quote "$STATE_RUNNER_SCRIPT")"
    _q_wd="$(sh_quote "$STATE_WATCHDOG_SCRIPT")"
    _q_log="$(sh_quote "$CFG_LOG_FILE")"
    _q_err="$(sh_quote "$CFG_ERR_LOG")"
    _q_wk="$(sh_quote "$STATE_WORKER_SAFE")"
    _sysctl_bin="$(command -v sysctl 2>/dev/null || printf 'sysctl')"
    _q_sysctl="$(sh_quote "$_sysctl_bin")"
    _do_hp="0"
    if [ "$STATE_ACTIVE_ENGINE" = "cpu" ] && [ "$CFG_XMR_HUGEPAGES" != "0" ] && [ "$STATE_UNPRIVILEGED" = "0" ]; then
        if [ "$STATE_MEM_AVAIL_MB" -eq 0 ] || [ "$STATE_MEM_AVAIL_MB" -ge 2600 ]; then _do_hp="1"; fi
    fi

    cat << BOOTSCRIPT > "$STATE_BOOT_SCRIPT"
#!/bin/sh
PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin\${PATH:+:\$PATH}"
export PATH
_mode="\${1:-}"

mkdir -p ${_q_rt} ${_q_data} "\$(dirname ${_q_log})" "\$(dirname ${_q_err})" 2>/dev/null || true
if [ "\$(id -u 2>/dev/null || printf '0')" != "0" ]; then
    chmod 700 ${_q_rt} ${_q_data} 2>/dev/null || true
fi

pid_matches() {
    _p="\$1"; _role="\$2"
    [ -n "\$_p" ] || return 1
    case "\$_p" in ''|*[!0-9]*) return 1 ;; esac
    [ "\$_p" -gt 0 ] || return 1
    kill -0 "\$_p" 2>/dev/null || return 1
    if [ -r "/proc/\$_p/status" ]; then
        grep -Eq '^State:[[:space:]]+Z' "/proc/\$_p/status" 2>/dev/null && return 1
    fi
    if [ -r "/proc/\$_p/cmdline" ]; then
        _c="\$(tr '\000' ' ' < "/proc/\$_p/cmdline" 2>/dev/null || true) "
        if [ "\$_role" = "miner" ]; then
            case "\$_c" in
                *"SRBMiner-MULTI"*" --worker "${_q_wk}" "*|*"xmrig"*" -p "${_q_wk}" "*|*"run_"${_q_wk}".sh"*|*"boot_"${_q_wk}".sh --exec"*) return 0 ;;
                *) return 1 ;;
            esac
        else
            case "\$_c" in
                *"srbminer_wd_"${_q_wk}".sh"*) return 0 ;;
                *) return 1 ;;
            esac
        fi
    fi
    return 0
}

wait_gpu_nodes() {
    [ "${STATE_ACTIVE_ENGINE}" = "gpu" ] || return 0
    _g=0
    while [ "\$_g" -lt 15 ]; do
        for _dv in /dev/nvidia[0-9]* /dev/dri/renderD*; do
            [ -c "\$_dv" ] && return 0
        done
        sleep 2
        _g=\$((_g + 1))
    done
}

apply_hp() {
    [ "${_do_hp}" = "1" ] || return 0
    command -v ${_q_sysctl} >/dev/null 2>&1 || return 0
    _hp="\$(${_q_sysctl} -n vm.nr_hugepages 2>/dev/null || echo 0)"
    case "\$_hp" in ''|*[!0-9]*) _hp=0 ;; esac
    if [ "\$_hp" -lt 1168 ]; then
        ${_q_sysctl} -w vm.nr_hugepages=1280 >/dev/null 2>&1 || true
    fi
}

if [ "\$_mode" = "--exec" ]; then
    apply_hp
    wait_gpu_nodes
    exec /bin/sh ${_q_runner} >> ${_q_log} 2>&1
fi

if [ "\$_mode" = "--wait-boot" ]; then
    _i=0
    while [ "\$_i" -lt 30 ]; do
        if [ -r /proc/net/route ] && awk 'NR>1 && \$2=="00000000" {f=1} END{exit(f?0:1)}' /proc/net/route 2>/dev/null; then
            break
        fi
        if [ -r /proc/net/ipv6_route ] && awk '\$1=="00000000000000000000000000000000" && \$2=="00" {f=1} END{exit(f?0:1)}' /proc/net/ipv6_route 2>/dev/null; then
            break
        fi
        sleep 2
        _i=\$((_i + 1))
    done
    wait_gpu_nodes
fi

apply_hp

_cur_m=""
[ -f ${_q_pid} ] && _cur_m="\$(cat ${_q_pid} 2>/dev/null || true)"
if ! pid_matches "\$_cur_m" miner; then
    nohup /bin/sh ${_q_runner} </dev/null >> ${_q_log} 2>&1 &
    printf '%s\\n' "\$!" > ${_q_pid}
fi

if [ "${CFG_WATCHDOG}" = "1" ] && [ -x ${_q_wd} ]; then
    _cur_w=""
    [ -f ${_q_wd_pid} ] && _cur_w="\$(cat ${_q_wd_pid} 2>/dev/null || true)"
    if ! pid_matches "\$_cur_w" watchdog; then
        nohup /bin/sh ${_q_wd} </dev/null >/dev/null 2>&1 &
        printf '%s\\n' "\$!" > ${_q_wd_pid}
    fi
fi
BOOTSCRIPT
    chmod +x "$STATE_BOOT_SCRIPT"
}

autostart_remove_rclocal_block() {
    _rcf="$1"
    _wk="$2"
    [ -f "$_rcf" ] || return 0
    grep -q "^# BEGIN setup-miner:${_wk}$" "$_rcf" 2>/dev/null || return 0
    _tmpf="${_rcf}.tmp.$$"
    awk -v b="# BEGIN setup-miner:${_wk}" -v e="# END setup-miner:${_wk}" '
        $0 == b { skip=1; next }
        $0 == e { skip=0; next }
        !skip { print }
    ' "$_rcf" > "$_tmpf" 2>/dev/null || { rm -f "$_tmpf" 2>/dev/null || true; return 1; }
    chmod --reference="$_rcf" "$_tmpf" 2>/dev/null || chmod 755 "$_tmpf" 2>/dev/null || true
    mv "$_tmpf" "$_rcf" 2>/dev/null || { rm -f "$_tmpf" 2>/dev/null || true; return 1; }
}

autostart_upsert_rclocal_block() {
    _rcf="$1"
    _wk="$2"
    _q_boot="$(sh_quote "$3")"
    _begin="# BEGIN setup-miner:${_wk}"
    _end="# END setup-miner:${_wk}"
    _line="/bin/sh ${_q_boot} --wait-boot >/dev/null 2>&1 &"

    if [ ! -f "$_rcf" ]; then
        mkdir -p "$(dirname "$_rcf")" 2>/dev/null || return 1
        printf '#!/bin/sh\n%s\n%s\n%s\nexit 0\n' "$_begin" "$_line" "$_end" > "$_rcf" || return 1
        chmod 755 "$_rcf" || return 1
        return 0
    fi

    autostart_remove_rclocal_block "$_rcf" "$_wk" || return 1
    _tmpf="${_rcf}.tmp.$$"
    if grep -qE '^[[:space:]]*exit[[:space:]]+0[[:space:]]*$' "$_rcf" 2>/dev/null; then
        awk -v b="$_begin" -v l="$_line" -v e="$_end" '
            !done && /^[[:space:]]*exit[[:space:]]+0[[:space:]]*$/ {
                print b; print l; print e; done=1
            }
            { print }
        ' "$_rcf" > "$_tmpf" || { rm -f "$_tmpf" 2>/dev/null || true; return 1; }
    else
        cat "$_rcf" > "$_tmpf" || { rm -f "$_tmpf" 2>/dev/null || true; return 1; }
        printf '%s\n%s\n%s\n' "$_begin" "$_line" "$_end" >> "$_tmpf" || { rm -f "$_tmpf" 2>/dev/null || true; return 1; }
    fi
    chmod 755 "$_tmpf" 2>/dev/null || true
    mv "$_tmpf" "$_rcf" || { rm -f "$_tmpf" 2>/dev/null || true; return 1; }
}

autostart_remove_cron_entry() {
    _wk="$1"
    command -v crontab >/dev/null 2>&1 || return 0
    _tag="# setup-miner:${_wk}"
    _cur="$(crontab -l 2>/dev/null || true)"
    [ -n "$_cur" ] || return 0
    printf '%s\n' "$_cur" | grep -qF "$_tag" || return 0
    _new="$(printf '%s\n' "$_cur" | grep -vF "$_tag" || true)"
    if [ -n "$_new" ]; then
        printf '%s\n' "$_new" | crontab - 2>/dev/null || return 1
    else
        crontab -r 2>/dev/null || true
    fi
}

autostart_upsert_cron_entry() {
    _wk="$1"
    _q_boot="$(sh_quote "$2")"
    command -v crontab >/dev/null 2>&1 || return 1
    _tag="# setup-miner:${_wk}"
    _cur="$(crontab -l 2>/dev/null || true)"
    _kept="$(printf '%s\n' "$_cur" | grep -vF "$_tag" || true)"
    if [ -n "$_kept" ]; then
        printf '%s\n@reboot /bin/sh %s --wait-boot >/dev/null 2>&1 %s\n' "$_kept" "$_q_boot" "$_tag" | crontab - || return 1
    else
        printf '@reboot /bin/sh %s --wait-boot >/dev/null 2>&1 %s\n' "$_q_boot" "$_tag" | crontab - || return 1
    fi
}

autostart_remove_worker() {
    _wk="$1"
    _unit="srbminer-${_wk}.service"

    if [ "$STATE_UNPRIVILEGED" = "0" ] && [ -f "/etc/systemd/system/${_unit}" ]; then
        if command -v systemctl >/dev/null 2>&1; then
            systemctl disable "$_unit" >/dev/null 2>&1 || true
            rm -f "/etc/systemd/system/${_unit}" 2>/dev/null || true
            systemctl daemon-reload >/dev/null 2>&1 || true
        else
            rm -f "/etc/systemd/system/${_unit}" 2>/dev/null || true
        fi
    fi

    _uunit="${XDG_CONFIG_HOME:-${HOME:-/tmp}/.config}/systemd/user/${_unit}"
    if [ -f "$_uunit" ]; then
        if command -v systemctl >/dev/null 2>&1; then
            systemctl --user disable "$_unit" >/dev/null 2>&1 || true
            rm -f "$_uunit" 2>/dev/null || true
            systemctl --user daemon-reload >/dev/null 2>&1 || true
        else
            rm -f "$_uunit" 2>/dev/null || true
        fi
    fi

    if [ "$STATE_UNPRIVILEGED" = "0" ] && [ -f "/etc/init.d/srbminer-${_wk}" ]; then
        if command -v rc-update >/dev/null 2>&1; then
            rc-update del "srbminer-${_wk}" default >/dev/null 2>&1 || true
        fi
        rm -f "/etc/init.d/srbminer-${_wk}" 2>/dev/null || true
    fi

    if [ "$STATE_UNPRIVILEGED" = "0" ]; then
        for _rcf in /etc/rc.local /etc/rc.d/rc.local; do
            if [ -f "$_rcf" ] && grep -q "^# BEGIN setup-miner:${_wk}$" "$_rcf" 2>/dev/null; then
                autostart_remove_rclocal_block "$_rcf" "$_wk" || true
            fi
        done
    fi

    if command -v crontab >/dev/null 2>&1; then
        if (crontab -l 2>/dev/null || true) | grep -qF "# setup-miner:${_wk}"; then
            autostart_remove_cron_entry "$_wk" || true
        fi
    fi
}

autostart_detect_worker_status() {
    _dwk="$1"
    _unit="srbminer-${_dwk}.service"
    if [ -f "/etc/systemd/system/${_unit}" ]; then
        if command -v systemctl >/dev/null 2>&1 && systemctl is-enabled "$_unit" >/dev/null 2>&1; then
            printf 'ENABLED (systemd: %s)' "$_unit"
        else
            printf 'disabled (systemd: %s)' "$_unit"
        fi
        return 0
    fi
    _uunit="${XDG_CONFIG_HOME:-${HOME:-/tmp}/.config}/systemd/user/${_unit}"
    if [ -f "$_uunit" ]; then
        if command -v systemctl >/dev/null 2>&1 && systemctl --user is-enabled "$_unit" >/dev/null 2>&1; then
            _lg_s="linger=off"
            systemd_user_linger_enabled && _lg_s="linger=on"
            printf 'ENABLED (systemd-user: %s, %s)' "$_unit" "$_lg_s"
        else
            printf 'disabled (systemd-user: %s)' "$_unit"
        fi
        return 0
    fi
    if [ -f "/etc/init.d/srbminer-${_dwk}" ]; then
        if [ -e "/etc/runlevels/default/srbminer-${_dwk}" ]; then
            printf 'ENABLED (openrc: /etc/init.d/srbminer-%s)' "$_dwk"
        else
            printf 'disabled (openrc: /etc/init.d/srbminer-%s)' "$_dwk"
        fi
        return 0
    fi
    for _rcf in /etc/rc.local /etc/rc.d/rc.local; do
        if [ -f "$_rcf" ] && grep -q "^# BEGIN setup-miner:${_dwk}$" "$_rcf" 2>/dev/null; then
            printf 'ENABLED (rc-local: %s)' "$_rcf"
            return 0
        fi
    done
    if command -v crontab >/dev/null 2>&1 && (crontab -l 2>/dev/null || true) | grep -qF "# setup-miner:${_dwk}"; then
        printf 'ENABLED (cron @reboot)'
        return 0
    fi
    printf 'off'
}

systemd_write_unit() {
    _unit_path="$1"
    _is_user="$2"
    _target="multi-user.target"
    if [ "$_is_user" = "1" ]; then _target="default.target"; fi

    _wdir="$STATE_MINER_DIR"
    if [ "$STATE_ACTIVE_ENGINE" = "cpu" ]; then _wdir="$STATE_XMRIG_DIR"; fi
    _sver="$(systemd_version_num)"
    _unit_limit=""
    _svc_limit=""
    if [ "$_sver" -gt 0 ] && [ "$_sver" -lt 230 ]; then
        _svc_limit="StartLimitInterval=0"
    else
        _unit_limit="StartLimitIntervalSec=0"
    fi
    _esc_boot="$(printf '%s' "$STATE_BOOT_SCRIPT" | sed 's/%/%%/g; s/"/\\"/g')"
    _esc_wdir="$(printf '%s' "$_wdir" | sed 's/%/%%/g')"

    mkdir -p "$(dirname "$_unit_path")" || return 1
    cat << UNIT > "$_unit_path"
[Unit]
Description=Setup-Miner Worker ${STATE_WORKER_SAFE} (${STATE_ACTIVE_ENGINE})
After=network-online.target
Wants=network-online.target
UNIT
    if [ -n "$_unit_limit" ]; then printf '%s\n' "$_unit_limit" >> "$_unit_path"; fi
    cat << UNIT >> "$_unit_path"

[Service]
Type=simple
WorkingDirectory=${_esc_wdir}
ExecStart=/bin/sh "${_esc_boot}" --exec
Restart=always
RestartSec=10
TimeoutStopSec=15
KillMode=control-group
UNIT
    if [ -n "$_svc_limit" ]; then printf '%s\n' "$_svc_limit" >> "$_unit_path"; fi
    cat << UNIT >> "$_unit_path"

[Install]
WantedBy=${_target}
UNIT
}

autostart_install_for_worker() {
    STATE_AUTOSTART_INSTALLED="0"
    STATE_AUTOSTART_REF="-"
    STATE_AUTOSTART_STATUS="off"
    if [ "$CFG_AUTOSTART" != "1" ] || [ "$STATE_AUTOSTART_METHOD" = "none" ]; then
        return 0
    fi

    # Bersihkan metode lama agar tidak terjadi duplikasi launch saat reboot
    autostart_remove_worker "$STATE_WORKER_SAFE" || true

    _unit="srbminer-${STATE_WORKER_SAFE}.service"
    case "$STATE_AUTOSTART_METHOD" in
        systemd)
            _upath="/etc/systemd/system/${_unit}"
            systemd_write_unit "$_upath" 0 || { log_warn "Gagal menulis $_upath"; return 1; }
            systemctl daemon-reload || { log_warn "systemctl daemon-reload gagal"; return 1; }
            systemctl enable "$_unit" >/dev/null 2>&1 || { log_warn "systemctl enable $_unit gagal"; return 1; }
            STATE_AUTOSTART_INSTALLED="1"
            STATE_AUTOSTART_REF="$_upath"
            STATE_AUTOSTART_STATUS="ENABLED (systemd)"
            log_ok "Autostart boot aktif via systemd: $_upath"
            return 0
            ;;
        systemd-user)
            _upath="${XDG_CONFIG_HOME:-${HOME}/.config}/systemd/user/${_unit}"
            systemd_write_unit "$_upath" 1 || { log_warn "Gagal menulis $_upath"; return 1; }
            systemctl --user daemon-reload || { log_warn "systemctl --user daemon-reload gagal"; return 1; }
            systemctl --user enable "$_unit" >/dev/null 2>&1 || { log_warn "systemctl --user enable $_unit gagal"; return 1; }
            if ! systemd_user_linger_enabled && command -v loginctl >/dev/null 2>&1; then
                loginctl enable-linger "$STATE_USER" >/dev/null 2>&1 || \
                    (command -v sudo >/dev/null 2>&1 && sudo -n loginctl enable-linger "$STATE_USER" >/dev/null 2>&1) || true
            fi
            STATE_AUTOSTART_INSTALLED="1"
            STATE_AUTOSTART_REF="$_upath"
            if systemd_user_linger_enabled; then
                STATE_AUTOSTART_STATUS="ENABLED (systemd-user, linger=on)"
                log_ok "Autostart boot aktif via systemd-user: $_upath"
            else
                STATE_AUTOSTART_STATUS="ENABLED (systemd-user, linger=off!)"
                log_warn "Unit user aktif tetapi linger belum on; jalankan: sudo loginctl enable-linger ${STATE_USER}"
            fi
            return 0
            ;;
        openrc)
            _initf="/etc/init.d/srbminer-${STATE_WORKER_SAFE}"
            _q_boot="$(sh_quote "$STATE_BOOT_SCRIPT")"
            _q_pid="$(sh_quote "$CFG_PID_FILE")"
            _q_wd_pid="$(sh_quote "$STATE_WATCHDOG_PID_FILE")"
            _q_wk="$(sh_quote "$STATE_WORKER_SAFE")"
            cat << OPENRC > "$_initf"
#!/sbin/openrc-run
name="srbminer-${STATE_WORKER_SAFE}"
description="Setup-Miner Worker ${STATE_WORKER_SAFE} (${STATE_ACTIVE_ENGINE})"

depend() {
    need net
    after firewall
}

start() {
    ebegin "Starting \${name}"
    /bin/sh ${_q_boot} --wait-boot >/dev/null 2>&1 &
    eend 0
}

stop() {
    ebegin "Stopping \${name}"
    for _pair in "watchdog:${_q_wd_pid}" "miner:${_q_pid}"; do
        _role="\${_pair%%:*}"; _pf="\${_pair#*:}"
        if [ -f "\$_pf" ]; then
            _p="\$(cat "\$_pf" 2>/dev/null || true)"
            case "\$_p" in ''|*[!0-9]*) ;; *)
                if [ -r "/proc/\$_p/cmdline" ]; then
                    _c="\$(tr '\000' ' ' < "/proc/\$_p/cmdline" 2>/dev/null || true) "
                    case "\$_role:\$_c" in
                        watchdog:*"srbminer_wd_"${_q_wk}".sh"*|miner:*"SRBMiner-MULTI"*" --worker "${_q_wk}" "*|miner:*"xmrig"*" -p "${_q_wk}" "*|miner:*"run_"${_q_wk}".sh"*|miner:*"boot_"${_q_wk}".sh --exec"*)
                            kill "\$_p" 2>/dev/null || true ;;
                    esac
                fi
                ;;
            esac
            rm -f "\$_pf" 2>/dev/null || true
        fi
    done
    eend 0
}
OPENRC
            chmod +x "$_initf" || return 1
            rc-update add "srbminer-${STATE_WORKER_SAFE}" default >/dev/null 2>&1 || { log_warn "rc-update add gagal"; return 1; }
            STATE_AUTOSTART_INSTALLED="1"
            STATE_AUTOSTART_REF="$_initf"
            STATE_AUTOSTART_STATUS="ENABLED (openrc)"
            log_ok "Autostart boot aktif via OpenRC: $_initf"
            return 0
            ;;
        rc-local)
            _rcf="$(rclocal_path_resolve)"
            if [ -z "$_rcf" ]; then _rcf="/etc/rc.local"; fi
            autostart_upsert_rclocal_block "$_rcf" "$STATE_WORKER_SAFE" "$STATE_BOOT_SCRIPT" || { log_warn "Gagal update $_rcf"; return 1; }
            STATE_AUTOSTART_INSTALLED="1"
            STATE_AUTOSTART_REF="$_rcf"
            STATE_AUTOSTART_STATUS="ENABLED (rc-local)"
            log_ok "Autostart boot aktif via rc.local: $_rcf"
            return 0
            ;;
        cron)
            autostart_upsert_cron_entry "$STATE_WORKER_SAFE" "$STATE_BOOT_SCRIPT" || { log_warn "Gagal menambahkan crontab @reboot"; return 1; }
            STATE_AUTOSTART_INSTALLED="1"
            STATE_AUTOSTART_REF="crontab (@reboot # setup-miner:${STATE_WORKER_SAFE})"
            STATE_AUTOSTART_STATUS="ENABLED (cron @reboot)"
            log_ok "Autostart boot aktif via crontab @reboot"
            return 0
            ;;
    esac
    return 1
}

miner_start() {
    mkdir -p "$STATE_RUNTIME_DIR" "$STATE_DATA_DIR" "$(dirname "$CFG_LOG_FILE")" "$(dirname "$CFG_ERR_LOG")" 2>/dev/null || true
    STATE_SERVICE_MANAGED="0"
    _label="SRBMiner-MULTI"
    if [ "$STATE_ACTIVE_ENGINE" = "cpu" ]; then _label="XMRig (XMR CPU)"; fi

    if [ "$CFG_FOREGROUND" = "1" ]; then
        log_info "Menjalankan ${_label} di foreground (Ctrl+C untuk berhenti)..."
        manifest_write
        exec /bin/sh "$STATE_RUNNER_SCRIPT"
    fi

    if [ "$STATE_AUTOSTART_INSTALLED" = "1" ] && { [ "$STATE_AUTOSTART_METHOD" = "systemd" ] || [ "$STATE_AUTOSTART_METHOD" = "systemd-user" ]; }; then
        _unit="srbminer-${STATE_WORKER_SAFE}.service"
        log_info "Menjalankan ${_label} melalui ${STATE_AUTOSTART_METHOD} (${_unit})..."
        if [ "$STATE_AUTOSTART_METHOD" = "systemd" ]; then
            systemctl restart "$_unit" || die "Gagal memulai service systemd $_unit"
        else
            systemctl --user restart "$_unit" || die "Gagal memulai service systemd --user $_unit"
        fi
        _wi=0
        STATE_MINER_PID="0"
        while [ "$_wi" -lt 6 ]; do
            if [ "$STATE_AUTOSTART_METHOD" = "systemd" ]; then
                STATE_MINER_PID="$(systemctl show -p MainPID "$_unit" 2>/dev/null | cut -d= -f2 || printf '0')"
            else
                STATE_MINER_PID="$(systemctl --user show -p MainPID "$_unit" 2>/dev/null | cut -d= -f2 || printf '0')"
            fi
            if is_uint "${STATE_MINER_PID:-}" && [ "$STATE_MINER_PID" -gt 0 ]; then break; fi
            sleep_brief
            _wi=$((_wi + 1))
        done
        if is_uint "${STATE_MINER_PID:-}" && [ "$STATE_MINER_PID" -gt 0 ]; then
            printf '%s\n' "$STATE_MINER_PID" > "$CFG_PID_FILE"
        fi
        STATE_SERVICE_MANAGED="1"
        return 0
    fi

    log_info "Menjalankan ${_label} di background (log: $CFG_LOG_FILE)..."
    nohup /bin/sh "$STATE_RUNNER_SCRIPT" </dev/null > "$CFG_LOG_FILE" 2>&1 &
    STATE_MINER_PID=$!
    printf '%s\n' "$STATE_MINER_PID" > "$CFG_PID_FILE"
}

test_verify_runtime() {
    if [ "$CFG_SKIP_SELFTEST" = "1" ]; then
        STATE_SELFTEST_STATUS="SKIPPED (--skip-selftest)"
        return 0
    fi

    log_info "Menjalankan self-test startup (>=6 detik)..."
    _t=0
    while [ "$_t" -lt 6 ]; do
        if [ "$STATE_SERVICE_MANAGED" = "1" ]; then
            _unit="srbminer-${STATE_WORKER_SAFE}.service"
            if [ "$STATE_AUTOSTART_METHOD" = "systemd" ]; then
                _mp_now="$(systemctl show -p MainPID "$_unit" 2>/dev/null | cut -d= -f2 || printf '0')"
            else
                _mp_now="$(systemctl --user show -p MainPID "$_unit" 2>/dev/null | cut -d= -f2 || printf '0')"
            fi
            if is_uint "${_mp_now:-}"; then
                STATE_MINER_PID="$_mp_now"
                if [ "$_mp_now" -gt 0 ]; then printf '%s\n' "$_mp_now" > "$CFG_PID_FILE"; fi
            fi
        fi
        if ! proc_is_pid_alive "${STATE_MINER_PID:-}"; then
            log_err "Miner berhenti prematur pada detik ke-$_t. Isi log ($CFG_LOG_FILE):"
            tail -n 30 "$CFG_LOG_FILE" >&2 2>/dev/null || true
            proc_stop_worker || true
            if [ "$STATE_AUTOSTART_INSTALLED" = "1" ]; then
                autostart_remove_worker "$STATE_WORKER_SAFE" || true
            fi
            rm -f "$CFG_PID_FILE" 2>/dev/null || true
            exit 1
        fi
        sleep 1
        _t=$((_t + 1))
    done

    if [ "$STATE_ACTIVE_ENGINE" = "cpu" ]; then
        if grep -qiE 'Bus error|Segmentation fault|Exec format error|not found|Permission denied|no active pools|invalid wallet|banned' "$CFG_LOG_FILE" 2>/dev/null; then
            log_err "Error fatal terdeteksi di log XMRig ($CFG_LOG_FILE):"
            tail -n 30 "$CFG_LOG_FILE" >&2 2>/dev/null || true
            proc_stop_worker || true
            if [ "$STATE_AUTOSTART_INSTALLED" = "1" ]; then
                autostart_remove_worker "$STATE_WORKER_SAFE" || true
            fi
            exit 1
        fi
    else
        if grep -qiE 'Bus error|Segmentation fault|Exec format error|not found|Permission denied|No devices found|No GPU|0 GPU|No OpenCL platforms|CUDA driver version is insufficient' "$CFG_LOG_FILE" 2>/dev/null; then
            log_err "Error fatal terdeteksi di log ($CFG_LOG_FILE):"
            tail -n 30 "$CFG_LOG_FILE" >&2 2>/dev/null || true
            proc_stop_worker || true
            if [ "$STATE_AUTOSTART_INSTALLED" = "1" ]; then
                autostart_remove_worker "$STATE_WORKER_SAFE" || true
            fi
            exit 1
        fi
    fi

    STATE_SELFTEST_STATUS="RUNNING (PID ${STATE_MINER_PID} stabil >=6s)"
    log_ok "Self-test awal lolos."
}

watchdog_start_daemon() {
    if [ "$STATE_SERVICE_MANAGED" = "1" ]; then return 0; fi
    if [ "$CFG_WATCHDOG" != "1" ]; then return 0; fi
    log_info "Menjalankan watchdog supervisor (${STATE_WATCHDOG_PID_FILE})..."
    watchdog_write_script
    nohup /bin/sh "$STATE_WATCHDOG_SCRIPT" </dev/null >/dev/null 2>&1 &
    STATE_WATCHDOG_PID=$!
    printf '%s\n' "$STATE_WATCHDOG_PID" > "$STATE_WATCHDOG_PID_FILE"
}

# [6] Manifest, Status & Stop Lifecycle
manifest_write() {
    mkdir -p "$STATE_DATA_DIR" 2>/dev/null || true
    _m_bin="$STATE_MINER_BIN"
    if [ "$STATE_ACTIVE_ENGINE" = "cpu" ]; then _m_bin="$STATE_XMRIG_BIN"; fi
    cat << MANIFEST > "$STATE_MANIFEST_FILE"
MANIFEST_VERSION="${SCRIPT_VERSION}"
MANIFEST_ENGINE="${STATE_ACTIVE_ENGINE}"
MANIFEST_TOPOLOGY="${STATE_TOPOLOGY_ID}"
MANIFEST_OS="${STATE_OS_NAME}"
MANIFEST_LIBC="${STATE_LIBC}"
MANIFEST_CPU="${STATE_CPU_MODEL} (${STATE_CPU_CORES} vCPU)"
MANIFEST_RAM_MB="${STATE_MEM_AVAIL_MB}/${STATE_MEM_TOTAL_MB}"
MANIFEST_GPU="${STATE_GPU_SUMMARY}"
MANIFEST_WORKER="${STATE_WORKER_SAFE}"
MANIFEST_MODE="${CFG_MODE}"
MANIFEST_POOL="${STATE_SELECTED_POOL}"
MANIFEST_WALLET="${STATE_FULL_WALLET}"
MANIFEST_INSTALL_DIR="${STATE_INSTALL_DIR}"
MANIFEST_DATA_DIR="${STATE_DATA_DIR}"
MANIFEST_RUNTIME_DIR="${STATE_RUNTIME_DIR}"
MANIFEST_MINER_BIN="${_m_bin}"
MANIFEST_RUNNER="${STATE_RUNNER_SCRIPT}"
MANIFEST_BOOT_SCRIPT="${STATE_BOOT_SCRIPT}"
MANIFEST_WD_SCRIPT="${STATE_WATCHDOG_SCRIPT}"
MANIFEST_LOG="${CFG_LOG_FILE}"
MANIFEST_ERR_LOG="${CFG_ERR_LOG}"
MANIFEST_PID_FILE="${CFG_PID_FILE}"
MANIFEST_WD_PID_FILE="${STATE_WATCHDOG_PID_FILE}"
MANIFEST_AUTOSTART="${CFG_AUTOSTART}"
MANIFEST_AUTOSTART_METHOD="${STATE_AUTOSTART_METHOD}"
MANIFEST_AUTOSTART_REF="${STATE_AUTOSTART_REF}"
MANIFEST_HUGEPAGES_PERSIST="${STATE_HUGEPAGES_PERSIST}"
MANIFEST
}

print_ready_banner() {
    _wd_label="off"
    if [ "$STATE_SERVICE_MANAGED" = "1" ]; then
        _wd_label="${STATE_AUTOSTART_METHOD} (Restart=always)"
    elif [ "$CFG_WATCHDOG" = "1" ] && [ -n "$STATE_WATCHDOG_PID" ]; then
        _wd_label="ACTIVE (PID $STATE_WATCHDOG_PID)"
    fi
    _rule="──────────────────────────────────────────────────────────────────────────"
    if [ "$STATE_ACTIVE_ENGINE" = "cpu" ]; then
        _title="Monero (XMR) CPU Miner Running"
        _bin_show="$STATE_XMRIG_BIN"
        _mode_show="cpu/rx0 | threads=${STATE_XMR_THREADS_RESOLVED} | tls=${STATE_XMR_TLS_RESOLVED}"
    else
        _title="Pearl (PRL) GPU Miner Running"
        _bin_show="$STATE_MINER_BIN"
        _mode_show="$CFG_MODE"
    fi

    printf '\n\033[1;36m%s\033[0m\n' "$_rule"
    printf '  \033[1m%s\033[0m (v%s)\n' "$_title" "$SCRIPT_VERSION"
    printf '\033[1;36m%s\033[0m\n' "$_rule"
    printf '  Topology     : [%s] %s\n' "$STATE_TOPOLOGY_ID" "$STATE_TOPOLOGY_DESC"
    printf '  Miner PID    : \033[1;32mRUNNING\033[0m (PID %s) | Worker: %s\n' "$STATE_MINER_PID" "$STATE_WORKER_SAFE"
    printf '  Watchdog     : %s\n' "$_wd_label"
    printf '  Autostart    : %s\n' "$STATE_AUTOSTART_STATUS"
    if [ "$STATE_AUTOSTART_REF" != "-" ]; then
        printf '  Boot Ref     : %s\n' "$STATE_AUTOSTART_REF"
    fi
    if [ "$STATE_HUGEPAGES_PERSIST" = "1" ]; then
        printf '  Hugepages    : persisten (/etc/sysctl.d/99-srbminer-hugepages.conf)\n'
    fi
    printf '  Pool         : %s (%s)\n' "$STATE_SELECTED_POOL" "$STATE_POOL_STATUS"
    printf '  Mode/Wallet  : %s | %s\n' "$_mode_show" "$STATE_FULL_WALLET"
    printf '  Binary       : %s\n' "$_bin_show"
    printf '  Runner       : %s\n' "$STATE_RUNNER_SCRIPT"
    printf '  Self-test    : %s\n' "$STATE_SELFTEST_STATUS"
    printf '  Log Miner    : %s\n' "$CFG_LOG_FILE"
    printf '  Log Watchdog : %s\n' "$CFG_ERR_LOG"
    printf '\033[1;36m%s\033[0m\n' "$_rule"
}

discover_managed_workers() {
    _wks=""
    _home_state=""
    if [ -n "${HOME:-}" ] && [ "$HOME" != "/" ]; then _home_state="${HOME%/}/.local/state/srbminer"; fi
    _seen_d=""
    for _rdir in "$STATE_DATA_DIR" "$STATE_RUNTIME_DIR" /var/lib/srbminer /run/srbminer /tmp "$_home_state" /tmp/miner_rt_*; do
        [ -n "$_rdir" ] && [ -d "$_rdir" ] || continue
        case " $_seen_d " in *" $_rdir "*) continue ;; esac
        _seen_d="$_seen_d $_rdir"
        for _mf in "${_rdir}"/miner_manifest_*.env; do
            [ -f "$_mf" ] || continue
            _wk="${_mf##*miner_manifest_}"; _wk="${_wk%.env}"
            case " $_wks " in *" $_wk "*) ;; *) _wks="${_wks}${_wks:+ }$_wk" ;; esac
        done
        for _pf in "${_rdir}"/srbminer_*.pid; do
            [ -f "$_pf" ] || continue
            case "$_pf" in */srbminer_wd_*.pid) continue ;; esac
            _wk="${_pf##*srbminer_}"; _wk="${_wk%.pid}"
            case " $_wks " in *" $_wk "*) ;; *) _wks="${_wks}${_wks:+ }$_wk" ;; esac
        done
        for _wpf in "${_rdir}"/srbminer_wd_*.pid; do
            [ -f "$_wpf" ] || continue
            _wk="${_wpf##*srbminer_wd_}"; _wk="${_wk%.pid}"
            case " $_wks " in *" $_wk "*) ;; *) _wks="${_wks}${_wks:+ }$_wk" ;; esac
        done
    done
    for _uf in /etc/systemd/system/srbminer-*.service "${XDG_CONFIG_HOME:-${HOME:-/tmp}/.config}"/systemd/user/srbminer-*.service; do
        [ -f "$_uf" ] || continue
        _wk="${_uf##*/srbminer-}"; _wk="${_wk%.service}"
        case " $_wks " in *" $_wk "*) ;; *) _wks="${_wks}${_wks:+ }$_wk" ;; esac
    done
    for _if in /etc/init.d/srbminer-*; do
        [ -f "$_if" ] || continue
        _wk="${_if##*/srbminer-}"
        case " $_wks " in *" $_wk "*) ;; *) _wks="${_wks}${_wks:+ }$_wk" ;; esac
    done
    printf '%s' "$_wks"
}

find_worker_manifest_engine() {
    _fwk="$1"
    _home_state=""
    if [ -n "${HOME:-}" ] && [ "$HOME" != "/" ]; then _home_state="${HOME%/}/.local/state/srbminer"; fi
    for _rdir in "$STATE_DATA_DIR" "$STATE_RUNTIME_DIR" /var/lib/srbminer /run/srbminer /tmp "$_home_state" /tmp/miner_rt_*; do
        [ -n "$_rdir" ] && [ -f "${_rdir}/miner_manifest_${_fwk}.env" ] || continue
        grep -m1 '^MANIFEST_ENGINE=' "${_rdir}/miner_manifest_${_fwk}.env" 2>/dev/null | cut -d= -f2 | tr -d '"' || printf 'unknown'
        return 0
    done
    printf 'unknown'
}

rm_worker_manifests() {
    _mwk="$1"
    _home_state=""
    if [ -n "${HOME:-}" ] && [ "$HOME" != "/" ]; then _home_state="${HOME%/}/.local/state/srbminer"; fi
    for _rdir in "$STATE_DATA_DIR" "$STATE_RUNTIME_DIR" /var/lib/srbminer /run/srbminer /tmp "$_home_state" /tmp/miner_rt_*; do
        [ -n "$_rdir" ] && [ -d "$_rdir" ] || continue
        rm -f "${_rdir}/miner_manifest_${_mwk}.env" 2>/dev/null || true
    done
}

cmd_status() {
    _any_run=0
    _workers="$(discover_managed_workers)"
    if [ -z "$_workers" ]; then
        log_warn "STOPPED (tidak ada worker miner/watchdog/autostart terdaftar)"
        return 1
    fi
    _home_state=""
    if [ -n "${HOME:-}" ] && [ "$HOME" != "/" ]; then _home_state="${HOME%/}/.local/state/srbminer"; fi
    for _wk in $_workers; do
        _eng="$(find_worker_manifest_engine "$_wk")"
        _as_stat="$(autostart_detect_worker_status "$_wk")"
        _m_alive=""
        _w_alive=""
        for _rdir in "$STATE_DATA_DIR" "$STATE_RUNTIME_DIR" /var/lib/srbminer /run/srbminer /tmp "$_home_state" /tmp/miner_rt_*; do
            [ -n "$_rdir" ] && [ -d "$_rdir" ] || continue
            if [ -z "$_m_alive" ]; then
                _m_alive="$(proc_read_alive_pid "${_rdir}/srbminer_${_wk}.pid" miner "$_wk" || true)"
            fi
            if [ -z "$_w_alive" ]; then
                _w_alive="$(proc_read_alive_pid "${_rdir}/srbminer_wd_${_wk}.pid" watchdog "$_wk" || true)"
            fi
        done
        if [ -z "$_m_alive" ]; then
            _m_alive="$(proc_match_miner_pids "$_wk" | head -n 1 || true)"
        fi
        if [ -n "$_m_alive" ]; then
            log_ok "MINER RUNNING worker=${_wk} engine=${_eng} (PID $_m_alive, UID $(proc_pid_owner_uid "$_m_alive" || printf '?')) | autostart=${_as_stat}"
            _any_run=1
        else
            log_warn "MINER STOPPED worker=${_wk} engine=${_eng} | autostart=${_as_stat}"
        fi
        if [ -n "$_w_alive" ]; then
            log_ok "WATCHDOG ACTIVE worker=${_wk} (PID $_w_alive)"
            _any_run=1
        fi
    done
    [ "$_any_run" -eq 1 ] && return 0 || return 1
}

cmd_disable_autostart() {
    if [ "$CFG_STOP_ALL" = "1" ]; then
        _workers="$(discover_managed_workers)"
        if [ -z "$_workers" ]; then
            log_warn "Tidak ada worker yang ditemukan."
            return 0
        fi
        for _w in $_workers; do
            autostart_remove_worker "$_w" || true
            log_ok "Autostart boot dihapus untuk worker '${_w}'."
        done
        return 0
    fi

    if [ "$STATE_EXPLICIT_WORKER" = "0" ]; then
        _workers="$(discover_managed_workers)"
        _cnt=0
        for _w in $_workers; do _cnt=$((_cnt + 1)); done
        if [ "$_cnt" -eq 1 ]; then
            STATE_WORKER_SAFE="$_workers"
            log_info "Auto-target worker: ${STATE_WORKER_SAFE}"
        elif [ "$_cnt" -gt 1 ]; then
            die "Ditemukan >1 worker (${_workers}). Tentukan --worker NAME atau --all."
        fi
    fi

    autostart_remove_worker "$STATE_WORKER_SAFE" || true
    log_ok "Autostart boot dihapus untuk worker '${STATE_WORKER_SAFE}'."
}

cmd_stop() {
    if [ "$CFG_STOP_ALL" = "1" ]; then
        _workers="$(discover_managed_workers)"
        if [ -z "$_workers" ]; then
            log_warn "Tidak ada instance yang ditemukan."
            return 0
        fi
        _fail=0
        for _w in $_workers; do
            STATE_WORKER_SAFE="$_w"
            proc_stop_worker || _fail=1
            if [ "$CFG_DISABLE_AUTOSTART" = "1" ]; then
                autostart_remove_worker "$_w" || true
                rm_worker_manifests "$_w"
            fi
        done
        [ "$_fail" -eq 0 ] || die "Sebagian proses gagal dihentikan (cek izin user)."
        if [ "$CFG_DISABLE_AUTOSTART" = "1" ]; then
            log_ok "Semua worker dihentikan & autostart boot dihapus."
        else
            log_ok "Semua instance miner yang dikelola telah dihentikan."
            log_info "Catatan: jika autostart boot aktif, worker akan mulai lagi saat reboot (gunakan --stop --all --disable-autostart untuk menghapus)."
        fi
        return 0
    fi

    if [ "$STATE_EXPLICIT_WORKER" = "0" ]; then
        _found=""
        _cnt=0
        _home_state=""
        if [ -n "${HOME:-}" ] && [ "$HOME" != "/" ]; then _home_state="${HOME%/}/.local/state/srbminer"; fi
        for _wk in $(discover_managed_workers); do
            _alive="0"
            for _rdir in "$STATE_DATA_DIR" "$STATE_RUNTIME_DIR" /var/lib/srbminer /run/srbminer /tmp "$_home_state" /tmp/miner_rt_*; do
                [ -n "$_rdir" ] && [ -d "$_rdir" ] || continue
                if proc_read_alive_pid "${_rdir}/srbminer_${_wk}.pid" miner "$_wk" >/dev/null 2>&1 || \
                   proc_read_alive_pid "${_rdir}/srbminer_wd_${_wk}.pid" watchdog "$_wk" >/dev/null 2>&1; then
                    _alive="1"; break
                fi
            done
            if [ "$_alive" = "0" ] && [ -n "$(proc_match_miner_pids "$_wk")" ]; then _alive="1"; fi
            if [ "$_alive" = "1" ]; then
                _found="${_found}${_found:+ }$_wk"
                _cnt=$((_cnt + 1))
            fi
        done
        if [ "$_cnt" -eq 1 ]; then
            STATE_WORKER_SAFE="$_found"
            log_info "Auto-target worker aktif: ${STATE_WORKER_SAFE}"
        elif [ "$_cnt" -gt 1 ]; then
            die "Ditemukan >1 worker aktif: ${_found}. Tentukan --worker NAME atau --stop --all."
        fi
    fi

    proc_stop_worker || die "Gagal menghentikan worker '${STATE_WORKER_SAFE}'."
    if [ "$CFG_DISABLE_AUTOSTART" = "1" ]; then
        autostart_remove_worker "$STATE_WORKER_SAFE" || true
        rm_worker_manifests "$STATE_WORKER_SAFE"
        log_ok "Worker '${STATE_WORKER_SAFE}' dihentikan & autostart boot dihapus."
    else
        log_ok "Worker '${STATE_WORKER_SAFE}' berhasil dihentikan."
        _as_now="$(autostart_detect_worker_status "$STATE_WORKER_SAFE")"
        case "$_as_now" in
            ENABLED*) log_info "Autostart boot masih aktif (${_as_now}); gunakan --disable-autostart untuk menghapus." ;;
        esac
    fi
}

cmd_run() {
    auto_decide_execution_plan
    auto_print_plan

    if [ "$STATE_COMPATIBLE" != "1" ]; then
        die "Mesin tidak kompatibel — lihat bagian Blocker di atas."
    fi

    validate_wallet_and_mode
    pkg_install_minimal_deps
    miner_provision_binary
    cpu_optimize_hugepages
    miner_probe_devices
    proc_stop_worker || die "Gagal membersihkan proses lama worker '${STATE_WORKER_SAFE}'."
    miner_write_runner
    if [ "$CFG_WATCHDOG" = "1" ]; then
        watchdog_write_script
    fi
    if [ "$CFG_AUTOSTART" = "1" ]; then
        boot_write_script
        autostart_install_for_worker || log_warn "Autostart boot gagal dipasang; melanjutkan tanpa persistensi reboot."
    fi
    miner_start
    test_verify_runtime
    watchdog_start_daemon
    manifest_write
    print_ready_banner
}

# [7] Entrypoint
main() {
    parse_args "$@"
    if [ "$CFG_DEBUG" = "1" ]; then set -x; fi
    sys_init_runtime_paths

    case "$CFG_ACTION" in
        help)              print_help ;;
        version)           printf '%s v%s\n' "$SCRIPT_NAME" "$SCRIPT_VERSION" ;;
        status)            cmd_status ;;
        stop)              cmd_stop ;;
        disable_autostart) cmd_disable_autostart ;;
        plan)              auto_decide_execution_plan; auto_print_plan ;;
        check)
            auto_decide_execution_plan
            auto_print_plan
            if [ "$STATE_COMPATIBLE" = "1" ]; then exit 0; else exit 2; fi
            ;;
        run)               cmd_run ;;
        *)                 die "Action internal tidak valid: $CFG_ACTION" ;;
    esac
}

main "$@"
