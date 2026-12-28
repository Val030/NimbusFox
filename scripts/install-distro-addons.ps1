[CmdletBinding()]
param(
    [string]$SourceRepo = '',
    [string]$Profile = ''
)

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$browserRoot = Split-Path -Parent $scriptDir
$projectRoot = Split-Path -Parent $browserRoot
if ([string]::IsNullOrWhiteSpace($SourceRepo)) {
    $SourceRepo = Join-Path $projectRoot 'mozilla-source\firefox'
}
$vendorDir = Join-Path $browserRoot 'vendor\addons'
$distDir = Join-Path $SourceRepo 'obj-artifact-build\dist\bin'
$destDir = Join-Path $distDir 'distribution\extensions'

$bundledAddons = @(
    @{
        Id = 'uBlock0@raymondhill.net'
        Version = '1.77.4'
        Sha256 = '5ffd52b863d5a02a639423e90252f7a7f8866c5599e360970f4d1f69dfc4b74a'
        Url = 'https://addons.mozilla.org/firefox/downloads/file/5316374/ublock_origin-1.77.4.xpi'
    },
    @{
        Id = 'ru@dictionaries.addons.mozilla.org'
        Version = '0.4.5.2resigned1'
        Sha256 = '1aff851a43ebfd0740a1f0d4ab354ea770e813144f288e6270efdd031a550283'
        Url = 'https://addons.mozilla.org/firefox/downloads/file/4270210/russian_spellchecking_dic_3703-0.4.5.2resigned1.xpi'
    },
    @{
        Id = 'vot-ext-store@firefox'
        Version = '1.12.10'
        Sha256 = 'c16dbdc9379c5dde2c04740568272f9acc8d2d498a458992ee1b937c16b8ac24'
        Url = 'https://addons.mozilla.org/firefox/downloads/file/5291049/voice_over_translation-1.12.10.xpi'
    }
)

function Get-XpiInfo([string]$Path) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [System.IO.Compression.ZipFile]::OpenRead($Path)
    try {
        $entry = $zip.GetEntry('manifest.json')
        if (-not $entry) {
            throw "manifest.json not found in $Path"
        }
        $reader = New-Object System.IO.StreamReader($entry.Open(), [System.Text.Encoding]::UTF8)
        try {
            $manifest = $reader.ReadToEnd() | ConvertFrom-Json
        } finally {
            $reader.Dispose()
        }
        $id = $manifest.browser_specific_settings.gecko.id
        if (-not $id) {
            $id = $manifest.applications.gecko.id
        }
        return [pscustomobject]@{
            Id = [string]$id
            Version = [string]$manifest.version
        }
    } finally {
        $zip.Dispose()
    }
}

function Get-FileSha256([string]$Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function ConvertTo-ComparableVersion([string]$Version) {
    $match = [regex]::Match($Version, '^\d+(?:\.\d+)*')
    if (-not $match.Success) {
        return [version]'0.0'
    }
    $parts = @($match.Value -split '\.')
    while ($parts.Count -lt 4) {
        $parts += '0'
    }
    return [version]($parts -join '.')
}

if (-not (Test-Path -LiteralPath $SourceRepo -PathType Container)) {
    throw "Source repo not found: $SourceRepo"
}
if (-not (Test-Path -LiteralPath $vendorDir -PathType Container)) {
    throw "Vendor add-ons directory not found: $vendorDir"
}

New-Item -ItemType Directory -Force -Path $destDir | Out-Null

foreach ($addon in $bundledAddons) {
    $vendorPath = Join-Path $vendorDir ($addon.Id + '.xpi')
    if (-not (Test-Path -LiteralPath $vendorPath -PathType Leaf)) {
        Write-Host "Downloading $($addon.Id) $($addon.Version)..."
        $tmpPath = $vendorPath + '.tmp'
        Invoke-WebRequest -Uri $addon.Url -OutFile $tmpPath -UseBasicParsing
        Move-Item -LiteralPath $tmpPath -Destination $vendorPath -Force
    }

    $hash = Get-FileSha256 $vendorPath
    if ($hash -ne $addon.Sha256) {
        throw "SHA-256 mismatch for $vendorPath`: got $hash, expected $($addon.Sha256)"
    }
    $info = Get-XpiInfo $vendorPath
    if ($info.Id -ne $addon.Id -or $info.Version -ne $addon.Version) {
        throw "Unexpected manifest in $vendorPath`: id=$($info.Id), version=$($info.Version)"
    }

    $destPath = Join-Path $destDir ($addon.Id + '.xpi')
    if ((Test-Path -LiteralPath $destPath -PathType Leaf) -and ((Get-FileSha256 $destPath) -eq $hash)) {
        Write-Host "Distribution add-on up to date: $($addon.Id) $($addon.Version)"
    } else {
        Copy-Item -LiteralPath $vendorPath -Destination $destPath -Force
        Write-Host "Installed distribution add-on: $($addon.Id) $($addon.Version)"
    }

    if ([string]::IsNullOrWhiteSpace($Profile) -or -not (Test-Path -LiteralPath $Profile -PathType Container)) {
        continue
    }

    # When a bundled version is newer than the copy installed in an existing
    # profile, remove the stale profile XPI and reset its distribution-install
    # marker so XPIProvider installs the fresh distribution copy on next launch.
    $profileXpi = Join-Path $Profile ('extensions\' + $addon.Id + '.xpi')
    if (-not (Test-Path -LiteralPath $profileXpi -PathType Leaf)) {
        continue
    }
    $profileVersion = (Get-XpiInfo $profileXpi).Version
    if ((ConvertTo-ComparableVersion $addon.Version) -gt (ConvertTo-ComparableVersion $profileVersion)) {
        Remove-Item -LiteralPath $profileXpi -Force
        Write-Host "Removed stale profile add-on: $($addon.Id) $profileVersion"
        $prefsPath = Join-Path $Profile 'prefs.js'
        if (Test-Path -LiteralPath $prefsPath -PathType Leaf) {
            $pattern = 'extensions\.installedDistroAddon\.' + [regex]::Escape($addon.Id)
            $prefsLines = @(Get-Content -LiteralPath $prefsPath -Encoding UTF8)
            $filtered = @($prefsLines | Where-Object { $_ -notmatch $pattern })
            if ($filtered.Count -ne $prefsLines.Count) {
                [System.IO.File]::WriteAllLines(
                    $prefsPath,
                    $filtered,
                    (New-Object System.Text.UTF8Encoding($false))
                )
                Write-Host "Reset distribution add-on pref for $($addon.Id)"
            }
        }
    }
}
