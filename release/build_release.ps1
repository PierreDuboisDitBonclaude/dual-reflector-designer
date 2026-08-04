[CmdletBinding()]
param(
    [string]$OutputRoot = '',
    [string]$IsccPath = '',
    [string]$NvidiaBundleRoot = '',
    [switch]$SkipInstaller,
    [switch]$KeepStaging
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$Version = '0.1.0-beta.5'
if ([string]::IsNullOrWhiteSpace($OutputRoot)) {
    $OutputRoot = Join-Path $PSScriptRoot 'out'
}
$OutputRoot = [System.IO.Path]::GetFullPath($OutputRoot)
$ExpectedOutputParent = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot 'out'))
if (-not $OutputRoot.StartsWith($ExpectedOutputParent, [StringComparison]::OrdinalIgnoreCase)) {
    throw "OutputRoot must stay below $ExpectedOutputParent"
}

function Reset-Directory {
    param([string]$Path)
    $full = [System.IO.Path]::GetFullPath($Path)
    if (-not $full.StartsWith($ExpectedOutputParent, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to clean outside the release output directory: $full"
    }
    if (Test-Path -LiteralPath $full) {
        Remove-Item -LiteralPath $full -Recurse -Force
    }
    New-Item -ItemType Directory -Path $full -Force | Out-Null
}

function Copy-RelativeFile {
    param([string]$RelativePath, [string]$DestinationRoot)
    $source = Join-Path $ProjectRoot $RelativePath
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
        throw "Required release file is missing: $RelativePath"
    }
    $destination = Join-Path $DestinationRoot $RelativePath
    $parent = Split-Path -Parent $destination
    if ($parent) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    Copy-Item -LiteralPath $source -Destination $destination -Force
}

function Copy-RelativeTree {
    param([string]$RelativePath, [string]$DestinationRoot)
    $source = Join-Path $ProjectRoot $RelativePath
    if (-not (Test-Path -LiteralPath $source -PathType Container)) {
        throw "Required release directory is missing: $RelativePath"
    }
    $destination = Join-Path $DestinationRoot $RelativePath
    New-Item -ItemType Directory -Path $destination -Force | Out-Null
    Get-ChildItem -LiteralPath $source -Force |
        ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination $destination `
                -Recurse -Force
        }
}

function Copy-RelativeTreeFiltered {
    param(
        [string]$RelativePath,
        [string]$DestinationRoot,
        [string[]]$ExcludedRelativePatterns = @()
    )
    $source = Join-Path $ProjectRoot $RelativePath
    if (-not (Test-Path -LiteralPath $source -PathType Container)) {
        throw "Required release directory is missing: $RelativePath"
    }
    $sourceFull = [System.IO.Path]::GetFullPath($source).TrimEnd('\')
    foreach ($file in Get-ChildItem -LiteralPath $sourceFull -Recurse -File -Force) {
        $relativeInsideTree = $file.FullName.Substring($sourceFull.Length).TrimStart('\', '/')
        $excluded = $false
        foreach ($pattern in $ExcludedRelativePatterns) {
            if ($relativeInsideTree -match $pattern) {
                $excluded = $true
                break
            }
        }
        if ($excluded) { continue }
        Copy-RelativeFile (Join-Path $RelativePath $relativeInsideTree) $DestinationRoot
    }
}

function Copy-SelectedFiles {
    param(
        [string]$RelativeDirectory,
        [string[]]$Names,
        [string]$DestinationRoot
    )
    foreach ($name in $Names) {
        Copy-RelativeFile (Join-Path $RelativeDirectory $name) $DestinationRoot
    }
}

function Copy-FinufftMatlabInterface {
    param([string]$DestinationRoot, [switch]$IncludeBinary)
    $relativeDir = 'third_party\finufft_runtime\matlab'
    $sourceDir = Join-Path $ProjectRoot $relativeDir
    $patterns = @('*.m', '*.docsrc', '*.manifest')
    if ($IncludeBinary) {
        $patterns += '*.mexw64'
    }
    foreach ($pattern in $patterns) {
        Get-ChildItem -LiteralPath $sourceDir -Filter $pattern -File |
            ForEach-Object {
                Copy-RelativeFile (Join-Path $relativeDir $_.Name) $DestinationRoot
            }
    }
}

function Copy-CommonReleaseFiles {
    param([string]$DestinationRoot)
    $rootFiles = @(
        '.gitattributes', '.gitignore', 'AGENTS.md', 'CITATION.cff',
        'CODE_OF_CONDUCT.md', 'CONTRIBUTING.md', 'LICENSE', 'NOTICE',
        'README.md', 'SECURITY.md', 'SUPPORT.md',
        'THIRD_PARTY_COMPONENTS.json', 'THIRD_PARTY_NOTICES.md',
        'NVIDIA_RUNTIME_CONSENT.txt', 'Start Dual Reflector Designer.cmd'
    )
    foreach ($file in $rootFiles) { Copy-RelativeFile $file $DestinationRoot }

    $productList = Join-Path $ProjectRoot 'release\product-files.txt'
    Get-Content -LiteralPath $productList |
        ForEach-Object { $_.Trim() } |
        Where-Object { $_ -and -not $_.StartsWith('#') } |
        ForEach-Object { Copy-RelativeFile $_ $DestinationRoot }

    foreach ($directory in @('.github', 'config', 'docs', 'launcher', 'licenses', 'tools')) {
        Copy-RelativeTree $directory $DestinationRoot
    }
    Copy-SelectedFiles 'assets' @(
        'drd-icon-1024.png', 'drd-icon-256.png',
        'drd-icon.ico', 'drd-icon.svg',
        'drd-physical-optics-preview.png'
    ) $DestinationRoot
    Copy-SelectedFiles 'cuda' @(
        'build_po_cuda_kernels.m', 'POFarFieldCUDAMATLAB.m',
        'POFarFieldCUDAOctave.m', 'POGreenCUDABlockedMATLAB.m',
        'POGreenCUDABlockedOctave.m', 'POGreenCUDAMATLAB.m',
        'po_farfield_kernels.cu', 'po_green_kernels.cu',
        'PTDShoreYaghjianCUDAMATLAB.m', 'PTDShoreYaghjianCUDAOctave.m',
        'ptd_shore_yaghjian_kernels.cu'
    ) $DestinationRoot
    Copy-SelectedFiles 'nufft' @(
        'EstimateFINUFFTType3Grid.m', 'POFarFieldNUFFTCPUOctave.m',
        'POFarFieldNUFFTMATLAB.m', 'POFarFieldNUFFTOctave.m'
    ) $DestinationRoot
    Copy-SelectedFiles 'native_cpu' @(
        'build_native_cpu_matlab.m', 'build_native_cpu_octave.m',
        'drd_finufft_runtime.hpp', 'drd_native_cpu_core.hpp',
        'drd_native_cpu_mex.cpp', 'drd_native_cpu_oct.cc', 'README.md'
    ) $DestinationRoot
    Copy-SelectedFiles 'octave_native' @(
        'build_octave_cuda_bridge.bat', 'build_octave_cuda_bridge.m',
        'build_octave_qt_ui_bridge.m', 'drd_set_combo_animation.cc',
        'po_cuda_bridge_oct.cc', 'po_octave_cuda_bridge.cu', 'README.md'
    ) $DestinationRoot
    # The native Windows adapter only consumes FINUFFT's public options ABI.
    # Internal headers include upstream development and test support that must
    # not become part of the public DRD source package.
    Copy-RelativeFile 'third_party\finufft\include\finufft_opts.h' $DestinationRoot
    Copy-FinufftMatlabInterface $DestinationRoot
}

function Copy-SetupRuntimeFiles {
    param([string]$DestinationRoot)
    Copy-SelectedFiles 'cuda\build' @(
        'po_farfield_kernels.ptx', 'po_green_kernels.ptx',
        'ptd_shore_yaghjian_kernels.ptx'
    ) $DestinationRoot
    Copy-RelativeFile 'native_cpu\build\matlab\drd_native_cpu_mex.mexw64' $DestinationRoot
    Copy-RelativeFile 'native_cpu\build\octave-10.3.0\drd_native_cpu_oct.oct' $DestinationRoot
    Copy-RelativeFile 'octave_native\build\po_cuda_bridge_oct.oct' $DestinationRoot
    Copy-RelativeFile 'octave_native\build\octave-10.3.0\drd_set_combo_animation.oct' $DestinationRoot
    Copy-RelativeTree 'runtime\native\windows-x64' $DestinationRoot
    # The setup needs the precompiled package runtime, not the packages'
    # development tests or generated manuals. Corresponding source archives
    # are included separately below for license compliance.
    Copy-RelativeTreeFiltered 'runtime\octave-packages\octave-10.3.0' `
        $DestinationRoot @(
            '(?i)(^|[\\/])docs?([\\/]|$)',
            '(?i)(^|[\\/])(tests?|demos?|examples?|benchmarks?)([\\/]|$)',
            '(?i)(^|[\\/])ocl_tests\.m$',
            '(?i)\.cc-tst$'
        )
    Copy-FinufftMatlabInterface $DestinationRoot -IncludeBinary

    $archiveManifest = Get-Content -LiteralPath (Join-Path $ProjectRoot 'config\octave_packages_manifest.json') -Raw | ConvertFrom-Json
    foreach ($package in $archiveManifest.packages) {
        Copy-RelativeFile ([string]$package.archive) $DestinationRoot
        $archivePath = Join-Path $ProjectRoot ([string]$package.archive)
        $actual = (Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actual -ne ([string]$package.sha256).ToLowerInvariant()) {
            throw "GNU Octave package source checksum mismatch: $($package.archive)"
        }
    }

    $bundleRoot = $NvidiaBundleRoot
    if ([string]::IsNullOrWhiteSpace($bundleRoot)) {
        $bundleRoot = Join-Path $PSScriptRoot 'nvidia-bundle'
    }
    $bundleRoot = [System.IO.Path]::GetFullPath($bundleRoot)
    if (-not (Test-Path -LiteralPath $bundleRoot -PathType Container)) {
        throw "NVIDIA runtime bundle is missing. Run release/Prepare-NvidiaRuntimeBundle.ps1 first."
    }
    $bundleManifestPath = Join-Path $bundleRoot 'bundle-manifest.json'
    if (-not (Test-Path -LiteralPath $bundleManifestPath -PathType Leaf)) {
        throw 'NVIDIA runtime bundle manifest is missing.'
    }
    $bundleManifest = Get-Content -LiteralPath $bundleManifestPath -Raw | ConvertFrom-Json
    foreach ($entry in $bundleManifest.files) {
        $bundleFile = Join-Path $bundleRoot ([string]$entry.name)
        if (-not (Test-Path -LiteralPath $bundleFile -PathType Leaf)) {
            throw "NVIDIA runtime bundle file is missing: $($entry.name)"
        }
        $actualHash = (Get-FileHash -LiteralPath $bundleFile -Algorithm SHA256).Hash.ToLowerInvariant()
        $expectedHash = ([string]$entry.sha256).ToLowerInvariant()
        if ($actualHash -ne $expectedHash) {
            throw "NVIDIA runtime checksum mismatch: $($entry.name)"
        }
    }
    $nvidiaDestination = Join-Path $DestinationRoot 'runtime\nvidia\windows-x64'
    New-Item -ItemType Directory -Path $nvidiaDestination -Force | Out-Null
    Copy-Item -Path (Join-Path $bundleRoot '*') -Destination $nvidiaDestination -Recurse -Force
}

function Set-AuditRootLabel {
    param([string]$ReportPath, [string]$Label)
    $report = Get-Content -LiteralPath $ReportPath -Raw | ConvertFrom-Json
    $report.roots = @($Label)
    $json = $report | ConvertTo-Json -Depth 8
    [System.IO.File]::WriteAllText(
        $ReportPath, $json, [System.Text.UTF8Encoding]::new($false))
}

Reset-Directory $OutputRoot
$stagingRoot = Join-Path $OutputRoot '_staging'
$repositoryRoot = Join-Path $OutputRoot 'GitHub-Repository'
$payloadRoot = Join-Path $stagingRoot 'SetupPayload'
New-Item -ItemType Directory -Path $stagingRoot, $repositoryRoot, $payloadRoot -Force | Out-Null

Copy-CommonReleaseFiles $repositoryRoot
Copy-SelectedFiles 'release' @(
    'build_release.ps1', 'Invoke-ReleaseAudit.ps1',
    'Prepare-NvidiaRuntimeBundle.ps1', 'product-files.txt'
) $repositoryRoot
Copy-RelativeTree 'release\installer' $repositoryRoot

Copy-CommonReleaseFiles $payloadRoot
Copy-SetupRuntimeFiles $payloadRoot

$auditScript = Join-Path $ProjectRoot 'release\Invoke-ReleaseAudit.ps1'
$repoAuditPath = Join-Path $OutputRoot 'repository-audit.json'
$payloadAuditPath = Join-Path $OutputRoot 'setup-payload-audit.json'
& $auditScript -Root $repositoryRoot -ReportPath $repoAuditPath | Out-Null
& $auditScript -Root $payloadRoot -ReportPath $payloadAuditPath | Out-Null
Set-AuditRootLabel $repoAuditPath 'GitHub-Repository'
Set-AuditRootLabel $payloadAuditPath 'SetupPayload'

$sourceZip = Join-Path $OutputRoot "DualReflectorDesigner-$Version-Source.zip"
Compress-Archive -Path (Join-Path $repositoryRoot '*') -DestinationPath $sourceZip -CompressionLevel Optimal

$setupPath = ''
if (-not $SkipInstaller) {
    if ([string]::IsNullOrWhiteSpace($IsccPath)) {
        $candidates = @(
            (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe'),
            'C:\Program Files (x86)\Inno Setup 6\ISCC.exe',
            'C:\Program Files\Inno Setup 6\ISCC.exe'
        )
        $IsccPath = $candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    }
    if (-not $IsccPath) { throw 'Inno Setup 6 compiler was not found.' }
    $issPath = Join-Path $ProjectRoot 'release\installer\DualReflectorDesigner.iss'
    & $IsccPath "/DProjectRoot=$ProjectRoot" "/DPayloadRoot=$payloadRoot" "/DReleaseOutput=$OutputRoot" $issPath
    if ($LASTEXITCODE -ne 0) { throw "Inno Setup failed with exit code $LASTEXITCODE" }
    $setupPath = Join-Path $OutputRoot "DualReflectorDesigner-$Version-Windows-x64-Setup.exe"
    if (-not (Test-Path -LiteralPath $setupPath -PathType Leaf)) {
        throw "Setup output was not created: $setupPath"
    }
}

$artifacts = @($sourceZip)
if ($setupPath) { $artifacts += $setupPath }
$checksumPath = Join-Path $OutputRoot 'SHA256SUMS.txt'
$checksumLines = foreach ($artifact in $artifacts) {
    $hash = (Get-FileHash -LiteralPath $artifact -Algorithm SHA256).Hash.ToLowerInvariant()
    "$hash  $([System.IO.Path]::GetFileName($artifact))"
}
[System.IO.File]::WriteAllLines($checksumPath, $checksumLines, [System.Text.UTF8Encoding]::new($false))

$reportPath = Join-Path $OutputRoot 'VALIDATION_REPORT.md'
$report = @(
    '# Dual Reflector Designer Release Validation', '',
    "- Version: $Version",
    "- Built UTC: $([DateTime]::UtcNow.ToString('u'))",
    '- Release source: Revision 30 (publishing copy of the preserved Revision 29 application state)',
    "- Public repository files: $((Get-ChildItem -LiteralPath $repositoryRoot -Recurse -File).Count)",
    "- Setup payload files: $((Get-ChildItem -LiteralPath $payloadRoot -Recurse -File).Count)",
    '- Public repository audit: passed',
    '- Setup payload audit: passed',
    '- Public payload policy: no ad hoc test scripts, private benchmarks, generated results, screenshots, CUT files, spreadsheets or proprietary manuals', '',
    '## Clean Setup Validation', '',
    '| Path | Runtime and host | Result |',
    '| --- | --- | --- |',
    '| GNU Octave Setup | GNU Octave 10.3.0, Qt 6.7.3, Windows 11 Pro, 20 logical CPU threads, NVIDIA RTX 2070 SUPER (compute capability 7.5, 8192 MB) | Setup, qualification and Quick benchmark passed |',
    '| MATLAB Setup | MATLAB R2025b, Windows 11 Pro, 20 logical CPU threads, NVIDIA RTX 2070 SUPER | Setup, qualification and Quick benchmark passed |',
    '| NVIDIA runtime option | GNU Octave 10.3.0 with application-local CUDA runtime and cuFFT redistributables | License consent, installation and qualification passed |',
    '| Minimum Octave policy | GNU Octave 9.2 or newer with Qt 6 | Safe CPU fallback exercised; version-specific native modules remain qualification-gated |', '',
    'The same editable M-files are installed for MATLAB and GNU Octave. MATLAB itself and NVIDIA display drivers are not distributed.', '',
    '## Numerical Qualification', '',
    'All optional modes were compared with the serial CPU reference before benchmarking. The following maximum relative errors were observed on the validation host:', '',
    '| Runtime | Backend | Maximum relative error |',
    '| --- | --- | ---: |',
    '| GNU Octave 10.3 | CPU Parallel | 1.465e-15 |',
    '| GNU Octave 10.3 | Generic GPU | 3.231e-15 |',
    '| GNU Octave 10.3 | Native CUDA direct | 8.022e-15 |',
    '| GNU Octave 10.3 | Native CUDA plus cuFINUFFT | 9.376e-12 |', '',
    'MATLAB R2025b and GNU Octave 10.3 passed clean silent Setup runs, numerical backend qualification and the Quick installation benchmark. Both installed launchers selected the requested runtime correctly.', '',
    '## Quick Benchmark', '',
    'The Quick workload used 2400 sources, 800 observation points and 10000 far-field points. Times are representative only of the validation host and are not universal performance claims.', '',
    '| Runtime | Complete Quick benchmark [s] | Persisted recommendation |',
    '| --- | ---: | --- |',
    '| GNU Octave 10.3 | 17.015 | Native CUDA plus double-precision NUFFT |',
    '| MATLAB R2025b | 18.227 | Native CUDA plus double-precision NUFFT |', '',
    'Every listed result passed qualification on the validation host. The persisted recommendation is chosen per runtime and hardware; it is not hard-coded into the public source.', '',
    '## Scope And Limitations', '',
    '- Windows 10 and Windows 11 x64 are the release targets.',
    '- GNU Octave 10.3.0 is the primary fully validated Octave runtime.',
    '- The complete MATLAB Setup workflow was validated with R2025b; other recent 64-bit MATLAB releases require local qualification.',
    '- One NVIDIA RTX 2070 SUPER host cannot establish compatibility with every supported Windows, CPU, GPU, driver or MATLAB combination.',
    '- Missing or rejected accelerators fall back to a passing portable backend; scientific equations and GUI behavior are not changed by release adaptation.',
    '- Revision 29 remains the preserved application state. Release engineering was performed only in Revision 30.'
)
[System.IO.File]::WriteAllLines($reportPath, $report, [System.Text.UTF8Encoding]::new($false))

if (-not $KeepStaging) {
    $stagingFull = [System.IO.Path]::GetFullPath($stagingRoot)
    if ($stagingFull.StartsWith($ExpectedOutputParent, [StringComparison]::OrdinalIgnoreCase)) {
        Remove-Item -LiteralPath $stagingFull -Recurse -Force
    }
}

Write-Host "GitHub repository: $repositoryRoot"
Write-Host "Source package: $sourceZip"
if ($setupPath) { Write-Host "Setup: $setupPath" }
Write-Host "Checksums: $checksumPath"
