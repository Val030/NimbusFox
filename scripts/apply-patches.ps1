[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[a-z0-9][a-z0-9-]*$')]
    [string]$Stage,

    [string]$SourceRepo = '',
    [string]$PatchesRoot
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($SourceRepo)) {
    $browserRoot = Split-Path -Parent $PSScriptRoot
    $projectRoot = Split-Path -Parent $browserRoot
    $SourceRepo = Join-Path $projectRoot 'mozilla-source\firefox'
}
if (-not $PatchesRoot) {
    $PatchesRoot = Join-Path (Split-Path -Parent $PSScriptRoot) 'patches'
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
    if ($code -ne 0) {
        throw ("git {0} завершился с кодом {1}:`n{2}" -f ($GitArgs -join ' '), $code, ($output -join [Environment]::NewLine))
    }
    return $output
}

if (-not (Test-Path -LiteralPath $SourceRepo -PathType Container)) {
    throw "Каталог исходников не найден: $SourceRepo"
}
$SourceRepo = (Resolve-Path -LiteralPath $SourceRepo).Path

$stageDir = Join-Path $PatchesRoot $Stage
if (-not (Test-Path -LiteralPath $stageDir -PathType Container)) {
    throw "Каталог патчей не найден: $stageDir"
}

$seriesPath = Join-Path $stageDir 'series'
if (-not (Test-Path -LiteralPath $seriesPath -PathType Leaf)) {
    Write-Host "Для этапа '$Stage' нет файла series — применять нечего."
    exit 0
}

$names = @(Get-Content -LiteralPath $seriesPath |
    ForEach-Object { ([string]$_).Trim() } |
    Where-Object { $_ -ne '' -and -not $_.StartsWith('#') })
if ($names.Count -eq 0) {
    Write-Host "Список патчей для этапа '$Stage' пуст — применять нечего."
    exit 0
}

$patchPaths = @()
foreach ($name in $names) {
    if ($name -match '[\\/]' -or $name -match '\.\.') {
        throw "Недопустимое имя патча в series: $name"
    }
    $patchPath = Join-Path $stageDir $name
    if (-not (Test-Path -LiteralPath $patchPath -PathType Leaf)) {
        throw "Патч не найден: $patchPath"
    }
    $patchPaths += $patchPath
}

$status = @(Invoke-Git -GitArgs @('status', '--porcelain') | Where-Object { ([string]$_).Trim() -ne '' })
if ($status.Count -gt 0) {
    throw "Рабочее дерево $SourceRepo не чистое. Применять патчи можно только на чистое дерево.`n$($status -join [Environment]::NewLine)"
}

$amArgs = @('am', '--3way', '--whitespace=nowarn') + $patchPaths
$null = Invoke-Git -GitArgs $amArgs
Write-Host "Применено патчей: $($patchPaths.Count) (этап $Stage)."
