[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$OutputRoot
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$ProjectRoot = [System.IO.Path]::GetFullPath(
    (Split-Path -Parent $PSScriptRoot))
$ReleaseRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$OutputRoot = [System.IO.Path]::GetFullPath($OutputRoot)
if (-not $OutputRoot.StartsWith(
        $ReleaseRoot + [System.IO.Path]::DirectorySeparatorChar,
        [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "OutputRoot must stay below $ReleaseRoot"
}

$ManifestPath = Join-Path $ProjectRoot `
    'config\nvidia_runtime_manifest.json'
$Manifest = Get-Content -LiteralPath $ManifestPath -Raw |
    ConvertFrom-Json
$DownloadHost = 'developer.download.nvidia.com'

if (Test-Path -LiteralPath $OutputRoot) {
    Remove-Item -LiteralPath $OutputRoot -Recurse -Force
}
New-Item -ItemType Directory -Path $OutputRoot -Force | Out-Null

$WorkRoot = Join-Path $ReleaseRoot (
    'out\nvidia-download-' + [Guid]::NewGuid().ToString('N'))
$WorkRoot = [System.IO.Path]::GetFullPath($WorkRoot)
New-Item -ItemType Directory -Path $WorkRoot -Force | Out-Null

try {
    [Net.ServicePointManager]::SecurityProtocol = `
        [Net.SecurityProtocolType]::Tls12
    $ComponentRecords = @()
    $FileRecords = @()

    foreach ($Component in $Manifest.components) {
        $Uri = [Uri][string]$Component.url
        if ($Uri.Scheme -ne 'https' -or $Uri.Host -ne $DownloadHost) {
            throw "Refusing non-official NVIDIA download URL: $Uri"
        }
        $ExpectedHash = ([string]$Component.sha256).ToLowerInvariant()
        if ($ExpectedHash -notmatch '^[0-9a-f]{64}$') {
            throw "Invalid SHA-256 for $($Component.id)"
        }

        $ArchivePath = Join-Path $WorkRoot (
            [string]$Component.id + '.zip')
        $ExtractPath = Join-Path $WorkRoot (
            [string]$Component.id + '-expanded')
        Write-Host ("Downloading {0} {1}..." -f
            $Component.id, $Component.version)
        Invoke-WebRequest -UseBasicParsing -Uri $Uri `
            -OutFile $ArchivePath

        $ActualHash = (Get-FileHash -LiteralPath $ArchivePath `
            -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($ActualHash -ne $ExpectedHash) {
            throw ("SHA-256 mismatch for {0}. Expected {1}, got {2}." -f
                $Component.id, $ExpectedHash, $ActualHash)
        }
        Expand-Archive -LiteralPath $ArchivePath `
            -DestinationPath $ExtractPath -Force

        foreach ($FileName in $Component.required_files) {
            $Matches = @(Get-ChildItem -LiteralPath $ExtractPath `
                -Recurse -File -Filter ([string]$FileName))
            if ($Matches.Count -ne 1) {
                throw ("Expected exactly one {0} in {1}, found {2}." -f
                    $FileName, $Component.id, $Matches.Count)
            }
            $Destination = Join-Path $OutputRoot $FileName
            Copy-Item -LiteralPath $Matches[0].FullName `
                -Destination $Destination -Force
            $FileHash = (Get-FileHash -LiteralPath $Destination `
                -Algorithm SHA256).Hash.ToLowerInvariant()
            $FileRecords += [ordered]@{
                name = [string]$FileName
                sha256 = $FileHash
                component = [string]$Component.id
            }
        }

        $License = Get-ChildItem -LiteralPath $ExtractPath -Recurse -File |
            Where-Object {
                $_.Name -ieq 'LICENSE' -or
                $_.Name -ieq 'LICENSE.txt'
            } |
            Select-Object -First 1
        if (-not $License) {
            throw "NVIDIA archive lacks a license: $($Component.id)"
        }
        $LicenseName = 'LICENSE-' + [string]$Component.id + '.txt'
        Copy-Item -LiteralPath $License.FullName `
            -Destination (Join-Path $OutputRoot $LicenseName) -Force
        $FileRecords += [ordered]@{
            name = $LicenseName
            sha256 = (Get-FileHash -LiteralPath (
                Join-Path $OutputRoot $LicenseName) `
                -Algorithm SHA256).Hash.ToLowerInvariant()
            component = [string]$Component.id
        }
        $ComponentRecords += [ordered]@{
            id = [string]$Component.id
            version = [string]$Component.version
            source = [string]$Component.url
            archive_sha256 = $ExpectedHash
        }
    }

    [ordered]@{
        schema_version = 1
        generated_at = (Get-Date).ToString('o')
        license = [string]$Manifest.license
        source_manifest = 'config/nvidia_runtime_manifest.json'
        components = $ComponentRecords
        files = $FileRecords
    } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (
        Join-Path $OutputRoot 'bundle-manifest.json') -Encoding UTF8
} finally {
    if (Test-Path -LiteralPath $WorkRoot) {
        Remove-Item -LiteralPath $WorkRoot -Recurse -Force
    }
}

Write-Host "NVIDIA_RUNTIME_BUNDLE=$OutputRoot"
