# Dev laptop migration

Moves a Windows dev setup to a new laptop. Apps come from winget and code comes from GitHub, so nothing gaming-related comes along.

**This repo is public.** App lists and scripts live here. Hostnames, SSH keys, VPN profiles and app settings go in a private bundle on a USB drive, never in git.

## On the old laptop

```powershell
cd $HOME\Scripts\DevLaptop
powershell -NoProfile -ExecutionPolicy Bypass -File .\Export-DevProfile.ps1 -CheckOnly
```

Commit and push whatever it lists. If GitHub rejects a push with GH007, set your GitHub noreply address first (github.com/settings/emails): the bundle carries your Git config, so the new laptop inherits it.

Then close MobaXterm, plug in a USB drive (exFAT or NTFS) and run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Export-DevProfile.ps1 -Destination E:\DevBundle -IncludeSshKeys
```

The bundle includes a full copy of WSL. `-SkipWsl` leaves it out; leave off `-IncludeSshKeys` if you would rather make new keys.

## On the new laptop

Start from its own clean Windows 11. In a normal PowerShell window:

```powershell
winget install --id Git.Git --exact
```

Open a new window, then:

```powershell
git clone https://github.com/r-godinez/PowerShell-Environment.git $HOME\Scripts
cd $HOME\Scripts\DevLaptop
powershell -NoProfile -ExecutionPolicy Bypass -File .\Install-DevLaptop.ps1 -Bundle E:\DevBundle -Preview
powershell -NoProfile -ExecutionPolicy Bypass -File .\Install-DevLaptop.ps1 -Bundle E:\DevBundle
```

For just the apps, use `-AppsOnly` instead of `-Bundle`. No USB drive or bundle is needed.

Add `-Extras` for browsers, LibreOffice, KiCad, FreeCAD and similar. If it installs WSL, restart and run the last command again.

Do not run `Setup-Environment.ps1` on the new laptop. It rewrites the function files from its own older copies.

## Sign in or set up by hand

- Tailscale, Docker Desktop, Bitwarden, Nextcloud, OneDrive, GitHub Desktop, Cursor and Claude
- MobaXterm: sessions come over, but saved passwords do not. They are stored in the old laptop's registry.
- Docker images and volumes: pull or rebuild them. Export any volume you need first.

Delete the bundle once everything works.

## Files

| File | Purpose |
|---|---|
| `Export-DevProfile.ps1` | Old laptop: checks repos, builds the private bundle |
| `Install-DevLaptop.ps1` | New laptop: installs apps, restores the bundle, clones repos |
| `apps.psd1` | winget apps, split into Dev and Extras |
| `vscode-extensions.txt` | VS Code extensions |
| `profiles.psd1` | Which settings the bundle carries |
