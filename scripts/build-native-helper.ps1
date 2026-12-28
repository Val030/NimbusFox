[CmdletBinding()]
param(
    [string]$SourceRepo = '',
    [string]$ObjDir = '',
    [string]$VcVars = ''
)

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$browserRoot = Split-Path -Parent $scriptDir
$projectRoot = Split-Path -Parent $browserRoot
if ([string]::IsNullOrWhiteSpace($SourceRepo)) {
    $SourceRepo = Join-Path $projectRoot 'mozilla-source\firefox'
}

if ([string]::IsNullOrWhiteSpace($ObjDir)) {
    $ObjDir = Join-Path $SourceRepo 'obj-artifact-build'
}
$distBin = Join-Path $ObjDir 'dist\bin'

if (-not (Test-Path -LiteralPath $distBin -PathType Container)) {
    throw "dist/bin not found: $distBin (run 'mach build faster' first)"
}

if ([string]::IsNullOrWhiteSpace($VcVars)) {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $installations = @()
    if (Test-Path -LiteralPath $vswhere -PathType Leaf) {
        $installations = @(& $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath 2>$null)
    }
    if (-not $installations -or [string]::IsNullOrWhiteSpace($installations[0])) {
        $installations = @(
            'D:\Tools\VS2022\BuildTools',
            'C:\Program Files\Microsoft Visual Studio\2022\BuildTools',
            'C:\Program Files\Microsoft Visual Studio\2022\Community',
            'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools'
        )
    }
    foreach ($install in $installations) {
        if ([string]::IsNullOrWhiteSpace($install)) {
            continue
        }
        $candidate = Join-Path $install.Trim() 'VC\Auxiliary\Build\vcvars64.bat'
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            $VcVars = $candidate
            break
        }
    }
}

if ([string]::IsNullOrWhiteSpace($VcVars) -or -not (Test-Path -LiteralPath $VcVars -PathType Leaf)) {
    throw "vcvars64.bat not found. Install Visual Studio Build Tools with C++ workload or pass -VcVars."
}

$helpers = @(
    @{
        Name = 'tab-drag-wheel-hook'
        Source = Join-Path $SourceRepo 'browser\components\tabbrowser\win\tab-drag-wheel-hook.c'
    },
    @{
        Name = 'personal-gesture-hook'
        Source = Join-Path $SourceRepo 'browser\components\personal\win\personal-gesture-hook.c'
    }
)

foreach ($helper in $helpers) {
    $name = $helper.Name
    $source = $helper.Source
    $outDll = Join-Path $distBin "$name.dll"
    $intermediateDir = Join-Path $ObjDir $name

    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
        throw "Native helper source not found: $source"
    }
    New-Item -ItemType Directory -Force -Path $intermediateDir | Out-Null

    $objFile = Join-Path $intermediateDir "$name.obj"
    $importLib = Join-Path $intermediateDir "$name.lib"
    Write-Host "Building native helper: $name.dll"
    $compile = 'call "' + $VcVars + '" >nul && cl /nologo /O2 /LD /Fo:"' + $objFile + '" /Fe:"' + $outDll + '" "' + $source + '" user32.lib /link /NOLOGO /INCREMENTAL:NO /IMPLIB:"' + $importLib + '"'
    & cmd.exe /d /s /c "`"$compile`""
    if ($LASTEXITCODE -ne 0) {
        throw "Native helper build failed for ${name}: $LASTEXITCODE"
    }
    if (-not (Test-Path -LiteralPath $outDll -PathType Leaf)) {
        throw "Native helper build produced no DLL: $outDll"
    }
    $dll = Get-Item -LiteralPath $outDll
    if ($dll.Length -le 0) {
        throw "Native helper DLL is empty: $outDll"
    }
    Write-Host ("Native helper ready: {0} ({1} bytes)" -f $dll.FullName, $dll.Length)
}
