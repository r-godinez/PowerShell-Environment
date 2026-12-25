<#
.SYNOPSIS
Run on the OLD laptop. Checks every git repo for work that is not on GitHub,
then copies app profiles and WSL into a private bundle on a USB drive.

.EXAMPLE
.\Export-DevProfile.ps1 -CheckOnly
Only reports on the git repos. Copies nothing.

.EXAMPLE
.\Export-DevProfile.ps1 -Destination E:\DevBundle -IncludeSshKeys

.NOTES
The bundle holds hostnames, VPN profiles, a full copy of WSL and, if you ask
for them, private SSH keys. Keep it off git and cloud folders, and delete it
when the new laptop works. Nothing on this laptop is changed.
#>
[CmdletBinding()]
param(
    [string]$Destination,
    [switch]$IncludeSshKeys,
    [switch]$SkipWsl,
    [switch]$CheckOnly
)
$ErrorActionPreference = 'Stop'
$env:WSL_UTF8 = '1'

# Windows PowerShell turns redirected stderr into a fatal error under 'Stop'.
function Invoke-Quiet([string]$Exe, [string[]]$Arguments) {
    $ErrorActionPreference = 'Continue'
    & $Exe @Arguments 2>$null
}

function Get-RepoReport([string]$Path) {
    $git = @('--no-optional-locks', '-C', $Path)
    $changed = @(Invoke-Quiet git ($git + @('status', '--porcelain')))
    if ($LASTEXITCODE -ne 0) {
        return [pscustomobject]@{ Repo = $Path; Changed = '?'; Unpushed = '?'; Stashes = '?'; Note = 'git could not read this repo' }
    }
    $unpushed = @(Invoke-Quiet git ($git + @('log', 'HEAD', '--branches', '--not', '--remotes', '--format=%h')))
    $stashes = @(Invoke-Quiet git ($git + @('stash', 'list')))
    $note = ''
    foreach ($state in 'rebase-merge', 'rebase-apply', 'MERGE_HEAD') {
        if (Test-Path -LiteralPath (Join-Path $Path ".git\$state")) { $note = 'stuck partway through a rebase or merge' }
    }
    [pscustomobject]@{ Repo = $Path; Changed = $changed.Count; Unpushed = $unpushed.Count; Stashes = $stashes.Count; Note = $note }
}

# --- 1. Git repos ----------------------------------------------------------
Write-Host "`n[1/3] Looking for git work that is not on GitHub..." -ForegroundColor Cyan
$skip = 'AppData', 'Nextcloud', 'Saved Games'   # Nextcloud holds copies; reading them would download files
$roots = Get-ChildItem -LiteralPath $HOME -Directory -Force |
    Where-Object { $_.Name -notlike '.*' -and $skip -notcontains $_.Name }
$repos = @(foreach ($root in $roots) {
    if (Test-Path -LiteralPath (Join-Path $root.FullName '.git')) { $root.FullName; continue }
    Get-ChildItem -LiteralPath $root.FullName -Directory -Force -Recurse -Depth 5 -Filter '.git' -ErrorAction SilentlyContinue |
        ForEach-Object { Split-Path -Parent $_.FullName }
})
$report = @($repos | ForEach-Object { Get-RepoReport $_ })
foreach ($r in $report) {
    $clean = "$($r.Changed)$($r.Unpushed)$($r.Stashes)" -eq '000' -and -not $r.Note
    $text = if ($clean) { 'OK' } else { "$($r.Changed) changed file(s), $($r.Unpushed) unpushed commit(s), $($r.Stashes) stash(es)" }
    if ($r.Note) { $text += " - $($r.Note)" }
    Write-Host "  $($r.Repo)`n      $text" -ForegroundColor $(if ($clean) { 'Gray' } else { 'Yellow' })
}
$risky = @($report | Where-Object { "$($_.Changed)$($_.Unpushed)$($_.Stashes)" -ne '000' -or $_.Note })
if ($risky.Count) {
    Write-Host "$($risky.Count) repo(s) have work that exists only on this laptop. Commit and push it before you wipe or retire this laptop." -ForegroundColor Yellow
} else { Write-Host 'Everything is pushed (as of each repo''s last fetch).' -ForegroundColor Green }
if ($CheckOnly) { return }

# --- 2. App profiles -------------------------------------------------------
if (-not $Destination) { throw 'Say where the bundle goes, for example: -Destination E:\DevBundle' }
$Destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
if ($Destination -match '[\\/](OneDrive|Nextcloud|Google Drive|My Drive)([\\/ ]|$)') { throw 'That is a cloud folder. The bundle is private; use a USB drive.' }
for ($dir = $Destination; $dir; $dir = Split-Path -Parent $dir) {
    if (Test-Path -LiteralPath (Join-Path $dir '.git')) { throw "$dir is a git repo. The bundle is private; use a USB drive." }
}
if (Test-Path -LiteralPath (Join-Path $Destination 'manifest.json')) { throw "$Destination already has a bundle. Delete it or pick another folder." }

Write-Host "`n[2/3] Copying app profiles..." -ForegroundColor Cyan
$items = (Import-PowerShellDataFile (Join-Path $PSScriptRoot 'profiles.psd1')).Items
foreach ($item in $items) {
    if ($item.CloseFirst -and (Get-Process -Name $item.CloseFirst -ErrorAction SilentlyContinue)) {
        throw "Close $($item.CloseFirst.Trim('*')) first. It saves its settings when it closes."
    }
}
New-Item -ItemType Directory -Force -Path $Destination | Out-Null
foreach ($item in $items) {
    $source = [Environment]::ExpandEnvironmentVariables($item.Path)
    if (-not (Test-Path -LiteralPath $source)) { continue }
    $target = Join-Path $Destination $item.Bundle
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
    Copy-Item -LiteralPath $source -Destination $target -Recurse
    Write-Host "  $($item.Name)"
}
$sshDir = Join-Path $HOME '.ssh'
if ($IncludeSshKeys) {
    if (Test-Path -LiteralPath $sshDir) {
        Copy-Item -LiteralPath $sshDir -Destination (Join-Path $Destination 'ssh') -Recurse
        Write-Host '  SSH keys (private: anyone with this drive can use them)' -ForegroundColor Yellow
    }
} else { Write-Host '  SSH keys NOT copied. Add -IncludeSshKeys, or make a new key on the new laptop.' -ForegroundColor Yellow }

# Remember where each repo came from, so the new laptop can clone them all.
$clones = @(foreach ($repo in $repos) {
    if ($repo -match '[\\/]OneDrive[\\/]') { continue }   # OneDrive brings these over itself
    $url = Invoke-Quiet git @('-C', $repo, 'remote', 'get-url', 'origin')
    if (-not $url) { continue }
    $hooks = Invoke-Quiet git @('-C', $repo, 'config', '--local', 'core.hooksPath')
    @{ Folder = $repo.Substring($HOME.Length + 1); Url = ($url -replace '://[^/@]+@', '://'); HooksPath = "$hooks" }
})

# --- 3. WSL ----------------------------------------------------------------
$distros = @()
if ($SkipWsl) { Write-Host "`n[3/3] Skipping WSL. Anything that exists only inside WSL stays behind." -ForegroundColor Yellow }
else {
    Write-Host "`n[3/3] Exporting WSL..." -ForegroundColor Cyan
    $names = @(Invoke-Quiet wsl @('--list', '--quiet') | ForEach-Object { ($_ -replace "`0", '').Trim() } |
        Where-Object { $_ -and $_ -notlike 'docker-desktop*' })
    if ($names.Count) {
        $drive = New-Object System.IO.DriveInfo ([System.IO.Path]::GetPathRoot($Destination))
        if ($drive.DriveFormat -like 'FAT*') { throw 'This drive is FAT32, which cannot hold files over 4 GB. Reformat it as exFAT or NTFS, or use -SkipWsl.' }
        $disks = @(Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA 'wsl'), (Join-Path $env:LOCALAPPDATA 'Packages\*Ubuntu*\LocalState') -Filter 'ext4.vhdx' -Recurse -ErrorAction SilentlyContinue)
        $need = ($disks | Measure-Object Length -Sum).Sum
        if ($drive.AvailableFreeSpace -lt $need) { throw ('WSL may need up to {0:N0} GB and this drive has {1:N0} GB free.' -f ($need / 1GB), ($drive.AvailableFreeSpace / 1GB)) }
        Write-Host "  This stops $($names -join ', '). Save your work and close anything running there."
        if ((Read-Host '  Type Y to continue') -notmatch '^\s*y(es)?\s*$') { throw 'Stopped before the WSL export. Delete the bundle folder before you run this again.' }
    }
    foreach ($name in $names) {
        $user = "$(Invoke-Quiet wsl @('-d', $name, '-e', 'whoami'))".Trim()
        $tar = Join-Path $Destination "WSL\$name.tar"
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $tar) | Out-Null
        Write-Host "  Exporting $name. This can take several minutes..."
        & wsl --terminate $name | Out-Null
        & wsl --export $name $tar | Out-Host
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $tar)) { throw "WSL export of $name failed." }
        $distros += @{ Name = $name; User = $user; Bytes = (Get-Item -LiteralPath $tar).Length }
    }
}

# Written last: the installer only accepts a bundle that finished.
@{ User = $env:USERNAME; Repos = $clones; Distros = $distros } | ConvertTo-Json -Depth 4 |
    Set-Content -LiteralPath (Join-Path $Destination 'manifest.json') -Encoding UTF8
Write-Host "`nBundle ready: $Destination" -ForegroundColor Green
Write-Host 'It is private. Do not upload it, and delete it once the new laptop works.'
