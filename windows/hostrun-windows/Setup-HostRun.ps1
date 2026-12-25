[CmdletBinding()]
param(
    [ValidateSet('Enable','Check','Stop')][string]$Action = 'Enable',
    [string]$ProjectDir = '',
    [string]$ShareDir = '',
    [string]$BlenderExe = '',
    [int]$Port = 22222
)
$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
if (-not $ProjectDir) { $ProjectDir = Split-Path (Split-Path $Root -Parent) -Parent }
$State = Join-Path $env:ProgramData 'GoldCageHostRun'
$Bin = Join-Path $env:ProgramFiles 'GoldCageHostRun\OpenSSH'
$Utf8 = New-Object Text.UTF8Encoding($false)
function Write-Utf8([string]$Path, [string]$Text) { [IO.File]::WriteAllText($Path, $Text.Replace("`r`n","`n"), $Utf8) }
function Invoke-Native {
    param([string]$Exe, [string[]]$Arguments)
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Exe failed (exit $LASTEXITCODE)" }
}
function Invoke-Container {
    param([string[]]$Arguments)
    Invoke-Native 'docker' (@('exec','-u','abc','goldcage-desktop-1') + $Arguments)
}

$Identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$IsAdmin = ([Security.Principal.WindowsPrincipal]$Identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $IsAdmin -and $Action -ne 'Check') {
    $EscapedScript = $PSCommandPath.Replace("'","''")
    $Relaunch = "& '$EscapedScript' -Action '$Action' -ProjectDir '$($ProjectDir.Replace("'","''"))' -Port $Port"
    if ($ShareDir) { $Relaunch += " -ShareDir '$($ShareDir.Replace("'","''"))'" }
    if ($BlenderExe) { $Relaunch += " -BlenderExe '$($BlenderExe.Replace("'","''"))'" }
    $Encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($Relaunch))
    $Process = Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-EncodedCommand',$Encoded) -Wait -PassThru
    exit $Process.ExitCode
}
if ($Action -eq 'Stop') {
    $Service = Get-CimInstance Win32_Service -Filter "Name='sshd'"
    if ($Service -and $Service.PathName -like '*GoldCageHostRun*') { Stop-Service sshd; Set-Service sshd -StartupType Manual }
    Write-Host 'Windows HostRun stopped. Background jobs already running are not stopped.'
    exit
}
if ($Action -eq 'Check') {
    Invoke-Container @('/config/.local/bin/hostrun','--check')
    Invoke-Container @('/config/.local/bin/hostrun','-C','/workspace/code','ffmpeg','-version')
    exit
}
if (-not (Test-Path -LiteralPath (Join-Path $ProjectDir 'compose.yaml'))) { throw "GoldCage not found: $ProjectDir" }
Write-Host '[1/6] Checking Docker and Windows tools...'
docker info --format '{{.ServerVersion}}' *> $null
if ($LASTEXITCODE -ne 0) { throw 'Start Docker Desktop, then run this script again.' }
$Python = (Get-Command python.exe -ErrorAction Stop).Source
if ($Python -like '*WindowsApps*') { throw 'Install Python 3 before enabling HostRun.' }
$Ffmpeg = (Get-Command ffmpeg.exe -ErrorAction Stop).Source
$ToolDirs = @((Split-Path $Ffmpeg),(Split-Path $Python))
foreach ($Name in @('node.exe','ffprobe.exe','git.exe')) {
    $Tool = Get-Command $Name -ErrorAction SilentlyContinue
    if ($Tool) { $ToolDirs += Split-Path $Tool.Source }
}
$DetectedBlender = & (Join-Path $Root 'Find-Blender.ps1') -ExplicitPath $BlenderExe
if ($DetectedBlender) {
    $ToolDirs += Split-Path $DetectedBlender
    Write-Host "Windows Blender: $DetectedBlender"
}
$UserName = $Identity.Name.Split('\')[-1].ToLowerInvariant()
$UserHome = [Environment]::GetFolderPath('UserProfile')
$ExistingService = Get-CimInstance Win32_Service -Filter "Name='sshd'"
if ($ExistingService -and $ExistingService.PathName -notlike '*GoldCageHostRun*') { throw 'An existing SSH server is present. This installer will not replace it.' }
if (-not (Test-Path -LiteralPath $State)) { New-Item -ItemType Directory -Path $State | Out-Null }
Invoke-Native 'icacls.exe' @($State,'/inheritance:r','/grant:r','*S-1-5-18:(OI)(CI)(F)','*S-1-5-32-544:(OI)(CI)(F)')
Write-Host '[2/6] Preparing Microsoft OpenSSH (bypasses the broken Windows optional-feature installer)...'
if (-not (Test-Path -LiteralPath (Join-Path $Bin 'sshd.exe'))) {
    $Archive = Join-Path $State 'OpenSSH-Win64.zip'
    $Cached = Join-Path $Root 'OpenSSH-Win64.zip'
    if (Test-Path -LiteralPath $Cached) { Copy-Item -LiteralPath $Cached -Destination $Archive -Force }
    else {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/PowerShell/Win32-OpenSSH/releases/download/10.4.0.0p1-Preview/OpenSSH-Win64.zip' -OutFile $Archive
    }
    if ((Get-FileHash $Archive -Algorithm SHA256).Hash -ne 'B67FF8BECD203502190EC42AC7787C24C2CD3325ED7700485FE7A1C83D2A7957') { throw 'OpenSSH download checksum mismatch.' }
    Expand-Archive -LiteralPath $Archive -DestinationPath (Join-Path $State 'unpacked') -Force
    New-Item -ItemType Directory -Force -Path $Bin | Out-Null
    Copy-Item -Path (Join-Path $State 'unpacked\OpenSSH-Win64\*') -Destination $Bin -Recurse -Force
}
$Signature = Get-AuthenticodeSignature (Join-Path $Bin 'sshd.exe')
if ($Signature.Status -ne 'Valid' -or $Signature.SignerCertificate.Subject -notmatch 'Microsoft Corporation') { throw 'Microsoft OpenSSH signature check failed.' }
$HostKey = Join-Path $State 'ssh_host_ed25519_key'
if (-not (Test-Path -LiteralPath $HostKey)) {
    # Python passes the empty passphrase argument correctly in both PowerShell 5.1 and 7.
    Invoke-Native $Python @((Join-Path $Root 'generate-host-key.py'),(Join-Path $Bin 'ssh-keygen.exe'),$HostKey)
}
$KeyAcl = New-Object Security.AccessControl.FileSecurity
$Admins = New-Object Security.Principal.SecurityIdentifier('S-1-5-32-544')
$System = New-Object Security.Principal.SecurityIdentifier('S-1-5-18')
$KeyAcl.SetOwner($Admins)
$KeyAcl.SetAccessRuleProtection($true,$false)
foreach ($Sid in @($Admins,$System)) { $KeyAcl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($Sid,'FullControl','Allow'))) }
Set-Acl -LiteralPath $HostKey -AclObject $KeyAcl
$SshConfig = @"
Port $Port
ListenAddress 0.0.0.0
HostKey $($HostKey.Replace('\','/'))
AuthorizedKeysFile $($State.Replace('\','/'))/authorized_keys
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
AuthenticationMethods publickey
AllowUsers $UserName
AllowTcpForwarding no
AllowAgentForwarding no
PermitTunnel no
LogLevel VERBOSE
"@
Write-Utf8 (Join-Path $State 'sshd_config') ($SshConfig+"`n")
Invoke-Native (Join-Path $Bin 'sshd.exe') @('-t','-f',(Join-Path $State 'sshd_config'))
if (-not $ExistingService) {
    $ServiceCommand = '"'+$Bin+'\sshd.exe" -f "'+$State+'\sshd_config" -E "'+$State+'\sshd.log"'
    New-Service -Name sshd -DisplayName 'GoldCage Windows HostRun SSH' -BinaryPathName $ServiceCommand -StartupType Automatic | Out-Null
    Invoke-Native 'sc.exe' @('privs','sshd','SeAssignPrimaryTokenPrivilege/SeTcbPrivilege/SeBackupPrivilege/SeRestorePrivilege/SeImpersonatePrivilege')
}
Set-Service sshd -StartupType Automatic
if ((Get-Service sshd).Status -eq 'Running') { Restart-Service sshd } else { Start-Service sshd }
Write-Host '[3/6] Connecting the shared folder (desktop will reconnect)...'
$EnvPath = Join-Path $ProjectDir '.env'
$EnvText = [IO.File]::ReadAllText($EnvPath)
$CodeMatch = [regex]::Match($EnvText,'(?m)^CODE_DIR=(.*)\r?$')
if (-not $ShareDir) {
    if ($CodeMatch.Success -and $CodeMatch.Groups[1].Value.Trim()) { $ShareDir = $CodeMatch.Groups[1].Value.Trim().Trim('"').Replace('/','\') }
    else { $ShareDir = Join-Path (Split-Path $ProjectDir -Parent) 'GoldCage-Workspace' }
}
$ShareDir = [IO.Path]::GetFullPath($ShareDir)
New-Item -ItemType Directory -Force -Path $ShareDir | Out-Null
$ShareForward = $ShareDir.Replace('\','/')
$NewLine = 'CODE_DIR='+$ShareForward
if ($CodeMatch.Success) { $NewEnv = $EnvText.Replace($CodeMatch.Value,$NewLine) }
else { $NewEnv = $EnvText.TrimEnd()+"`n"+$NewLine+"`n" }
if ($NewEnv -ne $EnvText) {
    $BackupDir = Join-Path $State 'backups'
    New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null
    Copy-Item -LiteralPath $EnvPath -Destination (Join-Path $BackupDir ('env-'+(Get-Date -Format yyyyMMdd-HHmmss)+'.txt'))
    Write-Utf8 $EnvPath $NewEnv
}
Push-Location $ProjectDir
try { Invoke-Native 'docker' @('compose','up','-d','--no-deps','desktop') } finally { Pop-Location }
$ExpectedUid = (docker exec goldcage-desktop-1 printenv PUID).Trim()
$ReadyDeadline = (Get-Date).AddSeconds(60)
do {
    $CurrentUid = docker exec goldcage-desktop-1 id -u abc
    if ($LASTEXITCODE -eq 0 -and "$CurrentUid".Trim() -eq $ExpectedUid) { break }
    if ((Get-Date) -gt $ReadyDeadline) { throw 'Container user initialization timed out; run Enable again after the desktop starts.' }
    Start-Sleep -Seconds 1
} while ($true)
Invoke-Native 'docker' @('cp',($Root+'\.'),'goldcage-desktop-1:/tmp/goldcage-hostrun-package')
Invoke-Native 'docker' @('exec','goldcage-desktop-1','python3','/tmp/goldcage-hostrun-package/install-container.py','keygen')
$PublicKey = docker exec -u abc goldcage-desktop-1 cat /config/.ssh/id_hostrun_windows.pub
if ($LASTEXITCODE -ne 0) { throw 'Could not read container public key.' }
$Authorized = Join-Path $State 'authorized_keys'
Write-Utf8 $Authorized ($PublicKey.Trim()+"`n")
Set-Acl -LiteralPath $Authorized -AclObject $KeyAcl
$Known = Join-Path $State 'known_hosts_client'
Write-Utf8 $Known ('[host.docker.internal]:'+$Port+' '+([IO.File]::ReadAllText($HostKey+'.pub').Trim())+"`n")
Invoke-Native 'docker' @('cp',$Known,'goldcage-desktop-1:/config/.ssh/known_hosts_hostrun_windows')
Invoke-Native 'docker' @('exec','goldcage-desktop-1','sh','-c','chown abc:abc /config/.ssh/known_hosts_hostrun_windows; chmod 600 /config/.ssh/known_hosts_hostrun_windows')
Write-Host '[4/6] Installing the Windows adapter and AI instructions...'
Copy-Item -LiteralPath (Join-Path $Root 'hostrun-dispatch.py') -Destination (Join-Path $State 'hostrun-dispatch.py') -Force
$Bridge = @{tool_dirs=@($ToolDirs | Select-Object -Unique);share=$ShareDir}
Write-Utf8 (Join-Path $State 'bridge.json') ($Bridge | ConvertTo-Json -Depth 5)
$Client = @{user=$UserName;port=$Port;python=$Python;dispatcher=(Join-Path $State 'hostrun-dispatch.py');home=$UserHome;identity='/config/.ssh/id_hostrun_windows';known_hosts='/config/.ssh/known_hosts_hostrun_windows';maps=@(@{linux='/workspace/code';windows=$ShareDir})}
$ClientFile = Join-Path $State 'client.json'
Write-Utf8 $ClientFile ($Client | ConvertTo-Json -Depth 6)
Invoke-Native 'docker' @('cp',($Root+'\.'),'goldcage-desktop-1:/tmp/goldcage-hostrun-package')
Invoke-Native 'docker' @('cp',$ClientFile,'goldcage-desktop-1:/tmp/goldcage-hostrun-config.json')
Invoke-Native 'docker' @('exec','goldcage-desktop-1','python3','/tmp/goldcage-hostrun-package/install-container.py')
Invoke-Native 'docker' @('exec','goldcage-desktop-1','chown','-R','abc:abc','/config/.config/goldcage-windows-hostrun','/config/.local/bin/hostrun','/config/.local/bin/hostrun-windows','/config/.claude/CLAUDE.md','/config/.codex/AGENTS.md')
Write-Host '[5/6] Testing Windows commands and FFmpeg...'
Invoke-Container @('/config/.local/bin/hostrun','--check')
New-Item -ItemType Directory -Force -Path (Join-Path $ShareDir '.hostrun-tests') | Out-Null
$TestName = '.hostrun-tests/test-'+(Get-Date -Format yyyyMMdd-HHmmss)+'.mp4'
Invoke-Container @('/config/.local/bin/hostrun','-C','/workspace/code','ffmpeg','-hide_banner','-loglevel','error','-f','lavfi','-i','testsrc2=size=640x360:rate=24','-t','1','-an','-c:v','libx264','-pix_fmt','yuv420p','-y',$TestName)
Invoke-Container @('/config/.local/bin/hostrun','-C','/workspace/code','ffprobe','-v','error','-show_entries','format=duration','-of','default=noprint_wrappers=1',$TestName)
if (-not (Test-Path -LiteralPath (Join-Path $ShareDir $TestName))) { throw 'Test video is not visible on Windows.' }
Write-Host '[6/6] Ready.' -ForegroundColor Green
$Installed = Join-Path $ProjectDir 'windows\hostrun-windows'
if ([IO.Path]::GetFullPath($Root).TrimEnd('\') -ne [IO.Path]::GetFullPath($Installed).TrimEnd('\')) {
    New-Item -ItemType Directory -Force -Path $Installed | Out-Null
    Copy-Item -Path (Join-Path $Root '*') -Destination $Installed -Recurse -Force
}
# Start wrapper reapplies persistent adapter links after a rebuild.
$Starter = Join-Path $ProjectDir 'windows\start-with-hostrun.bat'
[IO.File]::WriteAllText($Starter,"@echo off`r`ncall `"%~dp0start.bat`"`r`nif errorlevel 1 exit /b 1`r`npowershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File `"%~dp0hostrun-windows\Setup-HostRun.ps1`" -Action Enable`r`npause`r`n",[Text.Encoding]::ASCII)
foreach ($Entry in @('Enable','Check','Stop')) {
    $Shortcut = Join-Path $ProjectDir ('windows\'+$Entry.ToLowerInvariant()+'-hostrun.bat')
    [IO.File]::WriteAllText($Shortcut,"@echo off`r`ncall `"%~dp0hostrun-windows\$Entry-HostRun.bat`"`r`n",[Text.Encoding]::ASCII)
}
Write-Host "Shared folder: $ShareDir <-> /workspace/code"
Write-Host "Test video: $(Join-Path $ShareDir $TestName)"
Write-Host 'Open a NEW Claude/Codex conversation so it loads the new instructions.'
Write-Host 'Example: hostrun -C /workspace/code ffmpeg -version'
