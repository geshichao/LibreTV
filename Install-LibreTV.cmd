@echo off
setlocal
set "LIBRETV_INSTALLER_FILE=%~f0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; try { $text=[IO.File]::ReadAllText($env:LIBRETV_INSTALLER_FILE); $marker='# POWERSHELL_PAYLOAD_START'; $body=$text.Substring($text.LastIndexOf($marker)+$marker.Length); & ([ScriptBlock]::Create($body)) } catch { Write-Host ('ERROR: '+$_.Exception.Message) -ForegroundColor Red; exit 1 }"
set "LIBRETV_RESULT=%ERRORLEVEL%"
if not "%LIBRETV_NO_PAUSE%"=="1" pause
exit /b %LIBRETV_RESULT%
# POWERSHELL_PAYLOAD_START
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$version = '2.24.1'
$nodeVersion = '24.23.0'
$root = if ($env:LIBRETV_INSTALL_DIR) { [IO.Path]::GetFullPath($env:LIBRETV_INSTALL_DIR) } else { Join-Path $env:LOCALAPPDATA 'LibreTV-Desktop' }
$desktop = if ($env:LIBRETV_DESKTOP_DIR) { [IO.Path]::GetFullPath($env:LIBRETV_DESKTOP_DIR) } else { [Environment]::GetFolderPath('Desktop') }
$configPath = Join-Path $root 'config.json'
$marker = Join-Path $root 'installer-version.txt'
function Download-Verified($url, $destination, $hash) {
    Write-Host ('Downloading: ' + $url)
    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $destination -TimeoutSec 180
    $sha = [Security.Cryptography.SHA256]::Create()
    $stream = [IO.File]::OpenRead($destination)
    try { $actualHash = [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-', '') } finally { $stream.Dispose(); $sha.Dispose() }
    if ($actualHash -ne $hash) { throw ('SHA256 mismatch: ' + $destination) }
}
function Write-Utf8($file, $content) { [IO.File]::WriteAllText($file, $content, (New-Object Text.UTF8Encoding($false))) }
if (-not [Environment]::Is64BitOperatingSystem) { throw 'Windows x64 or ARM64 is required.' }
$arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') { 'arm64' } else { 'x64' }
if ((Test-Path -LiteralPath $root) -and -not (Test-Path -LiteralPath $marker)) { throw ('An unrecognized folder already exists; it was not changed: ' + $root) }
if (Test-Path -LiteralPath $marker) {
    if ((Get-Content -LiteralPath $marker -Raw).Trim() -ne $version) { throw 'A different installation version exists. Choose another LIBRETV_INSTALL_DIR.' }
    if (Test-Path -LiteralPath $configPath) { $config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json }
}
New-Item -ItemType Directory -Force -Path $root, $desktop, (Join-Path $root 'runtime'), (Join-Path $root 'logs') | Out-Null
Write-Utf8 $marker $version
$downloads = Join-Path $root 'downloads'
New-Item -ItemType Directory -Force -Path $downloads | Out-Null
$app = Join-Path $root 'app'
if (-not (Test-Path -LiteralPath (Join-Path $app 'server.js'))) {
    if (Test-Path -LiteralPath $app) { throw 'An incomplete app folder exists. Choose another install folder or inspect it manually.' }
    if (-not (Get-Command tar.exe -ErrorAction SilentlyContinue)) { throw 'tar.exe is required. Use Windows 10 1803 or later, or Windows 11.' }
    $archive = Join-Path $downloads ('libretv-' + $version + '.tar.gz')
    Download-Verified ('https://github.com/LibreSpark/LibreTV/releases/download/v' + $version + '/libretv-' + $version + '-standalone.tar.gz') $archive '442e66f6176a2e9f03e8836ac730301bafee23dc95c6131f957fe52cf6e9ab01'
    $entries = & tar.exe -tzf $archive
    if ($LASTEXITCODE -ne 0) { throw 'Cannot list the archive.' }
    if ($entries | Where-Object { $_ -match '(^/|^[A-Za-z]:|(^|/)\.\.(/|$))' }) { throw 'Unsafe archive path.' }
    New-Item -ItemType Directory -Path $app | Out-Null
    & tar.exe -xzf $archive -C $app
    if ($LASTEXITCODE -ne 0) { throw 'Extraction failed.' }
    Remove-Item -LiteralPath $archive
}
$node = Join-Path $root 'runtime\node.exe'
if (-not (Test-Path -LiteralPath $node)) {
    $nodeHash = if ($arch -eq 'arm64') { 'b0cb4f8d5abca68fcdca28271d3971b0619e7d395e44141b0171149b8d54e77d' } else { '1a86b01b32f129527aaf4226c334a8f75a0d318fd021c9f05112f3b8bac08c25' }
    $nodeDownload = Join-Path $downloads 'node.exe'
    Download-Verified ('https://nodejs.org/dist/v' + $nodeVersion + '/win-' + $arch + '/node.exe') $nodeDownload $nodeHash
    Move-Item -LiteralPath $nodeDownload -Destination $node
}
if (-not $config) {
    $port = $null
    foreach ($candidate in 18088..18188) {
        $listener = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, $candidate)
        try { $listener.Start(); $port = $candidate; break } catch {} finally { $listener.Stop() }
    }
    if (-not $port) { throw 'No available local port in 18088-18188.' }
    $randomBytes = New-Object byte[] 18
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($randomBytes) } finally { $rng.Dispose() }
    $config = [PSCustomObject]@{ version = $version; port = $port; password = [Convert]::ToBase64String($randomBytes) }
    Write-Utf8 $configPath ($config | ConvertTo-Json)
}
$source = @'
using System;
using System.IO;
using System.Net;
using System.Diagnostics;
using System.Threading;
using System.Web.Script.Serialization;
using System.Collections.Generic;
using System.Windows.Forms;

class Launcher {
    static bool Ready(string url, string version) {
        try {
            var request = (HttpWebRequest)WebRequest.Create(url + "/api/status");
            request.Proxy = null;
            request.Timeout = 1500;
            using (var response = request.GetResponse())
            using (var reader = new StreamReader(response.GetResponseStream())) {
                var data = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(reader.ReadToEnd());
                return Convert.ToString(data["version"]) == version;
            }
        } catch { return false; }
    }
    [STAThread]
    static void Main(string[] args) {
        string root = AppDomain.CurrentDomain.BaseDirectory;
        try {
            var config = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(File.ReadAllText(Path.Combine(root, "config.json")));
            string port = Convert.ToString(config["port"]);
            string url = "http://127.0.0.1:" + port;
            using (var mutex = new Mutex(false, "Local\\LibreTV-Launcher-" + port)) {
                if (!mutex.WaitOne(60000)) throw new Exception("LibreTV is still starting. Please try again.");
                try {
                    if (!Ready(url, Convert.ToString(config["version"]))) {
                        var info = new ProcessStartInfo(Path.Combine(root, "runtime\\node.exe"), "server.js");
                        info.WorkingDirectory = Path.Combine(root, "app");
                        info.UseShellExecute = false;
                        info.CreateNoWindow = true;
                        info.WindowStyle = ProcessWindowStyle.Hidden;
                        info.EnvironmentVariables["PASSWORD"] = Convert.ToString(config["password"]);
                        info.EnvironmentVariables["PORT"] = port;
                        info.EnvironmentVariables["HOSTNAME"] = "127.0.0.1";
                        info.EnvironmentVariables["NEXT_TELEMETRY_DISABLED"] = "1";
                        var server = Process.Start(info);
                        File.WriteAllText(Path.Combine(root, "server.pid"), server.Id.ToString());
                        bool ready = false;
                        for (int i = 0; i < 60; i++) {
                            Thread.Sleep(500);
                            if (server.HasExited) throw new Exception("LibreTV failed to start. Port " + port + " may be in use.");
                            if (Ready(url, Convert.ToString(config["version"]))) { ready = true; break; }
                        }
                        if (!ready) throw new Exception("LibreTV startup timed out.");
                    }
                    if (args.Length == 0 || args[0] != "--no-browser")
                        Process.Start(new ProcessStartInfo(url) { UseShellExecute = true });
                } finally { mutex.ReleaseMutex(); }
            }
        } catch (Exception ex) {
            File.AppendAllText(Path.Combine(root, "logs\\launcher.log"), DateTime.Now + " " + ex + Environment.NewLine);
            MessageBox.Show(ex.Message, "LibreTV");
        }
    }
}
'@
Write-Utf8 (Join-Path $root 'Launcher.cs') $source
$launcher = Join-Path $root 'LibreTV.exe'
if (-not (Test-Path -LiteralPath $launcher)) {
    $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
    if (-not (Test-Path -LiteralPath $csc)) { throw '.NET Framework 4.x is required.' }
    & $csc /nologo /target:winexe /reference:System.Web.Extensions.dll /reference:System.Windows.Forms.dll ('/out:' + $launcher) (Join-Path $root 'Launcher.cs')
    if ($LASTEXITCODE -ne 0) { throw 'Launcher compilation failed.' }
}
$stopSource = @'
$ErrorActionPreference = 'Stop'
$pidFile = Join-Path $PSScriptRoot 'server.pid'
if (Test-Path -LiteralPath $pidFile) {
    $serverPid = [int](Get-Content -LiteralPath $pidFile)
    $process = Get-Process -Id $serverPid -ErrorAction SilentlyContinue
    $expected = Join-Path $PSScriptRoot 'runtime\node.exe'
    if ($process -and $process.Path -eq $expected) {
        Stop-Process -Id $serverPid
    }
    Remove-Item -LiteralPath $pidFile
}
'@
Write-Utf8 (Join-Path $root 'Stop-LibreTV.ps1') $stopSource
$shell = New-Object -ComObject WScript.Shell
$shortcutPath = Join-Path $desktop 'LibreTV.lnk'
if (Test-Path -LiteralPath $shortcutPath) {
    $existing = $shell.CreateShortcut($shortcutPath)
    if ($existing.TargetPath -ne $launcher) { $shortcutPath = Join-Path $desktop 'LibreTV-OneClick.lnk' }
}
if (Test-Path -LiteralPath $shortcutPath) {
    if ($shell.CreateShortcut($shortcutPath).TargetPath -ne $launcher) { throw 'Both LibreTV shortcut names are already used by other installations.' }
}
$shortcut = $shell.CreateShortcut($shortcutPath)
$shortcut.TargetPath = $launcher
$shortcut.WorkingDirectory = $root
$shortcut.IconLocation = (Join-Path $app 'public\favicon.ico') + ',0'
$shortcut.Description = 'LibreTV local desktop launcher'
$shortcut.Save()
$url = 'http://127.0.0.1:' + $config.port
Write-Utf8 (Join-Path $root 'Login-Info.txt') ("LibreTV $version`r`nURL: $url`r`nPassword: " + $config.password + "`r`nKeep this file private. Do not upload this installation folder to GitHub.`r`n")
Write-Host ''
Write-Host 'Installation complete.' -ForegroundColor Green
Write-Host ('Folder:   ' + $root)
Write-Host ('Shortcut: ' + $shortcutPath)
Write-Host ('URL:      ' + $url)
Write-Host ('Password: ' + $config.password)
Write-Host 'No video sources are bundled. Configure your own sources in Settings.'
if ($env:LIBRETV_NO_START -ne '1') { Start-Process -FilePath $launcher }
