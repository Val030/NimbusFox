[CmdletBinding()]
param(
    [string]$Profile = '',
    [string]$Url = '',
    [switch]$Build,
    [string]$SourceRepo = '',
    [string]$Bash = 'C:\mozilla-build\msys2\usr\bin\bash.exe'
)

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$browserRoot = Split-Path -Parent $scriptDir
$projectRoot = Split-Path -Parent $browserRoot
if ([string]::IsNullOrWhiteSpace($SourceRepo)) {
    $SourceRepo = Join-Path $projectRoot 'mozilla-source\firefox'
}
if ([string]::IsNullOrWhiteSpace($Profile)) {
    $Profile = Join-Path (Split-Path -Parent $SourceRepo) 'profiles\release-main'
}
$objDir = Join-Path $SourceRepo 'obj-artifact-build'
$distBin = Join-Path $objDir 'dist\bin'
$exe = Join-Path $distBin 'firefox.exe'
$distXpi = Join-Path $distBin 'distribution\extensions\langpack-ru@firefox.mozilla.org.xpi'

function Get-XpiVersion([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return $null
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [System.IO.Compression.ZipFile]::OpenRead($Path)
    try {
        $entry = $zip.GetEntry('manifest.json')
        if (-not $entry) {
            return $null
        }
        $reader = New-Object System.IO.StreamReader(
            $entry.Open(),
            [System.Text.Encoding]::UTF8
        )
        try {
            $manifest = $reader.ReadToEnd() | ConvertFrom-Json
        } finally {
            $reader.Dispose()
        }
        return [string]$manifest.version
    } catch {
        return $null
    } finally {
        $zip.Dispose()
    }
}

if ($Build) {
    if (-not (Test-Path -LiteralPath $Bash -PathType Leaf)) {
        throw "MozillaBuild bash not found: $Bash"
    }
    $env:MOZILLABUILD = 'C:\mozilla-build'
    $env:MSYSTEM = 'MSYS'
    $env:MSYS2_PATH_TYPE = 'inherit'
    $repoForBash = '/' + $SourceRepo.Substring(0, 1).ToLower() + ($SourceRepo.Substring(2) -replace '\\', '/')
    Write-Host 'Building Firefox faster...'
    & $Bash -lc "cd '$repoForBash' && ./mach build faster"
    if ($LASTEXITCODE -ne 0) {
        throw "mach build faster failed: $LASTEXITCODE"
    }
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $scriptDir 'build-langpack.ps1') -Locale ru
    if ($LASTEXITCODE -ne 0) {
        throw "build-langpack.ps1 failed: $LASTEXITCODE"
    }
}

# Build the small native helpers (Windows tab-drag wheel forwarding and
# load-independent mouse gesture hook). Artifact builds do not compile C++, so
# they are built separately and placed in dist/bin next to firefox.exe.
$nativeHelperScript = Join-Path $scriptDir 'build-native-helper.ps1'
$nativeHelperDefs = @(
    @{ Dll = 'tab-drag-wheel-hook.dll'; Source = 'browser\components\tabbrowser\win\tab-drag-wheel-hook.c' },
    @{ Dll = 'personal-gesture-hook.dll'; Source = 'browser\components\personal\win\personal-gesture-hook.c' }
)
if (Test-Path -LiteralPath $nativeHelperScript -PathType Leaf) {
    $needNativeHelper = $Build
    foreach ($helper in $nativeHelperDefs) {
        $helperDll = Join-Path $distBin $helper.Dll
        $helperSource = Join-Path $SourceRepo $helper.Source
        if (-not (Test-Path -LiteralPath $helperDll -PathType Leaf)) {
            $needNativeHelper = $true
        } elseif ((Test-Path -LiteralPath $helperSource -PathType Leaf) -and
                  (Get-Item -LiteralPath $helperDll).LastWriteTimeUtc -lt (Get-Item -LiteralPath $helperSource).LastWriteTimeUtc) {
            $needNativeHelper = $true
        }
    }
    if ($needNativeHelper) {
        & powershell -NoProfile -ExecutionPolicy Bypass -File $nativeHelperScript -SourceRepo $SourceRepo
        if ($LASTEXITCODE -ne 0) {
            throw "build-native-helper.ps1 failed: $LASTEXITCODE"
        }
    }
}

if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
    throw "firefox.exe not found: $exe"
}

if (-not (Test-Path -LiteralPath $Profile -PathType Container)) {
    New-Item -ItemType Directory -Force -Path $Profile | Out-Null
}

function Test-ProfileInUse([string]$ProfilePath) {
    $lockPath = Join-Path $ProfilePath 'parent.lock'
    if (-not (Test-Path -LiteralPath $lockPath -PathType Leaf)) {
        return $false
    }
    try {
        $stream = [System.IO.File]::Open(
            $lockPath,
            [System.IO.FileMode]::Open,
            [System.IO.FileAccess]::ReadWrite,
            [System.IO.FileShare]::None
        )
        $stream.Close()
        return $false
    } catch {
        return $true
    }
}

if (Test-ProfileInUse $Profile) {
    Write-Host "Profile is already in use. Close Firefox or pass another -Profile."
    exit 1
}

# Refresh startup cache on the next launch so stale UI is not loaded.
$sentinelDir = Join-Path $distBin 'browser'
if (Test-Path -LiteralPath $sentinelDir -PathType Container) {
    [System.IO.File]::WriteAllText(
        (Join-Path $sentinelDir '.purgecaches'),
        "`n"
    )
}

# Keep bundled distribution add-ons (uBlock Origin, Russian dictionary) in
# sync between vendor/, dist/bin/distribution/extensions and the profile.
$installAddons = Join-Path $scriptDir 'install-distro-addons.ps1'
if (Test-Path -LiteralPath $installAddons -PathType Leaf) {
    & powershell -NoProfile -ExecutionPolicy Bypass -File $installAddons -SourceRepo $SourceRepo -Profile $Profile
    if ($LASTEXITCODE -ne 0) {
        throw "install-distro-addons.ps1 failed: $LASTEXITCODE"
    }
}

# Keep the profile's distribution langpack in sync with dist.
$distVersion = Get-XpiVersion $distXpi
if ($distVersion) {
    $profileXpi = Join-Path $Profile 'extensions\langpack-ru@firefox.mozilla.org.xpi'
    $profileVersion = Get-XpiVersion $profileXpi
    if ($profileVersion -ne $distVersion) {
        if (Test-Path -LiteralPath $profileXpi -PathType Leaf) {
            Remove-Item -LiteralPath $profileXpi -Force
            Write-Host "Removed stale profile langpack: $profileVersion"
        }
        $prefsPath = Join-Path $Profile 'prefs.js'
        if (Test-Path -LiteralPath $prefsPath -PathType Leaf) {
            $prefsLines = @(Get-Content -LiteralPath $prefsPath -Encoding UTF8)
            $pattern = 'extensions\.installedDistroAddon\.langpack-ru@firefox\.mozilla\.org'
            $filtered = @($prefsLines | Where-Object { $_ -notmatch $pattern })
            if ($filtered.Count -ne $prefsLines.Count) {
                [System.IO.File]::WriteAllLines(
                    $prefsPath,
                    $filtered,
                    (New-Object System.Text.UTF8Encoding($false))
                )
                Write-Host 'Reset langpack pref in profile'
            }
        }
        Write-Host "Langpack will refresh on launch (dist $distVersion)"
    }
} else {
    Write-Warning "Distribution langpack not found: $distXpi"
}

Write-Host "Starting Personal Browser: $Profile"
$firefoxArgs = @('-no-remote', '-profile', $Profile)
if (-not [string]::IsNullOrWhiteSpace($Url)) {
    $firefoxArgs += $Url.Trim()
}
Start-Process -FilePath $exe -ArgumentList $firefoxArgs | Out-Null
