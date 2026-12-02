# Binds the Microsoft GDKX (Xbox GDK) shader compiler to this checkout.
#
# The GDKX is Microsoft-confidential: this script only *points* at a local
# copy (it never copies, vendors or commits any of it), and the path stays in
# the environment of the window it runs in.
#
#   . .\scripts\gdkx.ps1            # set VICTORY_CONSOLE_DXC / VICTORY_PC_DXC
#   . .\scripts\gdkx.ps1 -Root X   # explicit GDKX root (the folder with 261000)
#   .\scripts\gdkx.ps1 -Check      # set them and run the shader diff tests
#
# The differential tests compile the same HLSL with the console's dxc.exe and
# with the PC's, translate the console binary, and draw both on the host GPU
# (crates/victory-shader/src/emit/diff_tests.rs). The console compiler is the
# ground truth for wave64/mesh/float semantics: without it those tests skip.
param(
    [string]$Root,
    [switch]$Check,
    [switch]$Unblock
)

function Find-GdkxRoot {
    param([string]$Hint)
    # The checkout's own git-ignored subset wins unless a root is named.
    if (-not $Hint -and -not $env:GDKX_ROOT) {
        $local = Join-Path $PSScriptRoot '..\third_party\gdkx'
        if (Test-Path (Join-Path $local 'bin\Scarlett\dxc.exe')) { return (Resolve-Path $local).Path }
    }
    $candidates = @()
    if ($Hint) { $candidates += $Hint }
    if ($env:GDKX_ROOT) { $candidates += $env:GDKX_ROOT }
    $candidates += @(
        'C:\Program Files (x86)\Microsoft GDK',
        'C:\Program Files\Microsoft GDK'
    )
    $candidates += Get-ChildItem "$env:USERPROFILE\Downloads" -Directory -Filter '*GDKX*' -ErrorAction SilentlyContinue |
        ForEach-Object { Join-Path $_.FullName 'Extracted\Microsoft GDK' }
    $candidates += Get-ChildItem "$env:USERPROFILE\Downloads" -Directory -Filter '*GDKX*' -ErrorAction SilentlyContinue |
        ForEach-Object { $_.FullName }

    foreach ($c in $candidates) {
        if (-not $c -or -not (Test-Path $c)) { continue }
        if (Test-Path (Join-Path $c '261000')) { return (Resolve-Path $c).Path }
        # A versioned install root: the newest build number wins.
        $build = Get-ChildItem $c -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '^\d{6}$' } |
            Sort-Object Name -Descending | Select-Object -First 1
        if ($build -and (Test-Path (Join-Path $build.FullName 'GXDK'))) { return $build.FullName }
    }
    return $null
}

function Find-ConsoleDxc {
    param([string]$GdkxRoot)
    $candidates = @(
        (Join-Path $GdkxRoot 'bin\Scarlett\dxc.exe'),      # the local subset
        (Join-Path $GdkxRoot '261000\GXDK\bin\Scarlett\dxc.exe'),
        (Join-Path $GdkxRoot 'GXDK\bin\Scarlett\dxc.exe'),
        (Join-Path $GdkxRoot 'bin\Scarlett\pixsc\dxc.exe')
    )
    foreach ($c in $candidates) {
        $dir = Split-Path $c
        # The console compiler needs its Scarlett compiler DLL beside it.
        if ((Test-Path $c) -and (Test-Path (Join-Path $dir 'dxcompiler_xs.dll'))) { return $c }
    }
    return $null
}

function Find-PcDxc {
    if ($env:VICTORY_PC_DXC -and (Test-Path $env:VICTORY_PC_DXC)) { return $env:VICTORY_PC_DXC }
    $kits = 'C:\Program Files (x86)\Windows Kits\10\bin'
    if (Test-Path $kits) {
        $dxc = Get-ChildItem $kits -Directory |
            Where-Object { $_.Name -match '^\d+\.\d+\.\d+\.\d+$' } |
            Sort-Object { [version]$_.Name } -Descending |
            ForEach-Object { Join-Path $_.FullName 'x64\dxc.exe' } |
            Where-Object { Test-Path $_ } | Select-Object -First 1
        if ($dxc) { return $dxc }
    }
    return $null
}

$gdkx = Find-GdkxRoot -Hint $Root
if (-not $gdkx) {
    Write-Error 'No GDKX found. Pass -Root (the folder that contains 261000 or GXDK).'
    return
}

$console = Find-ConsoleDxc -GdkxRoot $gdkx
if (-not $console) {
    Write-Error "No console dxc.exe under $gdkx (expected GXDK\bin\Scarlett\dxc.exe)."
    return
}
$pc = Find-PcDxc
if (-not $pc) {
    Write-Error 'No PC dxc.exe: set VICTORY_PC_DXC or install the Windows SDK.'
    return
}

if ($Unblock) {
    Write-Host "Unblocking $gdkx ..."
    Get-ChildItem $gdkx -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue
}

# Prove the console compiler runs before handing it to the tests: a console
# dxc without a root signature refuses to precompile.
$probe = Join-Path ([System.IO.Path]::GetTempPath()) "victory-gdkx-probe-$PID.hlsl"
@'
#define RS "RootFlags(ALLOW_INPUT_ASSEMBLER_INPUT_LAYOUT), CBV(b0)"
[RootSignature(RS)] float4 ps(float4 p : SV_Position) : SV_Target { return p; }
'@ | Set-Content $probe -Encoding Ascii
& $console -T ps_6_0 -E ps -Fo "$probe.bin" $probe 2>&1 | Out-Null
$works = ($LASTEXITCODE -eq 0) -and (Test-Path "$probe.bin")
Remove-Item $probe, "$probe.bin" -Force -ErrorAction SilentlyContinue
if (-not $works) {
    Write-Error "$console did not compile a probe shader; check that dxcompiler_xs.dll is beside it."
    return
}

$env:VICTORY_CONSOLE_DXC = $console
$env:VICTORY_PC_DXC = $pc
$env:GDKX_ROOT = $gdkx

Write-Host "GDKX           $gdkx"
Write-Host "console dxc    $console"
Write-Host "PC dxc         $pc"
Write-Host 'VICTORY_CONSOLE_DXC and VICTORY_PC_DXC are set for this window.'

if ($Check) {
    Push-Location (Join-Path $PSScriptRoot '..')
    try {
        & cargo test --release -p victory-shader translated -- --nocapture
        exit $LASTEXITCODE
    } finally {
        Pop-Location
    }
}
