[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string] $Win32Dll,

    [Parameter(Mandatory = $true)]
    [string] $X64Dll,

    [Parameter(Mandatory = $true)]
    [string] $Win32Libmpv,

    [Parameter(Mandatory = $true)]
    [string] $X64Libmpv,

    [string] $OutputDirectory = (Join-Path (Split-Path -Parent $PSScriptRoot) 'artifacts')
)

$ErrorActionPreference = 'Stop'
$repositoryRoot = Split-Path -Parent $PSScriptRoot
$oscScript = Join-Path $repositoryRoot 'src\lua\osc.lua'
$inputs = @($Win32Dll, $X64Dll, $Win32Libmpv, $X64Libmpv, $oscScript)
foreach ($inputFile in $inputs) {
    if (-not (Test-Path -LiteralPath $inputFile -PathType Leaf)) {
        throw "Required package input does not exist: $inputFile"
    }
}

New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
$stagingRoot = Join-Path $OutputDirectory '.component-staging'
$symbolsRoot = Join-Path $OutputDirectory '.symbols-staging'
$withMpvPackage = Join-Path $OutputDirectory 'foo_mpv-with-mpv.fb2k-component'
$withoutMpvPackage = Join-Path $OutputDirectory 'foo_mpv-without-mpv.fb2k-component'
$win32RawDll = Join-Path $OutputDirectory 'foo_mpv-x86.dll'
$x64RawDll = Join-Path $OutputDirectory 'foo_mpv-x64.dll'
$symbols = Join-Path $OutputDirectory 'foo_mpv-symbols.zip'

foreach ($path in @($stagingRoot, $symbolsRoot)) {
    if (Test-Path -LiteralPath $path) {
        Remove-Item -LiteralPath $path -Recurse -Force
    }
}
foreach ($path in @($withMpvPackage, $withoutMpvPackage, $win32RawDll, $x64RawDll, $symbols)) {
    if (Test-Path -LiteralPath $path) {
        Remove-Item -LiteralPath $path -Force
    }
}

function New-ComponentPackage {
    param(
        [Parameter(Mandatory = $true)] [string] $Destination,
        [Parameter(Mandatory = $true)] [bool] $IncludeLibmpv
    )

    if (Test-Path -LiteralPath $stagingRoot) {
        Remove-Item -LiteralPath $stagingRoot -Recurse -Force
    }

    # foobar2000 loads foo_mpv.dll from the package root on 32-bit and from
    # x64\ on 64-bit; foo_mpv then looks for mpv\libmpv-2.dll and
    # mpv\osc.lua next to whichever foo_mpv.dll was loaded.
    $layouts = @(
        @{ Dll = $Win32Dll; Libmpv = $Win32Libmpv; Root = $stagingRoot },
        @{ Dll = $X64Dll; Libmpv = $X64Libmpv; Root = (Join-Path $stagingRoot 'x64') }
    )
    foreach ($layout in $layouts) {
        $mpvDirectory = Join-Path $layout.Root 'mpv'
        New-Item -ItemType Directory -Path $mpvDirectory -Force | Out-Null
        Copy-Item -LiteralPath $layout.Dll -Destination (Join-Path $layout.Root 'foo_mpv.dll')
        Copy-Item -LiteralPath $oscScript -Destination (Join-Path $mpvDirectory 'osc.lua')
        if ($IncludeLibmpv) {
            # libmpv-2.dll plus every DLL it depends on from the same build.
            Get-ChildItem -LiteralPath (Split-Path -Parent $layout.Libmpv) -Filter '*.dll' -File |
                Copy-Item -Destination $mpvDirectory
        }
    }

    $packageZip = [IO.Path]::ChangeExtension($Destination, '.zip')
    if (Test-Path -LiteralPath $packageZip) {
        Remove-Item -LiteralPath $packageZip -Force
    }
    Compress-Archive -Path (Join-Path $stagingRoot '*') -DestinationPath $packageZip
    Move-Item -LiteralPath $packageZip -Destination $Destination
    Remove-Item -LiteralPath $stagingRoot -Recurse -Force
}

New-ComponentPackage -Destination $withMpvPackage -IncludeLibmpv $true
New-ComponentPackage -Destination $withoutMpvPackage -IncludeLibmpv $false

Copy-Item -LiteralPath $Win32Dll -Destination $win32RawDll
Copy-Item -LiteralPath $X64Dll -Destination $x64RawDll

$win32Pdb = [IO.Path]::ChangeExtension($Win32Dll, '.pdb')
$x64Pdb = [IO.Path]::ChangeExtension($X64Dll, '.pdb')
if ((Test-Path -LiteralPath $win32Pdb) -and (Test-Path -LiteralPath $x64Pdb)) {
    New-Item -ItemType Directory -Path (Join-Path $symbolsRoot 'Win32') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $symbolsRoot 'x64') -Force | Out-Null
    Copy-Item -LiteralPath $win32Pdb -Destination (Join-Path $symbolsRoot 'Win32\foo_mpv.pdb')
    Copy-Item -LiteralPath $x64Pdb -Destination (Join-Path $symbolsRoot 'x64\foo_mpv.pdb')
    Compress-Archive -Path (Join-Path $symbolsRoot '*') -DestinationPath $symbols
}

if (Test-Path -LiteralPath $symbolsRoot) {
    Remove-Item -LiteralPath $symbolsRoot -Recurse -Force
}

Write-Output $withMpvPackage
Write-Output $withoutMpvPackage
Write-Output $win32RawDll
Write-Output $x64RawDll
if (Test-Path -LiteralPath $symbols) {
    Write-Output $symbols
}
