[CmdletBinding()]
param(
    [string]$SourceRepo = '',
    [string]$UpstreamRemote = 'origin',
    [string]$UpstreamTag = 'FIREFOX_162_0_1_RELEASE',
    [string]$UpstreamBranch = '',
    [string]$Branch = 'personal/release',
    [string]$MozillaBuildBash = 'C:\mozilla-build\msys2\usr\bin\bash.exe',
    [switch]$SkipFetch,
    [switch]$SkipBuild
)

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$browserRoot = Split-Path -Parent $scriptDir
$projectRoot = Split-Path -Parent $browserRoot
if ([string]::IsNullOrWhiteSpace($SourceRepo)) {
    $SourceRepo = Join-Path $projectRoot 'mozilla-source\firefox'
}

function Invoke-Git {
    param([Parameter(Mandatory = $true)][string[]]$GitArgs)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = @(& git -C $SourceRepo @GitArgs 2>&1)
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previous
    }
    return [pscustomobject]@{ Code = $code; Output = $output }
}

if (-not (Test-Path -LiteralPath $SourceRepo -PathType Container)) {
    throw "Каталог исходников не найден: $SourceRepo"
}
$SourceRepo = (Resolve-Path -LiteralPath $SourceRepo).Path

$status = Invoke-Git -GitArgs @('status', '--porcelain')
if ($status.Code -ne 0) {
    throw "git status завершился с ошибкой:`n$($status.Output -join [Environment]::NewLine)"
}
$dirty = @($status.Output | Where-Object { ([string]$_).Trim() -ne '' })
if ($dirty.Count -gt 0) {
    throw "Рабочее дерево $SourceRepo не чистое. Закоммить или убери изменения перед обновлением.`n$($dirty -join [Environment]::NewLine)"
}

$useBranch = $PSBoundParameters.ContainsKey('UpstreamBranch') -and -not [string]::IsNullOrWhiteSpace($UpstreamBranch)
if (-not $useBranch -and [string]::IsNullOrWhiteSpace($UpstreamTag)) {
    throw "Не задан -UpstreamTag или -UpstreamBranch."
}

if (-not $SkipFetch) {
    if ($useBranch) {
        Write-Host "git fetch $UpstreamRemote $UpstreamBranch ..."
        $fetch = Invoke-Git -GitArgs @('fetch', $UpstreamRemote, $UpstreamBranch)
    } else {
        Write-Host "git fetch $UpstreamRemote tag $UpstreamTag ..."
        $fetch = Invoke-Git -GitArgs @('fetch', $UpstreamRemote, 'tag', $UpstreamTag)
    }
    if ($fetch.Code -ne 0) {
        throw "git fetch завершился с ошибкой:`n$($fetch.Output -join [Environment]::NewLine)"
    }
}

$checkout = Invoke-Git -GitArgs @('checkout', $Branch)
if ($checkout.Code -ne 0) {
    throw "git checkout $Branch завершился с ошибкой:`n$($checkout.Output -join [Environment]::NewLine)"
}

if ($useBranch) {
    $upstreamRef = "$UpstreamRemote/$UpstreamBranch"
} else {
    $upstreamRef = $UpstreamTag
}
Write-Host "git rebase $upstreamRef ..."
$rebase = Invoke-Git -GitArgs @('rebase', $upstreamRef)
if ($rebase.Code -ne 0) {
    Write-Host ($rebase.Output -join [Environment]::NewLine)
    Write-Host ""
    Write-Host "Rebase не удался (конфликт?). Разреши конфликты или отмени: git -C `"$SourceRepo`" rebase --abort" -ForegroundColor Red
    exit 2
}

$head = Invoke-Git -GitArgs @('log', '-1', '--oneline')
Write-Host "HEAD: $($head.Output -join ' ')"

if ($SkipBuild) {
    Write-Host "Сборка пропущена (-SkipBuild)."
} else {
    if (-not (Test-Path -LiteralPath $MozillaBuildBash -PathType Leaf)) {
        throw "MozillaBuild bash не найден: $MozillaBuildBash. Сборка невозможна."
    }
    $env:MOZILLABUILD = 'C:\mozilla-build\'
    $env:MSYSTEM = 'MSYS'
    $env:MSYS2_PATH_TYPE = 'inherit'
    $drive = $SourceRepo.Substring(0, 1).ToLowerInvariant()
    $unixRepo = '/' + $drive + $SourceRepo.Substring(2).Replace('\', '/')
    Write-Host "Сборка: ./mach build в $SourceRepo ..."
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    & $MozillaBuildBash -lc "cd '$unixRepo' && ./mach build"
    $code = $LASTEXITCODE
    $sw.Stop()
    if ($code -ne 0) {
        throw "Сборка завершилась с кодом $code."
    }
    Write-Host ("Сборка успешна за {0:N1} с." -f $sw.Elapsed.TotalSeconds)
}

Write-Host "Готово. Не забудь переэкспортировать патчи: scripts\export-patches.ps1 -Stage release-162"
