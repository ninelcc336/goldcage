param([string]$ExplicitPath = '')
$ErrorActionPreference = 'Stop'
if ($ExplicitPath) {
    if (-not (Test-Path -LiteralPath $ExplicitPath -PathType Leaf)) { throw "Blender executable not found: $ExplicitPath" }
    return [IO.Path]::GetFullPath($ExplicitPath)
}
$Command = Get-Command blender.exe -ErrorAction SilentlyContinue
if ($Command) { return $Command.Source }
$UninstallPaths = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
$Candidates = @(Get-ItemProperty -Path $UninstallPaths -ErrorAction SilentlyContinue |
    Where-Object { $_.DisplayName -match '^Blender' -and $_.InstallLocation } |
    ForEach-Object { Join-Path $_.InstallLocation 'blender.exe' })
$Candidates += @(Get-ChildItem -Path (Join-Path $env:ProgramFiles 'Blender Foundation\*\blender.exe') -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | ForEach-Object FullName)
foreach ($Candidate in $Candidates) {
    if (Test-Path -LiteralPath $Candidate -PathType Leaf) { return $Candidate }
}
