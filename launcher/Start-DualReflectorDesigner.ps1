[CmdletBinding()]
param(
    [ValidateSet('auto', 'octave', 'matlab')]
    [string]$Runtime = 'auto',
    [switch]$DiagnoseOnly,
    [switch]$Wait,
    [string]$ConfigPathOverride = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProjectDir = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($ConfigPathOverride)) {
    $ConfigDir = Join-Path $env:LOCALAPPDATA 'DualReflectorDesigner'
    $ConfigPath = Join-Path $ConfigDir 'launcher.json'
} else {
    $ConfigPath = [System.IO.Path]::GetFullPath($ConfigPathOverride)
    $ConfigDir = Split-Path -Parent $ConfigPath
}

function Get-SavedConfiguration {
    if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) { return $null }
    try { return Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json }
    catch { return $null }
}

function Add-Candidate {
    param(
        [System.Collections.Generic.List[object]]$List,
        [string]$Kind,
        [string]$Executable,
        [string]$Source
    )
    if ([string]::IsNullOrWhiteSpace($Executable) -or
            -not (Test-Path -LiteralPath $Executable -PathType Leaf)) { return }
    $resolved = (Resolve-Path -LiteralPath $Executable).Path
    if ($List | Where-Object { $_.Executable -ieq $resolved }) { return }
    $List.Add([pscustomobject]@{
        Kind = $Kind; Executable = $resolved; Source = $Source;
        Version = ''; QtVersion = ''; CliExecutable = ''
    })
}

function Find-Runtimes {
    $items = [System.Collections.Generic.List[object]]::new()
    $saved = Get-SavedConfiguration
    if ($saved) {
        if ($saved.PSObject.Properties.Name -contains 'OctaveExecutable') {
            Add-Candidate $items 'octave' ([string]$saved.OctaveExecutable) 'saved qualification'
        }
        if ($saved.PSObject.Properties.Name -contains 'MatlabExecutable') {
            Add-Candidate $items 'matlab' ([string]$saved.MatlabExecutable) 'saved qualification'
        }
    }
    $programRoots = @($env:ProgramFiles, ${env:ProgramFiles(x86)}) |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
        Select-Object -Unique
    foreach ($programRoot in $programRoots) {
        Get-ChildItem -LiteralPath (Join-Path $programRoot 'GNU Octave') -Directory `
                -ErrorAction SilentlyContinue | ForEach-Object {
            Add-Candidate $items 'octave' `
                (Join-Path $_.FullName 'mingw64\bin\octave-gui.exe') 'known install root'
        }
        Get-ChildItem -LiteralPath (Join-Path $programRoot 'MATLAB') -Directory `
                -ErrorAction SilentlyContinue | ForEach-Object {
            Add-Candidate $items 'matlab' `
                (Join-Path $_.FullName 'bin\matlab.exe') 'known install root'
        }
    }
    foreach ($name in @('octave-gui.exe', 'matlab.exe')) {
        Get-Command $name -All -ErrorAction SilentlyContinue | ForEach-Object {
            $kind = if ($name -like 'octave*') { 'octave' } else { 'matlab' }
            Add-Candidate $items $kind $_.Source 'PATH'
        }
    }
    foreach ($registryRoot in @(
        'HKLM:\SOFTWARE\MathWorks\MATLAB',
        'HKLM:\SOFTWARE\WOW6432Node\MathWorks\MATLAB',
        'HKCU:\SOFTWARE\MathWorks\MATLAB'
    )) {
        Get-ChildItem $registryRoot -ErrorAction SilentlyContinue | ForEach-Object {
            $properties = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
            $rootProperty = if ($null -ne $properties) {
                $properties.PSObject.Properties['MATLABROOT']
            } else { $null }
            $root = if ($null -ne $rootProperty) {
                [string]$rootProperty.Value
            } else { '' }
            if (-not [string]::IsNullOrWhiteSpace($root)) {
                Add-Candidate $items 'matlab' (Join-Path $root 'bin\matlab.exe') 'registry'
            }
        }
    }
    return @($items)
}

function Convert-VersionKey {
    param([string]$Value)
    $parts = @([regex]::Matches($Value, '\d+') | ForEach-Object { [int]$_.Value })
    while ($parts.Count -lt 3) { $parts += 0 }
    return [version]("{0}.{1}.{2}" -f $parts[0], $parts[1], $parts[2])
}

function Test-AndDescribeRuntime {
    param([object]$Candidate)
    $savedPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        if ($Candidate.Kind -eq 'octave') {
            $cli = Join-Path (Split-Path -Parent $Candidate.Executable) 'octave-cli.exe'
            if (-not (Test-Path -LiteralPath $cli -PathType Leaf)) { return $false }
            $expression = "disp(['DRD_VERSION=' OCTAVE_VERSION]);"
            $output = @(& $cli --no-gui --quiet --eval $expression 2>&1)
            $exitCode = $LASTEXITCODE
            $Candidate.CliExecutable = $cli
            $Candidate.Version = ([regex]::Match(($output -join "`n"), 'DRD_VERSION=([^\r\n]+)')).Groups[1].Value.Trim()
            $qtDll = Join-Path (Split-Path -Parent $Candidate.Executable) 'Qt6Core.dll'
            $Candidate.QtVersion = if (Test-Path -LiteralPath $qtDll -PathType Leaf) {
                (Get-Item -LiteralPath $qtDll).VersionInfo.ProductVersion
            } else { '' }
            if ($exitCode -ne 0 -or -not $Candidate.Version -or
                    (Convert-VersionKey $Candidate.Version) -lt [version]'9.2.0') { return $false }
            if (-not $Candidate.QtVersion -or
                    (Convert-VersionKey $Candidate.QtVersion).Major -lt 6) { return $false }
        } else {
            $output = @(& $Candidate.Executable -batch "disp(['DRD_RELEASE=' version('-release')])" 2>&1)
            $exitCode = $LASTEXITCODE
            $Candidate.Version = ([regex]::Match(($output -join "`n"), 'DRD_RELEASE=([^\r\n]+)')).Groups[1].Value.Trim()
            $Candidate.CliExecutable = $Candidate.Executable
            if ($exitCode -ne 0 -or -not $Candidate.Version) { return $false }
        }
    } finally {
        $ErrorActionPreference = $savedPreference
    }
    return $true
}

function Candidate-Rank {
    param([object]$Candidate, [object]$Saved)
    $rank = 0
    if ($Saved -and $Saved.PSObject.Properties.Name -contains 'Executable' -and
            ([string]$Saved.Executable -ieq $Candidate.Executable)) { $rank += 1000000 }
    if ($Candidate.Kind -eq 'octave' -and $Candidate.Version -eq '10.3.0') { $rank += 100000 }
    if ($Candidate.Kind -eq 'octave') { $rank += 10000 }
    $rank += [int]((Convert-VersionKey $Candidate.Version).Major * 100 +
        (Convert-VersionKey $Candidate.Version).Minor)
    return $rank
}

$saved = Get-SavedConfiguration
$valid = [System.Collections.Generic.List[object]]::new()
foreach ($candidate in Find-Runtimes) {
    if ($Runtime -ne 'auto' -and $candidate.Kind -ne $Runtime) { continue }
    if (Test-AndDescribeRuntime $candidate) { $valid.Add($candidate) }
}
if ($Runtime -eq 'auto' -and $saved -and
        $saved.PSObject.Properties.Name -contains 'PreferredKind' -and
        [string]$saved.PreferredKind) {
    $preferredKind = [string]$saved.PreferredKind
    $preferred = @($valid | Where-Object { $_.Kind -eq $preferredKind })
    if ($preferred.Count -gt 0) { $valid = [System.Collections.Generic.List[object]]@($preferred) }
}
$selected = $valid | Sort-Object { Candidate-Rank $_ $saved } -Descending | Select-Object -First 1

Write-Host 'Dual Reflector Designer runtime discovery'
foreach ($candidate in $valid) {
    Write-Host ("  {0,-7} {1,-10} Qt {2,-8} {3}" -f
        $candidate.Kind, $candidate.Version, $candidate.QtVersion, $candidate.Executable)
}
if (-not $selected) {
    Write-Error 'No supported GNU Octave or MATLAB runtime was found.'
    Write-Host 'GNU Octave 9.2 or newer with Qt 6 is required; 10.3.0 is the primary tested release.'
    if (-not $DiagnoseOnly) {
        Start-Process 'https://octave.org/news/release/2025/10/01/octave-10.3.0-released.html'
    }
    exit 2
}

New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null
$configuration = [ordered]@{}
if ($saved) {
    foreach ($property in $saved.PSObject.Properties) {
        $configuration[$property.Name] = $property.Value
    }
}
$configuration['SchemaVersion'] = 3
$configuration['PreferredKind'] = $selected.Kind
$configuration['Executable'] = $selected.Executable
$configuration['LastSelected'] = $selected
$configurationJson = $configuration | ConvertTo-Json -Depth 30
[System.IO.File]::WriteAllText($ConfigPath, $configurationJson + [Environment]::NewLine,
    [System.Text.UTF8Encoding]::new($false))
Write-Host "Selected: $($selected.Kind) $($selected.Version)"
if ($DiagnoseOnly) { exit 0 }

if ($selected.Kind -eq 'octave') {
    $project = $ProjectDir.Replace('\', '/').Replace("'", "''")
    $arguments = '--gui --eval "cd(''{0}''); start_drd;"' -f $project
} else {
    $project = $ProjectDir -replace '"', '\"'
    $expression = "try, start_drd; catch err, disp(getReport(err,'extended')); end"
    $arguments = '-sd "{0}" -r "{1}"' -f $project, ($expression -replace '"', '\"')
}
$startInfo = [System.Diagnostics.ProcessStartInfo]::new()
$startInfo.FileName = $selected.Executable
$startInfo.WorkingDirectory = $ProjectDir
$startInfo.UseShellExecute = $false
$startInfo.Arguments = $arguments
$process = [System.Diagnostics.Process]::Start($startInfo)
if (-not $process) { throw "The selected runtime could not be started: $($selected.Executable)" }
if ($Wait) { $process.WaitForExit(); exit $process.ExitCode }
