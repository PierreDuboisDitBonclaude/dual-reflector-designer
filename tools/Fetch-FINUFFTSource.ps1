[CmdletBinding()]
param(
    [string]$Destination = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProjectRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($Destination)) {
    $Destination = Join-Path $ProjectRoot '.deps\finufft'
}
$Destination = [System.IO.Path]::GetFullPath($Destination)
$GitSafeDestination = $Destination.Replace('\', '/')
$AllowedRoot = [System.IO.Path]::GetFullPath(
    (Join-Path $ProjectRoot '.deps'))
if (-not $Destination.StartsWith(
        $AllowedRoot + [System.IO.Path]::DirectorySeparatorChar,
        [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "FINUFFT source destination must stay below $AllowedRoot"
}

$Repository = 'https://github.com/flatironinstitute/finufft.git'
$Tag = 'v2.5.1'
$Commit = '679d9ae59fe0146c50da360e5a3fee70ae3aa646'
if (Test-Path -LiteralPath (Join-Path $Destination '.git')) {
    $Current = (& git -c "safe.directory=$GitSafeDestination" -C $Destination rev-parse HEAD).Trim()
    if ($LASTEXITCODE -ne 0 -or $Current -ne $Commit) {
        throw "Existing FINUFFT checkout is not the pinned commit $Commit"
    }
    Write-Host "FINUFFT source already ready: $Destination"
    exit 0
}
if (Test-Path -LiteralPath $Destination) {
    throw "Destination exists but is not a Git checkout: $Destination"
}

New-Item -ItemType Directory -Path $AllowedRoot -Force | Out-Null
& git clone --branch $Tag --depth 1 $Repository $Destination
if ($LASTEXITCODE -ne 0) {
    throw 'FINUFFT source download failed.'
}
$Actual = (& git -c "safe.directory=$GitSafeDestination" -C $Destination rev-parse HEAD).Trim()
if ($LASTEXITCODE -ne 0 -or $Actual -ne $Commit) {
    throw "FINUFFT commit verification failed. Expected $Commit, received $Actual"
}
Write-Host "FINUFFT $Tag verified at $Commit"
