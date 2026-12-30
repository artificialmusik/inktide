<#
.SYNOPSIS
  Downloads the latest release of each program this setup uses, straight from its own GitHub.
  Nothing is run or installed. Each file is checked against the checksum GitHub publishes.
.EXAMPLE
  pwsh -File .\get-apps.ps1                      # into Downloads\yasb-desktop-apps
  pwsh -File .\get-apps.ps1 -List                # only show versions, files and sizes
#>
param([string]$To = "$env:USERPROFILE\Downloads\yasb-desktop-apps", [switch]$List)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$head = @{ 'User-Agent' = 'yasb-desktop'; Accept = 'application/vnd.github+json' }

$apps = @(
    @{ Name = 'YASB 3 (development build)'; Repo = 'amnweb/yasb'; Tag = 'tags/dev'; File = 'yasb-dev-x64\.msi$' }
    @{ Name = 'Astur'; Repo = 'Page011/Astur'; File = '^Astur-Setup-.*\.exe$' }
    @{ Name = 'Frame'; Repo = 'aliumutidiz/frame-rust'; File = 'win64-portable\.zip$' }
    @{ Name = 'Argus'; Repo = 'Ray-lea/Argus'; File = '_x64-setup\.exe$' }
    @{ Name = 'rustyfiles'; Repo = 'gelenmedya/rustyfiles'; File = '^rustyfiles-win(-x64)?-Setup\.exe$' }
    @{ Name = 'Windhawk'; Repo = 'ramensoftware/windhawk'; File = '^windhawk_setup\.exe$' }
)
if (-not $List) { New-Item -ItemType Directory -Force $To | Out-Null }
$got = foreach ($app in $apps) {
    try {
        $which = if ($app.Tag) { $app.Tag } else { 'latest' }
        $release = Invoke-RestMethod "https://api.github.com/repos/$($app.Repo)/releases/$which" -Headers $head
        $asset = $release.assets | Where-Object name -match $app.File | Select-Object -First 1
        if (-not $asset) { throw "no file matching $($app.File) in $($release.tag_name)" }
        $version = if ($app.Tag) { "$($release.tag_name) $(([datetime]$release.published_at).ToString('yyyy-MM-dd'))" } else { $release.tag_name }
        $sha = ''; $check = 'not downloaded'
        if (-not $List) {
            $path = Join-Path $To $asset.name
            Invoke-WebRequest $asset.browser_download_url -OutFile $path -Headers @{ 'User-Agent' = 'yasb-desktop' }
            $sha = (Get-FileHash $path -Algorithm SHA256).Hash.ToLower()
            $check = if (-not $asset.digest) { 'no published checksum' }
                     elseif ($asset.digest -eq "sha256:$sha") { 'matches' }
                     else { Remove-Item $path; 'MISMATCH, file deleted' }
        }
        [pscustomobject]@{ Program = $app.Name; Version = $version; File = $asset.name; MB = [math]::Round($asset.size / 1MB, 1); Checksum = $check; SHA256 = $sha; Source = "https://github.com/$($app.Repo)" }
    } catch {
        Write-Warning "$($app.Name): $($_.Exception.Message)"
    }
}
$got | Format-Table Program, Version, File, MB, Checksum -AutoSize | Out-String -Width 160
if (-not $List) { $got | ConvertTo-Json | Set-Content (Join-Path $To 'versions.json'); "Saved in $To. Nothing was run; install the ones you want yourself." }
