[CmdletBinding()]
param(
    [ValidatePattern('^[a-zA-Z0-9-]+$')]
    [string]$Locale = 'ru',

    [string]$SourceRepo = '',

    [string]$L10nBase = (Join-Path $env:USERPROFILE '.mozbuild\l10n-central'),

    [string[]]$ResetProfile = @(),

    [string]$Bash = 'C:\mozilla-build\msys2\usr\bin\bash.exe'
)

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$browserRoot = Split-Path -Parent $scriptDir
$projectRoot = Split-Path -Parent $browserRoot
if ([string]::IsNullOrWhiteSpace($SourceRepo)) {
    $SourceRepo = Join-Path $projectRoot 'mozilla-source\firefox'
}

if (-not (Test-Path -LiteralPath $SourceRepo -PathType Container)) {
    throw "Source repo not found: $SourceRepo"
}
if (-not (Test-Path -LiteralPath $Bash -PathType Leaf)) {
    throw "MozillaBuild bash not found: $Bash"
}

# Ensure the locale is checked out from firefox-l10n (sparse clone).
$localeDir = Join-Path $L10nBase $Locale
if (-not (Test-Path -LiteralPath $localeDir -PathType Container)) {
    Write-Host "Cloning locale $Locale from mozilla-l10n/firefox-l10n into $L10nBase..."
    if (-not (Test-Path -LiteralPath (Join-Path $L10nBase '.git') -PathType Leaf)) {
        New-Item -ItemType Directory -Force -Path $L10nBase | Out-Null
        & git clone --depth 1 --filter=blob:none --sparse https://github.com/mozilla-l10n/firefox-l10n.git $L10nBase
        if ($LASTEXITCODE -ne 0) { throw "git clone firefox-l10n failed: $LASTEXITCODE" }
    }
    & git -C $L10nBase sparse-checkout add $Locale
    if ($LASTEXITCODE -ne 0) { throw "git sparse-checkout add $Locale failed: $LASTEXITCODE" }
}

$env:MOZILLABUILD = 'C:\mozilla-build'
$env:MSYSTEM = 'MSYS'
$env:MSYS2_PATH_TYPE = 'inherit'

$repoForBash = '/' + $SourceRepo.Substring(0, 1).ToLower() + ($SourceRepo.Substring(2) -replace '\\', '/')

Write-Host "Building langpack-$Locale..."
& $Bash -lc "cd '$repoForBash' && ./mach build langpack-$Locale"
if ($LASTEXITCODE -ne 0) {
    throw "mach build langpack-$Locale failed: $LASTEXITCODE"
}

$objDir = Join-Path $SourceRepo 'obj-artifact-build'
$distDir = Join-Path $objDir 'dist'
$xpi = Get-ChildItem -LiteralPath $distDir -Recurse -File -Filter "*.$Locale.langpack.xpi" -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1
if (-not $xpi) {
    throw "Built langpack XPI not found under $distDir"
}

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::Open($xpi.FullName, [System.IO.Compression.ZipArchiveMode]::Update)
try {
    # Bump the langpack version so a rebuilt pack updates existing profiles.
    $manifestEntry = $zip.GetEntry("manifest.json")
    if (-not $manifestEntry) {
        throw "manifest.json not found in $($xpi.FullName)"
    }
    $reader = New-Object System.IO.StreamReader($manifestEntry.Open(), [System.Text.Encoding]::UTF8)
    try {
        $manifestText = $reader.ReadToEnd()
    } finally {
        $reader.Dispose()
    }
    $manifest = $manifestText | ConvertFrom-Json
    $baseVersion = [string]$manifest.version
    $versionOffset = [int]([DateTime]::UtcNow - [datetime]'2020-01-01T00:00:00Z').TotalSeconds
    $manifest.version = "$baseVersion.$versionOffset"
    $manifestJson = $manifest | ConvertTo-Json -Depth 20
    $manifestEntry.Delete()
    $newManifestEntry = $zip.CreateEntry("manifest.json", [System.IO.Compression.CompressionLevel]::Optimal)
    $manifestStream = $newManifestEntry.Open()
    try {
        $manifestBytes = [System.Text.Encoding]::UTF8.GetBytes($manifestJson)
        $manifestStream.Write($manifestBytes, 0, $manifestBytes.Length)
    } finally {
        $manifestStream.Dispose()
    }
    Write-Host "Langpack version: $($manifest.version)"

    # Inject our custom translations and NimbusFox brand strings into the langpack.
    $localeDir = Join-Path $browserRoot "locales\$Locale"
    $injections = @(
        @{ Source = Join-Path $localeDir "personal.ftl"; Entry = "browser/localization/$Locale/browser/personal.ftl"; Required = $true },
        @{ Source = Join-Path $localeDir "browserIcon.ftl"; Entry = "browser/localization/$Locale/browser/preferences/browserIcon.ftl"; Required = $true },
        @{ Source = Join-Path $localeDir "brand.ftl"; Entry = "browser/localization/$Locale/branding/brand.ftl"; Required = $true },
        @{ Source = Join-Path $localeDir "brand.properties"; Entry = "browser/chrome/$Locale/locale/branding/brand.properties"; Required = $true },
        @{ Source = Join-Path $localeDir "brandings.ftl"; Entry = "localization/$Locale/toolkit/branding/brandings.ftl"; Required = $true },
        @{ Source = Join-Path $localeDir "crashreporter.ftl"; Entry = "localization/$Locale/crashreporter/crashreporter.ftl"; Required = $true },
        @{ Source = Join-Path $localeDir "aboutcrashes.ftl"; Entry = "localization/$Locale/crashreporter/aboutcrashes.ftl"; Required = $true },
        @{ Source = Join-Path $localeDir "aboutTabCrashed.ftl"; Entry = "browser/localization/$Locale/browser/aboutTabCrashed.ftl"; Required = $true }
    )
    foreach ($item in $injections) {
        if (-not (Test-Path -LiteralPath $item.Source -PathType Leaf)) {
            if ($item.Required) {
                Write-Warning "No custom locale file found at $($item.Source); langpack entry $($item.Entry) left unchanged."
            }
            continue
        }
        $existing = $zip.GetEntry($item.Entry)
        if ($existing) {
            $existing.Delete()
        }
        $entry = $zip.CreateEntry($item.Entry, [System.IO.Compression.CompressionLevel]::Optimal)
        $stream = $entry.Open()
        try {
            $bytes = [System.IO.File]::ReadAllBytes($item.Source)
            $stream.Write($bytes, 0, $bytes.Length)
        } finally {
            $stream.Dispose()
        }
        Write-Host "Injected $($item.Source) -> $($item.Entry)"
    }

    # Replace hard-coded Firefox brand mentions in selected langpack entries.
    $textReplacements = @{
        "localization/$Locale/toolkit/about/aboutAddons.ftl" = @(
            @{ From = "Firefox рекомендует"; To = "NimbusFox рекомендует" },
            @{ From = "выбор, который Firefox"; To = "выбор, который NimbusFox" }
        )
    }
    foreach ($entryName in $textReplacements.Keys) {
        $existing = $zip.GetEntry($entryName)
        if (-not $existing) {
            Write-Warning "Langpack entry not found for text replacements: $entryName"
            continue
        }
        $reader = New-Object System.IO.StreamReader($existing.Open(), [System.Text.Encoding]::UTF8)
        try {
            $baseText = $reader.ReadToEnd()
        } finally {
            $reader.Dispose()
        }
        $updatedText = $baseText
        foreach ($pair in $textReplacements[$entryName]) {
            $updatedText = $updatedText.Replace($pair.From, $pair.To)
        }
        if ($updatedText -eq $baseText) {
            continue
        }
        $existing.Delete()
        $entry = $zip.CreateEntry($entryName, [System.IO.Compression.CompressionLevel]::Optimal)
        $stream = $entry.Open()
        try {
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($updatedText)
            $stream.Write($bytes, 0, $bytes.Length)
        } finally {
            $stream.Dispose()
        }
        Write-Host "Updated text in $entryName"
    }

    # Append extra translations for custom built-in themes to the existing
    # appExtensionFields.ftl entry in the langpack.
    $extra = Join-Path $localeDir "appExtensionFields-extra.ftl"
    if (Test-Path -LiteralPath $extra -PathType Leaf) {
        $entryName = "browser/localization/$Locale/browser/appExtensionFields.ftl"
        $existing = $zip.GetEntry($entryName)
        if ($existing) {
            $reader = New-Object System.IO.StreamReader($existing.Open(), [System.Text.Encoding]::UTF8)
            try {
                $baseText = $reader.ReadToEnd()
            } finally {
                $reader.Dispose()
            }
            $existing.Delete()
            $entry = $zip.CreateEntry($entryName, [System.IO.Compression.CompressionLevel]::Optimal)
            $stream = $entry.Open()
            try {
                $extraText = [System.IO.File]::ReadAllText($extra, [System.Text.Encoding]::UTF8)
                $combined = $baseText.TrimEnd() + "`n`n" + $extraText.TrimStart()
                if (-not $combined.EndsWith("`n")) {
                    $combined += "`n"
                }
                $bytes = [System.Text.Encoding]::UTF8.GetBytes($combined)
                $stream.Write($bytes, 0, $bytes.Length)
            } finally {
                $stream.Dispose()
            }
            Write-Host "Appended $extra -> $entryName"
        } else {
            Write-Warning "Langpack entry not found for extra strings: $entryName"
        }
    }
} finally {
    $zip.Dispose()
}

# Ship the langpack as an unconditional distribution add-on so every new
# profile gets it regardless of the OS locale. This keeps the native
# language selector able to switch between Russian and enabled locales.
$destDir = Join-Path $distDir "bin\distribution\extensions"
New-Item -ItemType Directory -Force -Path $destDir | Out-Null
$destXpi = Join-Path $destDir "langpack-$Locale@firefox.mozilla.org.xpi"
Copy-Item -LiteralPath $xpi.FullName -Destination $destXpi -Force

# Remove the legacy per-locale distribution directory if it exists.
$legacyDir = Join-Path $destDir "locale-$Locale"
if (Test-Path -LiteralPath $legacyDir) {
    Remove-Item -LiteralPath $legacyDir -Recurse -Force
}

# Optionally clear stale langpack copies from test profiles so the next launch
# reinstalls the freshly built distribution add-on (needed with fast builds
# because their build ID does not change).
$prefPattern = "extensions\.installedDistroAddon\.langpack-$([regex]::Escape($Locale))@firefox\.mozilla\.org"
foreach ($profilePath in $ResetProfile) {
    if (-not (Test-Path -LiteralPath $profilePath -PathType Container)) {
        throw "Profile directory not found: $profilePath"
    }
    $profileDir = (Resolve-Path -LiteralPath $profilePath).Path
    $profileXpi = Join-Path $profileDir "extensions\langpack-$Locale@firefox.mozilla.org.xpi"
    if (Test-Path -LiteralPath $profileXpi -PathType Leaf) {
        Remove-Item -LiteralPath $profileXpi -Force
        Write-Host "Removed stale langpack: $profileXpi"
    }
    $prefsPath = Join-Path $profileDir "prefs.js"
    if (Test-Path -LiteralPath $prefsPath -PathType Leaf) {
        $prefsLines = @(Get-Content -LiteralPath $prefsPath -Encoding UTF8)
        $filteredLines = @($prefsLines | Where-Object { $_ -notmatch $prefPattern })
        if ($filteredLines.Count -ne $prefsLines.Count) {
            [System.IO.File]::WriteAllLines(
                $prefsPath,
                $filteredLines,
                (New-Object System.Text.UTF8Encoding($false))
            )
            Write-Host "Reset distribution langpack pref in: $prefsPath"
        }
    }
}

# Invalidate existing profiles' startup cache on their next launch.
$sentinelDir = Join-Path $distDir 'bin\browser'
if (Test-Path -LiteralPath $sentinelDir -PathType Container) {
    [System.IO.File]::WriteAllText((Join-Path $sentinelDir '.purgecaches'), "`n")
}

Write-Host "Installed langpack: $destXpi"
