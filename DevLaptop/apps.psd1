# winget package IDs. Install-DevLaptop.ps1 installs Dev; add -Extras for the rest.
# No games, launchers, or MSI / NVIDIA / SteelSeries / Razer tools belong here.
@{
    Dev = @(
        'Git.Git'
        'GitHub.GitHubDesktop'
        'Microsoft.VisualStudioCode'
        'Anysphere.Cursor'
        'Google.Antigravity'
        'Anthropic.ClaudeCode'
        'Anthropic.Claude'
        'Docker.DockerDesktop'
        'Hashicorp.Terraform'
        'Python.Python.3.13'
        'Postman.Postman'
        'wez.wezterm'
        'Mobatek.MobaXterm'
        'Obsidian.Obsidian'
        'Tailscale.Tailscale'
        'OpenVPNTechnologies.OpenVPN'
        'Bitwarden.Bitwarden'
        'Nextcloud.NextcloudDesktop'
        '7zip.7zip'
        'Lenovo.SystemUpdate'
    )
    Extras = @(
        'Google.Chrome'
        'Brave.Brave'
        'Google.GoogleDrive'
        'Notion.Notion'
        'ShareX.ShareX'
        'TheDocumentFoundation.LibreOffice'
        'KiCad.KiCad'
        'FreeCAD.FreeCAD'
        'Proton.ProtonVPN'
        'SoftDeluxe.FreeDownloadManager'
        'Spotify.Spotify'
    )
}
