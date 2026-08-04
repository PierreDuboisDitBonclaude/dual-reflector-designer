[CmdletBinding()]
param(
    [string]$InstallRoot = '',
    [switch]$AcceptNvidiaLicense,
    [switch]$CheckOnly,
    [string]$OfflineBundleRoot = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$ProjectRoot = [System.IO.Path]::GetFullPath(
    (Split-Path -Parent $PSScriptRoot))
if ([string]::IsNullOrWhiteSpace($InstallRoot)) {
    $InstallRoot = $ProjectRoot
}
$InstallRoot = [System.IO.Path]::GetFullPath($InstallRoot)
if (-not $InstallRoot.Equals(
        $ProjectRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "InstallRoot must be the application root: $ProjectRoot"
}

$ManifestPath = Join-Path $ProjectRoot `
    'config\nvidia_runtime_manifest.json'
$Manifest = Get-Content -LiteralPath $ManifestPath -Raw |
    ConvertFrom-Json
$RuntimeDir = Join-Path $InstallRoot 'runtime\nvidia\windows-x64'
$RequiredDlls = @(
    $Manifest.components |
    ForEach-Object { $_.required_files } |
    ForEach-Object { [string]$_ })

function Test-LocalRuntime {
    foreach ($fileName in $RequiredDlls) {
        if (-not (Test-Path -LiteralPath (
                Join-Path $RuntimeDir $fileName) -PathType Leaf)) {
            return $false
        }
    }
    return $true
}

if ($CheckOnly) {
    if (Test-LocalRuntime) {
        Write-Host "NVIDIA_RUNTIME_READY=$RuntimeDir"
        exit 0
    }
    Write-Host 'NVIDIA_RUNTIME_MISSING'
    exit 10
}
if (Test-LocalRuntime) {
    Write-Host "NVIDIA runtime is already complete: $RuntimeDir"
    exit 0
}
if (-not $AcceptNvidiaLicense) {
    throw ("Explicit acceptance of the NVIDIA CUDA EULA is required: " +
        [string]$Manifest.license)
}

$DownloadHost = 'developer.download.nvidia.com'
foreach ($component in $Manifest.components) {
    $uri = [Uri][string]$component.url
    if ($uri.Scheme -ne 'https' -or $uri.Host -ne $DownloadHost) {
        throw "Refusing non-official NVIDIA download URL: $uri"
    }
    if ([string]$component.sha256 -notmatch '^[0-9a-fA-F]{64}$') {
        throw "Invalid SHA-256 in NVIDIA manifest for $($component.id)"
    }
}

$TempRoot = [System.IO.Path]::GetFullPath(
    [System.IO.Path]::GetTempPath())
$WorkDir = Join-Path $TempRoot (
    'DualReflectorDesigner-Nvidia-' + [Guid]::NewGuid().ToString('N'))
$WorkDir = [System.IO.Path]::GetFullPath($WorkDir)
if (-not $WorkDir.StartsWith(
        $TempRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "Unsafe temporary directory: $WorkDir"
}

New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null
try {
    [Net.ServicePointManager]::SecurityProtocol = `
        [Net.SecurityProtocolType]::Tls12
    $StagedRuntime = Join-Path $WorkDir 'runtime'
    New-Item -ItemType Directory -Path $StagedRuntime -Force | Out-Null
    $InstalledComponents = @()

    if (-not [string]::IsNullOrWhiteSpace($OfflineBundleRoot)) {
        $OfflineBundleRoot = [System.IO.Path]::GetFullPath(
            $OfflineBundleRoot)
        $BundleManifestPath = Join-Path $OfflineBundleRoot `
            'bundle-manifest.json'
        if (-not (Test-Path -LiteralPath $BundleManifestPath -PathType Leaf)) {
            throw "Offline NVIDIA bundle manifest is missing."
        }
        $BundleManifest = Get-Content -LiteralPath $BundleManifestPath -Raw |
            ConvertFrom-Json
        foreach ($File in $BundleManifest.files) {
            $SourcePath = Join-Path $OfflineBundleRoot ([string]$File.name)
            if (-not (Test-Path -LiteralPath $SourcePath -PathType Leaf)) {
                throw "Offline NVIDIA bundle file is missing: $($File.name)"
            }
            $ActualHash = (Get-FileHash -LiteralPath $SourcePath `
                -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($ActualHash -ne ([string]$File.sha256).ToLowerInvariant()) {
                throw "Offline NVIDIA bundle hash mismatch: $($File.name)"
            }
            Copy-Item -LiteralPath $SourcePath `
                -Destination (Join-Path $StagedRuntime $File.name) -Force
        }
        $InstalledComponents = @($BundleManifest.components)
    } else {
        foreach ($component in $Manifest.components) {
            $ArchivePath = Join-Path $WorkDir (
                [string]$component.id + '.zip')
            $ExtractPath = Join-Path $WorkDir (
                [string]$component.id + '-expanded')
            Write-Host ("Downloading {0} {1} from NVIDIA..." -f
                $component.id, $component.version)
            Invoke-WebRequest -UseBasicParsing -Uri ([string]$component.url) `
                -OutFile $ArchivePath

            $ActualHash = (Get-FileHash -LiteralPath $ArchivePath `
                -Algorithm SHA256).Hash.ToLowerInvariant()
            $ExpectedHash = ([string]$component.sha256).ToLowerInvariant()
            if ($ActualHash -ne $ExpectedHash) {
                throw ("SHA-256 mismatch for {0}. Expected {1}, received {2}." -f
                    $component.id, $ExpectedHash, $ActualHash)
            }
            Expand-Archive -LiteralPath $ArchivePath `
                -DestinationPath $ExtractPath -Force

            foreach ($fileName in $component.required_files) {
                $matches = @(Get-ChildItem -LiteralPath $ExtractPath `
                    -Recurse -File -Filter ([string]$fileName))
                if ($matches.Count -ne 1) {
                    throw ("Expected exactly one {0} in {1}, found {2}." -f
                        $fileName, $component.id, $matches.Count)
                }
                Copy-Item -LiteralPath $matches[0].FullName `
                    -Destination (Join-Path $StagedRuntime $fileName) -Force
            }

            $license = Get-ChildItem -LiteralPath $ExtractPath -Recurse -File |
                Where-Object {
                    $_.Name -ieq 'LICENSE' -or
                    $_.Name -ieq 'LICENSE.txt'
                } |
                Select-Object -First 1
            if (-not $license) {
                throw "NVIDIA archive lacks its component license: $($component.id)"
            }
            Copy-Item -LiteralPath $license.FullName -Destination (
                Join-Path $StagedRuntime (
                    'LICENSE-' + [string]$component.id + '.txt')) -Force
            $InstalledComponents += [ordered]@{
                id = [string]$component.id
                version = [string]$component.version
                source = [string]$component.url
                archive_sha256 = $ExpectedHash
            }
        }
    }

    foreach ($fileName in $RequiredDlls) {
        if (-not (Test-Path -LiteralPath (
                Join-Path $StagedRuntime $fileName) -PathType Leaf)) {
            throw "Staged NVIDIA runtime is incomplete: $fileName"
        }
    }
    New-Item -ItemType Directory -Path $RuntimeDir -Force | Out-Null
    Get-ChildItem -LiteralPath $StagedRuntime -File |
        Copy-Item -Destination $RuntimeDir -Force
    [ordered]@{
        schema_version = 1
        installed_at = (Get-Date).ToString('o')
        license = [string]$Manifest.license
        accepted_by_user = $true
        installation_scope = 'application-local'
        components = $InstalledComponents
    } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (
        Join-Path $RuntimeDir 'installation-record.json') -Encoding UTF8

    if (-not (Test-LocalRuntime)) {
        throw 'The installed NVIDIA runtime failed its final file check.'
    }
    Write-Host "NVIDIA_RUNTIME_INSTALLED=$RuntimeDir"
} finally {
    if (Test-Path -LiteralPath $WorkDir) {
        $ResolvedWorkDir = [System.IO.Path]::GetFullPath($WorkDir)
        if ($ResolvedWorkDir.StartsWith(
                $TempRoot, [System.StringComparison]::OrdinalIgnoreCase) -and
                (Split-Path -Leaf $ResolvedWorkDir) -like
                    'DualReflectorDesigner-Nvidia-*') {
            Remove-Item -LiteralPath $ResolvedWorkDir -Recurse -Force
        }
    }
}
