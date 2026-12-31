<#
.SYNOPSIS
  Copies this desktop setup onto a Windows 11 PC that already has YASB 3.
.EXAMPLE
  pwsh -File .\install.ps1 -Preview .\preview      # write the files to a folder; change nothing
.EXAMPLE
  pwsh -File .\install.ps1 -SecondScreen AW2726DM -Astur
#>
param(
    [string]$Preview,          # only write the files into this folder
    [string]$SecondScreen,     # your second monitor's name, for its own bar
    [string]$ShareServer,      # a file server to watch; left off the bar when empty
    [switch]$Astur,            # also copy the Astur tiling settings
    [switch]$BuildHelper       # build the helper from source (needs Rust) instead of downloading it
)
$ErrorActionPreference = 'Stop'
$repo = $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding $false
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$target = if ($Preview) { Join-Path (New-Item -ItemType Directory -Force $Preview).FullName 'yasb' } else { "$env:USERPROFILE\.config\yasb" }
$asturTarget = if ($Preview) { Join-Path (Resolve-Path $Preview).Path 'astur' } else { "$env:APPDATA\Astur" }

function Copy-Tree($from, $to) {
    Get-ChildItem $from -Recurse -File | ForEach-Object {
        $dest = Join-Path $to $_.FullName.Substring($from.Length + 1)
        New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
        if ($_.Extension -notmatch '^\.(qml|json|ps1|yaml|css|conf)$') { Copy-Item -LiteralPath $_.FullName $dest -Force; return }
        $text = [IO.File]::ReadAllText($_.FullName)
        $text = $text.Replace('{{HOME_FWD}}', $env:USERPROFILE.Replace('\', '/')).Replace('{{HOME_ESC}}', $env:USERPROFILE.Replace('\', '\\')).Replace('{{HOME}}', $env:USERPROFILE)
        if ($SecondScreen) { $text = $text.Replace('SECOND_SCREEN_NAME', $SecondScreen) }
        if ($ShareServer) { $text = $text.Replace('{{SHARE_SERVER}}', $ShareServer) }
        elseif ($_.Name -eq 'config.yaml') { $text = $text.Replace('FileShare, ', '') }
        [IO.File]::WriteAllText($dest, $text, $utf8)
    }
}

# Whatever is there now is kept beside it
if (-not $Preview) {
    foreach ($dir in @($target) + @(if ($Astur) { $asturTarget })) {
        if (Test-Path $dir) { Copy-Item $dir "$dir.before-kit-$stamp" -Recurse; "Kept a copy: $dir.before-kit-$stamp" }
    }
}
Copy-Tree (Join-Path $repo 'yasb') $target
if ($Astur) { Copy-Tree (Join-Path $repo 'astur') $asturTarget }

# The helper program. The ready-built copy comes from this repository's releases, and each file must match the
# checksum GitHub publishes for it. -BuildHelper, or a failed download, builds it from helper\ instead.
function Get-Helper {
    $ProgressPreference = 'SilentlyContinue'
    $head = @{ 'User-Agent' = 'inktide'; Accept = 'application/vnd.github+json' }
    $release = (Invoke-RestMethod 'https://api.github.com/repos/artificialmusik/inktide/releases' -Headers $head) |
        Where-Object { -not $_.draft -and -not $_.prerelease -and $_.assets.name -contains 'yasb-query.exe' } |
        Select-Object -First 1
    if (-not $release) { throw 'no release has the helper' }
    $temp = Join-Path ([IO.Path]::GetTempPath()) "inktide-helper-$stamp"
    New-Item -ItemType Directory -Force $temp | Out-Null
    try {
        foreach ($name in 'yasb-panel.exe', 'yasb-query.exe') {
            $asset = $release.assets | Where-Object name -eq $name
            if (-not $asset.digest) { throw "$name has no published checksum" }
            Invoke-WebRequest $asset.browser_download_url -OutFile "$temp\$name" -Headers @{ 'User-Agent' = 'inktide' }
            if ("sha256:$((Get-FileHash "$temp\$name" -Algorithm SHA256).Hash)" -ne $asset.digest) { throw "$name does not match its checksum" }
        }
        Copy-Item "$temp\yasb-panel.exe", "$temp\yasb-query.exe" $target -Force
    } finally { Remove-Item $temp -Recurse -Force }
    "Helper: downloaded $($release.tag_name), checksums match."
    "Note: the helper is not code-signed, so your antivirus may flag or remove it. -BuildHelper builds it from source instead."
}

$haveHelper = $false
if (-not $BuildHelper) {
    try { Get-Helper; $haveHelper = $true }
    catch { Write-Warning "The ready-built helper could not be used ($($_.Exception.Message)). Building it instead." }
}

if ($haveHelper) {
    # nothing to build
} elseif (Get-Command cargo -ErrorAction SilentlyContinue) {
    $env:RUSTFLAGS = "--remap-path-prefix=$env:USERPROFILE=~"
    cargo build --release --manifest-path "$repo\helper\Cargo.toml"
    if ($LASTEXITCODE) { throw 'The helper did not build.' }
    $built = "$repo\helper\target\release\yasb-panel.exe"
    Copy-Item $built "$target\yasb-panel.exe" -Force
    # A console copy for repeated checks, so the mouse pointer does not flicker
    python "$repo\helper\make-query-exe.py" $built "$target\yasb-query.exe"
    if ($LASTEXITCODE) { Copy-Item $built "$target\yasb-query.exe" -Force; Write-Warning 'Python not found: the pointer may flicker while the bar checks readings.' }
} else {
    Write-Warning 'The helper was not installed: the download did not work and Rust (cargo) is not installed. Readings and drop-downs that use it stay empty. Run the installer again, or see docs/INSTALL.md.'
}
"Files written to $target. Restart YASB. Then read docs/INSTALL.md, 'After installing'."
