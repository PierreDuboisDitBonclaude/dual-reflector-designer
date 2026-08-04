[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$InstallRoot,

    [ValidateSet('auto', 'none', 'octave', 'matlab', 'both')]
    [string]$RuntimeMode = 'auto',

    [ValidateSet('auto', 'octave', 'matlab')]
    [string]$PreferredRuntime = 'auto',

    [ValidateSet('skip', 'quick', 'standard', 'extended')]
    [string]$BenchmarkProfile = 'quick',

    [string]$OctaveExecutable = '',
    [string]$MatlabExecutable = '',
    [string]$ConfigPathOverride = '',
    [string]$StatusPath = '',

    [ValidateSet('english', 'german')]
    [string]$StatusLanguage = 'english'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$InstallRoot = [System.IO.Path]::GetFullPath($InstallRoot)
if ([string]::IsNullOrWhiteSpace($ConfigPathOverride)) {
    $ConfigDir = Join-Path $env:LOCALAPPDATA 'DualReflectorDesigner'
    $ConfigPath = Join-Path $ConfigDir 'launcher.json'
} else {
    $ConfigPath = [System.IO.Path]::GetFullPath($ConfigPathOverride)
    $ConfigDir = Split-Path -Parent $ConfigPath
}
$DiagnosticsDir = Join-Path $ConfigDir 'diagnostics'
New-Item -ItemType Directory -Path $DiagnosticsDir -Force | Out-Null

function Write-InstallerStatus {
    param([string]$Key, [string]$Detail = '')
    if ([string]::IsNullOrWhiteSpace($StatusPath)) { return }
    $messages = if ($StatusLanguage -eq 'german') {
        @{
            Search = 'Installierte Berechnungsumgebungen werden gesucht.'
            Metadata = 'Laufzeitumgebung wird geprueft:'
            Probe = 'Numerische Funktionspruefung laeuft:'
            Select = 'Die schnellste bestandene Methode wird ausgewaehlt.'
            Benchmark = 'Leistungs-Benchmark laeuft:'
            Save = 'Hardwareprofil und sichere Voreinstellung werden gespeichert.'
            Complete = 'Hardware-Qualifizierung abgeschlossen.'
            Failed = 'Hardware-Qualifizierung fehlgeschlagen.'
        }
    } else {
        @{
            Search = 'Searching installed calculation runtimes.'
            Metadata = 'Inspecting calculation runtime:'
            Probe = 'Running numerical capability check:'
            Select = 'Selecting the fastest passing calculation mode.'
            Benchmark = 'Running performance benchmark:'
            Save = 'Saving the hardware profile and safe default.'
            Complete = 'Hardware qualification complete.'
            Failed = 'Hardware qualification failed.'
        }
    }
    $message = if ($messages.ContainsKey($Key)) { $messages[$Key] } else { $Key }
    if (-not [string]::IsNullOrWhiteSpace($Detail)) {
        $message = "$message $Detail"
    }
    $parent = Split-Path -Parent $StatusPath
    if ($parent) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    [System.IO.File]::WriteAllText(
        $StatusPath, $message, [System.Text.UTF8Encoding]::new($false))
}

function Resolve-Executable {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path) -or
            -not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return ''
    }
    return (Resolve-Path -LiteralPath $Path).Path
}

function Add-Candidate {
    param(
        [System.Collections.Generic.List[object]]$List,
        [string]$Kind,
        [string]$Executable,
        [string]$Source
    )
    $resolved = Resolve-Executable $Executable
    if (-not $resolved -or
            ($List | Where-Object { $_.Executable -ieq $resolved })) {
        return
    }
    $List.Add([pscustomobject]@{
        Kind = $Kind
        Executable = $resolved
        Source = $Source
    })
}

function Find-RuntimeCandidates {
    $items = [System.Collections.Generic.List[object]]::new()
    Add-Candidate $items 'octave' $OctaveExecutable 'installer selection'
    Add-Candidate $items 'matlab' $MatlabExecutable 'installer selection'

    $programRoots = @($env:ProgramFiles, ${env:ProgramFiles(x86)}) |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
        Select-Object -Unique
    foreach ($programRoot in $programRoots) {
        Get-ChildItem -LiteralPath (Join-Path $programRoot 'GNU Octave') -Directory `
                -ErrorAction SilentlyContinue | ForEach-Object {
            Add-Candidate $items 'octave' `
                (Join-Path $_.FullName 'mingw64\bin\octave-gui.exe') `
                'known install root'
        }
        Get-ChildItem -LiteralPath (Join-Path $programRoot 'MATLAB') -Directory `
                -ErrorAction SilentlyContinue | ForEach-Object {
            Add-Candidate $items 'matlab' `
                (Join-Path $_.FullName 'bin\matlab.exe') 'known install root'
        }
    }
    foreach ($name in @('octave-gui.exe', 'matlab.exe')) {
        Get-Command $name -All -ErrorAction SilentlyContinue |
            ForEach-Object {
                $kind = if ($name -like 'octave*') { 'octave' } else { 'matlab' }
                Add-Candidate $items $kind $_.Source 'PATH'
            }
    }
    foreach ($registryRoot in @(
        'HKLM:\SOFTWARE\MathWorks\MATLAB',
        'HKLM:\SOFTWARE\WOW6432Node\MathWorks\MATLAB',
        'HKCU:\SOFTWARE\MathWorks\MATLAB'
    )) {
        Get-ChildItem $registryRoot -ErrorAction SilentlyContinue |
            ForEach-Object {
                $properties = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
                $rootProperty = if ($null -ne $properties) {
                    $properties.PSObject.Properties['MATLABROOT']
                } else { $null }
                $root = if ($null -ne $rootProperty) {
                    [string]$rootProperty.Value
                } else { '' }
                if (-not [string]::IsNullOrWhiteSpace($root)) {
                    Add-Candidate $items 'matlab' `
                        (Join-Path $root 'bin\matlab.exe') 'registry'
                }
            }
    }
    return @($items)
}

function Convert-VersionKey {
    param([string]$Version)
    $parts = [regex]::Matches($Version, '\d+') |
        ForEach-Object { [int]$_.Value }
    while ($parts.Count -lt 3) { $parts += 0 }
    return [version]("{0}.{1}.{2}" -f $parts[0], $parts[1], $parts[2])
}

function Get-RuntimeMetadata {
    param([object]$Candidate)
    if ($Candidate.Kind -eq 'octave') {
        $runtimeDir = Split-Path -Parent $Candidate.Executable
        $cli = Join-Path $runtimeDir 'octave-cli.exe'
        if (-not (Test-Path -LiteralPath $cli -PathType Leaf)) {
            throw 'octave-cli.exe is missing beside octave-gui.exe.'
        }
        $expression = "disp(['DRD_VERSION=' OCTAVE_VERSION]);"
        $savedPreference = $ErrorActionPreference
        try {
            # Octave can emit a harmless shutdown diagnostic on stderr even
            # when the command succeeds. Qualification is based on exit code.
            $ErrorActionPreference = 'Continue'
            $output = @(& $cli --no-gui --quiet --eval $expression 2>&1)
            $exitCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $savedPreference
        }
        if ($exitCode -ne 0) { throw 'GNU Octave metadata probe failed.' }
        $version = ([regex]::Match(($output -join "`n"), 'DRD_VERSION=([^\r\n]+)')).Groups[1].Value.Trim()
        $qtDll = Join-Path $runtimeDir 'Qt6Core.dll'
        $qt = if (Test-Path -LiteralPath $qtDll -PathType Leaf) {
            (Get-Item -LiteralPath $qtDll).VersionInfo.ProductVersion
        } else { '' }
        if (-not $version) { throw 'GNU Octave did not report its version.' }
        if ((Convert-VersionKey $version) -lt [version]'9.2.0') {
            throw "GNU Octave $version is unsupported; version 9.2 or newer is required."
        }
        if (-not $qt -or (Convert-VersionKey $qt).Major -lt 6) {
            throw 'GNU Octave was not built with the required Qt 6 runtime.'
        }
        return [pscustomobject]@{
            Kind = 'octave'; Version = $version; QtVersion = $qt;
            GuiExecutable = $Candidate.Executable; CliExecutable = $cli;
            Source = $Candidate.Source
        }
    }

    $savedPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $output = @(& $Candidate.Executable -batch "disp(['DRD_RELEASE=' version('-release')])" 2>&1)
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $savedPreference
    }
    if ($exitCode -ne 0) { throw 'MATLAB metadata probe failed.' }
    $release = ([regex]::Match(($output -join "`n"), 'DRD_RELEASE=([^\r\n]+)')).Groups[1].Value.Trim()
    if (-not $release) { throw 'MATLAB did not report its release.' }
    return [pscustomobject]@{
        Kind = 'matlab'; Version = $release; QtVersion = '';
        GuiExecutable = $Candidate.Executable; CliExecutable = $Candidate.Executable;
        Source = $Candidate.Source
    }
}

function Invoke-RuntimeProbe {
    param([object]$Runtime)
    $kind = $Runtime.Kind
    $reportPath = Join-Path $DiagnosticsDir "$kind-installer-probe.json"
    $consolePath = Join-Path $DiagnosticsDir "$kind-installer-console.txt"
    Remove-Item -LiteralPath $reportPath -Force -ErrorAction SilentlyContinue
    $rootExpression = $InstallRoot.Replace('\', '/').Replace("'", "''")
    $reportExpression = $reportPath.Replace('\', '/').Replace("'", "''")
    $expression = "cd('$rootExpression'); DRDInstallerProbe('$reportExpression');"
    $savedPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        if ($kind -eq 'octave') {
            $runtimeOutput = @(& $Runtime.CliExecutable --no-gui --quiet --eval $expression 2>&1)
        } else {
            $runtimeOutput = @(& $Runtime.GuiExecutable -batch $expression 2>&1)
        }
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $savedPreference
    }
    $runtimeOutput | ForEach-Object { [string]$_ } |
        Set-Content -LiteralPath $consolePath -Encoding UTF8
    if ($exitCode -ne 0 -or -not (Test-Path -LiteralPath $reportPath -PathType Leaf)) {
        throw "$kind capability qualification failed."
    }
    return Get-Content -LiteralPath $reportPath -Raw | ConvertFrom-Json
}

function Invoke-HardwareBenchmark {
    param([object]$Runtime, [string]$Profile)
    if ($Profile -eq 'skip') { return $null }
    $profilePath = Join-Path $ConfigDir 'hardware_profile.json'
    $consolePath = Join-Path $DiagnosticsDir "$($Runtime.Kind)-benchmark-console.txt"
    $rootExpression = $InstallRoot.Replace('\', '/').Replace("'", "''")
    $pathExpression = $profilePath.Replace('\', '/').Replace("'", "''")
    $expression = "cd('$rootExpression'); DRDHardwareBenchmark('$Profile',struct('output_path','$pathExpression'));"
    $savedPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        if ($Runtime.Kind -eq 'octave') {
            $output = @(& $Runtime.CliExecutable --no-gui --quiet --eval $expression 2>&1)
        } else {
            $output = @(& $Runtime.GuiExecutable -batch $expression 2>&1)
        }
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $savedPreference
    }
    $output | ForEach-Object { [string]$_ } |
        Set-Content -LiteralPath $consolePath -Encoding UTF8
    if ($exitCode -ne 0 -or -not (Test-Path -LiteralPath $profilePath -PathType Leaf)) {
        throw "$($Runtime.Kind) hardware benchmark failed."
    }
    return Get-Content -LiteralPath $profilePath -Raw | ConvertFrom-Json
}

function Recommendation-Score {
    param([object]$Probe)
    if ($null -eq $Probe -or -not $Probe.probe_ok) { return -1 }
    switch ([string]$Probe.recommended_po_mode) {
        'cuda_nufft_fast' { return 50 }
        'cuda_direct_double' { return 40 }
        'gpu' { return 30 }
        'cpu_parallel' { return 20 }
        default { return 10 }
    }
}

Write-InstallerStatus 'Search'
$candidates = Find-RuntimeCandidates
$runtimeRecords = [System.Collections.Generic.List[object]]::new()
$errors = [System.Collections.Generic.List[string]]::new()
foreach ($candidate in $candidates) {
    if ($RuntimeMode -eq 'none' -or
            ($RuntimeMode -eq 'octave' -and $candidate.Kind -ne 'octave') -or
            ($RuntimeMode -eq 'matlab' -and $candidate.Kind -ne 'matlab')) {
        continue
    }
    try {
        Write-InstallerStatus 'Metadata' $candidate.Kind
        $metadata = Get-RuntimeMetadata $candidate
        Write-InstallerStatus 'Probe' "$($metadata.Kind) $($metadata.Version)"
        $probe = Invoke-RuntimeProbe $metadata
        $runtimeRecords.Add([pscustomobject]@{ Metadata = $metadata; Probe = $probe })
    } catch {
        $errors.Add("$($candidate.Kind) [$($candidate.Executable)]: $($_.Exception.Message)")
    }
}

$valid = @($runtimeRecords | Where-Object { $_.Probe.probe_ok })
Write-InstallerStatus 'Select'
$preferred = $null
if ($PreferredRuntime -ne 'auto') {
    $preferred = $valid | Where-Object { $_.Metadata.Kind -eq $PreferredRuntime } |
        Sort-Object { Recommendation-Score $_.Probe } -Descending | Select-Object -First 1
}
if (-not $preferred) {
    $preferred = $valid | Sort-Object { Recommendation-Score $_.Probe } -Descending |
        Select-Object -First 1
}
if (-not $preferred -and $RuntimeMode -ne 'none') {
    throw "No selected runtime passed qualification. $($errors -join ' ')"
}

$benchmark = $null
if ($preferred -and $BenchmarkProfile -ne 'skip') {
    try {
        $benchmarkDescription = if ($StatusLanguage -eq 'german') {
            switch ($BenchmarkProfile) {
                'quick' { '2.400 / 800 / 10.000 Punkte; meist 1-3 Min.' }
                'standard' { '4.800 / 1.600 / 20.000 Punkte; bis etwa 10 Min.' }
                'extended' { '9.600 / 3.200 / 40.000 Punkte; bis etwa 60 Min.' }
                default { $BenchmarkProfile }
            }
        } else {
            switch ($BenchmarkProfile) {
                'quick' { '2,400 / 800 / 10,000 points; usually 1-3 min.' }
                'standard' { '4,800 / 1,600 / 20,000 points; up to about 10 min.' }
                'extended' { '9,600 / 3,200 / 40,000 points; up to about 60 min.' }
                default { $BenchmarkProfile }
            }
        }
        Write-InstallerStatus 'Benchmark' `
            "$($preferred.Metadata.Kind), $BenchmarkProfile, $benchmarkDescription"
        $benchmark = Invoke-HardwareBenchmark $preferred.Metadata $BenchmarkProfile
    } catch {
        $errors.Add($_.Exception.Message)
    }
}

$octaveRecord = $valid | Where-Object { $_.Metadata.Kind -eq 'octave' } | Select-Object -First 1
$matlabRecord = $valid | Where-Object { $_.Metadata.Kind -eq 'matlab' } | Select-Object -First 1
$configuration = [ordered]@{
    SchemaVersion = 3
    PreferredKind = if ($preferred) { $preferred.Metadata.Kind } else { '' }
    Executable = if ($preferred) { $preferred.Metadata.GuiExecutable } else { '' }
    OctaveExecutable = if ($octaveRecord) { $octaveRecord.Metadata.GuiExecutable } else { '' }
    MatlabExecutable = if ($matlabRecord) { $matlabRecord.Metadata.GuiExecutable } else { '' }
    OctaveRuntime = if ($octaveRecord) { $octaveRecord.Metadata } else { $null }
    MatlabRuntime = if ($matlabRecord) { $matlabRecord.Metadata } else { $null }
    OctaveProbe = if ($octaveRecord) { $octaveRecord.Probe } else { $null }
    MatlabProbe = if ($matlabRecord) { $matlabRecord.Probe } else { $null }
    BenchmarkProfile = $BenchmarkProfile
    BenchmarkResult = $benchmark
    ProbeErrors = @($errors)
    ConfiguredAt = (Get-Date).ToUniversalTime().ToString('o')
}
Write-InstallerStatus 'Save'
$json = $configuration | ConvertTo-Json -Depth 30
$utf8 = [System.Text.UTF8Encoding]::new($false)
[System.IO.File]::WriteAllText($ConfigPath, $json + [Environment]::NewLine, $utf8)

$summary = @(
    "Preferred runtime: $($configuration.PreferredKind)",
    "GNU Octave: $(if ($octaveRecord) { $octaveRecord.Probe.summary } else { 'not qualified' })",
    "MATLAB: $(if ($matlabRecord) { $matlabRecord.Probe.summary } else { 'not qualified' })",
    "Benchmark profile: $BenchmarkProfile"
)
if ($benchmark) {
    $summary += "Benchmark recommendation: $($benchmark.recommendation.label)"
}
$summary += $errors | ForEach-Object { "Warning: $_" }
$summaryPath = Join-Path $DiagnosticsDir 'installation-summary.txt'
$summary | Set-Content -LiteralPath $summaryPath -Encoding UTF8

Write-Host "DRD_CONFIG_PATH=$ConfigPath"
Write-Host "DRD_PREFERRED_RUNTIME=$($configuration.PreferredKind)"
Write-Host "DRD_SUMMARY_PATH=$summaryPath"
Write-InstallerStatus 'Complete'
