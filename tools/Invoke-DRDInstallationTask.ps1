[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ConfigurationScript,
    [Parameter(Mandatory = $true)]
    [string]$CompletionPath,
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
$exitCode = 1
$utf8 = [System.Text.UTF8Encoding]::new($false)

function Write-FailureStatus {
    param([string]$Message)
    if ([string]::IsNullOrWhiteSpace($StatusPath)) { return }
    $prefix = if ($StatusLanguage -eq 'german') {
        'Hardware-Qualifizierung fehlgeschlagen:'
    } else {
        'Hardware qualification failed:'
    }
    [System.IO.File]::WriteAllText($StatusPath, "$prefix $Message", $utf8)
}

try {
    $arguments = @{
        InstallRoot = $InstallRoot
        RuntimeMode = $RuntimeMode
        PreferredRuntime = $PreferredRuntime
        BenchmarkProfile = $BenchmarkProfile
        StatusPath = $StatusPath
        StatusLanguage = $StatusLanguage
    }
    if (-not [string]::IsNullOrWhiteSpace($OctaveExecutable)) {
        $arguments.OctaveExecutable = $OctaveExecutable
    }
    if (-not [string]::IsNullOrWhiteSpace($MatlabExecutable)) {
        $arguments.MatlabExecutable = $MatlabExecutable
    }
    if (-not [string]::IsNullOrWhiteSpace($ConfigPathOverride)) {
        $arguments.ConfigPathOverride = $ConfigPathOverride
    }
    & $ConfigurationScript @arguments
    $exitCode = 0
} catch {
    Write-FailureStatus $_.Exception.Message
    [Console]::Error.WriteLine($_.Exception.ToString())
} finally {
    $parent = Split-Path -Parent $CompletionPath
    if ($parent) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    [System.IO.File]::WriteAllText($CompletionPath, [string]$exitCode, $utf8)
}

exit $exitCode
