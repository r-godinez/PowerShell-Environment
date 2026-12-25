<#
.SYNOPSIS
Run on the NEW laptop, in a normal (not administrator) PowerShell window.
Installs the dev apps and VS Code extensions, then restores the private bundle.
Safe to run again: it skips what is already done. To restore settings a second
time, delete %LOCALAPPDATA%\DevLaptop\restored.txt first.

.EXAMPLE
.\Install-DevLaptop.ps1 -AppsOnly
Installs the apps and nothing else.

.EXAMPLE
.\Install-DevLaptop.ps1 -Bundle E:\DevBundle

.EXAMPLE
.\Install-DevLaptop.ps1 -Bundle E:\DevBundle -Extras

.EXAMPLE
.\Install-DevLaptop.ps1 -Bundle E:\DevBundle -Preview
Shows what would happen and changes nothing.
#>
[CmdletBinding()]
param(
    [string]$Bundle,
    [switch]$Extras,
    [switch]$SkipApps,
    [switch]$AppsOnly,
    [switch]$Preview
)
$ErrorActionPreference = 'Stop'
$env:WSL_UTF8 = '1'
$problems = @()

function Invoke-Quiet([string]$Exe, [string[]]$Arguments) {
    $ErrorActionPreference = 'Continue'
    & $Exe @Arguments 2>$null
}
function Update-SessionPath {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}
function Show-Summary {
    Write-Host ''
    if ($problems.Count) {
        Write-Host 'Still to do:' -ForegroundColor Yellow
        $problems | ForEach-Object { Write-Host "  - $_" }
    } elseif ($Preview) { Write-Host 'Preview only. Nothing was changed.' }
    else { Write-Host 'Done. Open a new PowerShell window to pick everything up.' -ForegroundColor Green }
}

$system = Get-CimInstance Win32_ComputerSystem
if ($system.Manufacturer -match 'Micro-Star|^MSI' -and -not $Preview) { throw 'This is the old MSI laptop. Run this on the new one, or add -Preview.' }
if (-not $Preview) {
    $me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if ($me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Use a normal PowerShell window, not administrator. Windows asks when an app needs approval.' }
}
$manifest = $null
if ($Bundle) {
    $manifestFile = Join-Path $Bundle 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifestFile)) { throw "No finished bundle in $Bundle. Run Export-DevProfile.ps1 on the old laptop first." }
    $manifest = Get-Content -LiteralPath $manifestFile -Raw | ConvertFrom-Json
}
Write-Host "Laptop: $($system.Manufacturer) $($system.Model)"

# --- 1. Apps ---------------------------------------------------------------
Write-Host "`n[1/5] Apps" -ForegroundColor Cyan
if ($SkipApps) { Write-Host '  Skipped.' }
else {
    $apps = Import-PowerShellDataFile (Join-Path $PSScriptRoot 'apps.psd1')
    $ids = $apps.Dev
    if ($Extras) { $ids += $apps.Extras }
    foreach ($id in $ids) {
        if ($Preview) { Write-Host "  Would install $id"; continue }
        Invoke-Quiet winget @('list', '--id', $id, '--exact', '--accept-source-agreements') | Out-Null
        if ($LASTEXITCODE -eq 0) { Write-Host "  Already installed: $id"; continue }
        Write-Host "  Installing $id..."
        & winget install --id $id --exact --source winget --silent --accept-package-agreements --accept-source-agreements | Out-Host
        if ($LASTEXITCODE -ne 0) { $problems += "$id did not install (code $LASTEXITCODE)." }
    }
    if (-not $Preview) { Update-SessionPath }
}
if ($AppsOnly) { Show-Summary; return }

# --- 2. VS Code extensions -------------------------------------------------
Write-Host "`n[2/5] VS Code extensions" -ForegroundColor Cyan
$extensions = @(Get-Content (Join-Path $PSScriptRoot 'vscode-extensions.txt') | Where-Object { $_ -and $_ -notlike '#*' })
if ($Preview) { Write-Host "  Would install $($extensions.Count) extensions" }
elseif (-not (Get-Command code -ErrorAction SilentlyContinue)) { $problems += 'VS Code was not found, so no extensions were installed. Open a new window and run this again.' }
else {
    $have = @(Invoke-Quiet code @('--list-extensions'))
    foreach ($extension in ($extensions | Where-Object { $have -notcontains $_ })) {
        Invoke-Quiet code @('--install-extension', $extension) | Out-Null
        if ($LASTEXITCODE -eq 0) { Write-Host "  $extension" } else { $problems += "VS Code extension $extension did not install." }
    }
}

# --- 3. PowerShell profile -------------------------------------------------
Write-Host "`n[3/5] PowerShell functions" -ForegroundColor Cyan
$loader = Join-Path (Split-Path -Parent $PSScriptRoot) 'CustomFunctions.ps1'
$line = ". `"$loader`""
$current = if (Test-Path -LiteralPath $PROFILE) { @(Get-Content -LiteralPath $PROFILE) } else { @() }
if ($current -contains $line) { Write-Host '  Already loaded from your profile.' }
elseif ($Preview) { Write-Host "  Would load $loader from $PROFILE" }
else {
    if (-not (Test-Path -LiteralPath $PROFILE)) { New-Item -ItemType File -Force -Path $PROFILE | Out-Null }
    Add-Content -LiteralPath $PROFILE -Value "`r`n$line"
    if ((Get-ExecutionPolicy -Scope CurrentUser) -in 'Undefined', 'Restricted') {
        try { Set-ExecutionPolicy RemoteSigned -Scope CurrentUser -Force } catch { $problems += "Could not allow local scripts to run: $($_.Exception.Message)" }
    }
    Write-Host '  Added to your profile, and local scripts are allowed to run for your account.'
}

# --- 4. Private bundle: settings, keys, repos ------------------------------
Write-Host "`n[4/5] Your settings and repos" -ForegroundColor Cyan
if (-not $manifest) { Write-Host '  No -Bundle given, skipping.' }
else {
    if ($manifest.User -ne $env:USERNAME) { $problems += "Your Windows user name was '$($manifest.User)' and is now '$env:USERNAME'. Fix C:\Users\$($manifest.User) paths in MobaXterm's local shell sessions." }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    # Settings are restored once, so a second run never undoes changes made on this laptop.
    $doneFile = Join-Path $env:LOCALAPPDATA 'DevLaptop\restored.txt'
    $done = if (Test-Path -LiteralPath $doneFile) { @(Get-Content -LiteralPath $doneFile) } else { @() }
    $items = (Import-PowerShellDataFile (Join-Path $PSScriptRoot 'profiles.psd1')).Items
    if ((Test-Path -LiteralPath (Join-Path $Bundle 'ssh'))) { $items += @{ Name = 'SSH keys'; Bundle = 'ssh'; Path = '%USERPROFILE%\.ssh' } }
    foreach ($item in $items) {
        $source = Join-Path $Bundle $item.Bundle
        if (-not (Test-Path -LiteralPath $source)) { continue }
        $target = [Environment]::ExpandEnvironmentVariables($item.Path)
        if ($done -contains $item.Name) { Write-Host "  Already restored: $($item.Name)"; continue }
        if ($item.Bundle -like '*.wslconfig' -and $system.TotalPhysicalMemory -lt 12GB) { $problems += 'Skipped .wslconfig: it gives WSL 8 GB, too much for this laptop''s memory.'; continue }
        if ($Preview) { Write-Host "  Would restore $($item.Name) to $target"; continue }
        if ($item.CloseFirst -and (Get-Process -Name $item.CloseFirst -ErrorAction SilentlyContinue)) { $problems += "Skipped $($item.Name): close the app and run this again."; continue }
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
        if (Test-Path -LiteralPath $target -PathType Container) {
            Copy-Item -LiteralPath $target -Destination "$target.bak-$stamp" -Recurse
            Get-ChildItem -LiteralPath $source -Force | Copy-Item -Destination $target -Recurse -Force
        } else {
            if (Test-Path -LiteralPath $target) { Copy-Item -LiteralPath $target -Destination "$target.bak-$stamp" }
            Copy-Item -LiteralPath $source -Destination $target -Recurse -Force
        }
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $doneFile) | Out-Null
        Add-Content -LiteralPath $doneFile -Value $item.Name
        Write-Host "  Restored $($item.Name)"
    }
    foreach ($repo in $manifest.Repos) {
        $target = Join-Path $HOME $repo.Folder
        if (Test-Path -LiteralPath $target) { Write-Host "  Already here: $($repo.Folder)"; continue }
        if ($Preview) { Write-Host "  Would clone $($repo.Url) to $target"; continue }
        Write-Host "  Cloning $($repo.Folder) (sign in to GitHub if a window opens)..."
        & git clone $repo.Url $target | Out-Host
        if ($LASTEXITCODE -ne 0) { $problems += "Could not clone $($repo.Url)."; continue }
        if ($repo.HooksPath) { & git -C $target config core.hooksPath $repo.HooksPath }
    }
}

# --- 5. WSL ----------------------------------------------------------------
Write-Host "`n[5/5] WSL" -ForegroundColor Cyan
if (-not $manifest -or -not $manifest.Distros) { Write-Host '  No WSL export in the bundle, skipping.' }
elseif ($Preview) { foreach ($d in $manifest.Distros) { Write-Host "  Would import $($d.Name) with default user $($d.User)" } }
else {
    Invoke-Quiet wsl @('--status') | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host '  Installing WSL (approve the Windows prompt)...'
        & wsl --install --no-distribution | Out-Host
        $problems += 'WSL was just installed. Restart, then run this same command again to import your Linux files.'
    } else {
        $registered = @(Invoke-Quiet wsl @('--list', '--quiet') | ForEach-Object { ($_ -replace "`0", '').Trim() })
        foreach ($d in $manifest.Distros) {
            if ($registered -contains $d.Name) { Write-Host "  Already here: $($d.Name)"; continue }
            $tar = Join-Path $Bundle "WSL\$($d.Name).tar"
            if (-not (Test-Path -LiteralPath $tar) -or (Get-Item -LiteralPath $tar).Length -ne $d.Bytes) { $problems += "$tar is missing or incomplete."; continue }
            $home2 = Join-Path $env:LOCALAPPDATA "wsl\$($d.Name)"
            New-Item -ItemType Directory -Force -Path $home2 | Out-Null
            Write-Host "  Importing $($d.Name). This can take several minutes..."
            & wsl --import $d.Name $home2 $tar --version 2 | Out-Host
            if ($LASTEXITCODE -ne 0) { $problems += "WSL import of $($d.Name) failed."; continue }
            if ($d.User -and $d.User -ne 'root') {
                # An imported distro starts as root unless wsl.conf names a user.
                $fix = @'
f=/etc/wsl.conf; touch "$f"
if grep -qE '^[[:space:]]*default[[:space:]]*=' "$f"; then exit 0; fi
if grep -qE '^\[user\]' "$f"; then sed -i '/^\[user\]/a default=@USER@' "$f"
else printf '\n[user]\ndefault=@USER@\n' >> "$f"; fi
'@
                $fix = ($fix -replace "`r", '').Replace('@USER@', $d.User)
                $code = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($fix))
                & wsl -d $d.Name -u root -e bash -c "echo $code | base64 -d | bash"
                if ($LASTEXITCODE -ne 0) { $problems += "$($d.Name) will open as root. Set the default user to $($d.User) in /etc/wsl.conf." }
                & wsl --terminate $d.Name | Out-Null
            }
            Write-Host "  Imported $($d.Name)"
        }
    }
}

Show-Summary
