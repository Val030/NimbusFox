[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[a-z0-9][a-z0-9-]*$')]
    [string]$Stage,

    [string]$SourceRepo = '',
    [string]$Base = 'FIREFOX_162_0_1_RELEASE',
    [string]$Branch = 'personal/release',
    [string]$PatchesRoot,
    [switch]$AllowDirty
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

$null = Invoke-Git -GitArgs @('rev-parse', '--verify', "${Base}^{commit}")
$null = Invoke-Git -GitArgs @('rev-parse', '--verify', "${Branch}^{commit}")

$status = @(Invoke-Git -GitArgs @('status', '--porcelain') | Where-Object { ([string]$_).Trim() -ne '' })
if ($status.Count -gt 0 -and -not $AllowDirty) {
    throw "Рабочее дерево $SourceRepo не чистое. Закоммить изменения или используй -AllowDirty.`n$($status -join [Environment]::NewLine)"
}

$stageDir = Join-Path $PatchesRoot $Stage
if (Test-Path -LiteralPath $stageDir -PathType Container) {
    Get-ChildItem -LiteralPath $stageDir -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -eq 'series' -or $_.Name -match '^\d{4}-.*\.patch$' } |
        Remove-Item -Force
}

$range = "${Base}..${Branch}"
$commits = @(Invoke-Git -GitArgs @('rev-list', '--reverse', $range))
if ($commits.Count -eq 0) {
    Write-Host "Нет коммитов в диапазоне $range — патчи не экспортированы."
    exit 0
}

New-Item -ItemType Directory -Force -Path $stageDir | Out-Null
$null = Invoke-Git -GitArgs @('format-patch', '--no-signature', '-o', $stageDir, $range)

$patchFiles = @(Get-ChildItem -LiteralPath $stageDir -Filter '*.patch' -File | Sort-Object Name)
if ($patchFiles.Count -ne $commits.Count) {
    throw "Ожидалось патчей: $($commits.Count), получено: $($patchFiles.Count)."
}

$seriesPath = Join-Path $stageDir 'series'
$names = @($patchFiles | ForEach-Object { $_.Name })
[System.IO.File]::WriteAllLines($seriesPath, $names, (New-Object System.Text.UTF8Encoding($false)))

Write-Host "Экспортировано патчей: $($patchFiles.Count) -> $stageDir"
foreach ($name in $names) {
    Write-Host "  $name"
}
