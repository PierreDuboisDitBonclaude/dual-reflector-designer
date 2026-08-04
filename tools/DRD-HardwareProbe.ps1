[CmdletBinding()]
param(
    [string]$OutputPath = ''
)

$ErrorActionPreference = 'Stop'
$probeLines = [System.Collections.Generic.List[string]]::new()

function Write-ProbeValue {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name,

        [AllowEmptyString()]
        [string]$Value
    )

    $clean = $Value -replace '[\r\n=]', ' '
    $probeLines.Add(("{0}={1}" -f $Name, $clean.Trim()))
}

$exitCode = 0
try {
    $operatingSystem = Get-CimInstance Win32_OperatingSystem
    $processors = @(Get-CimInstance Win32_Processor)
    $computerSystem = Get-CimInstance Win32_ComputerSystem

    $physicalCores = ($processors |
        Measure-Object -Property NumberOfCores -Sum).Sum
    $logicalProcessors = ($processors |
        Measure-Object -Property NumberOfLogicalProcessors -Sum).Sum

    Write-ProbeValue -Name 'os_caption' -Value ([string]$operatingSystem.Caption)
    Write-ProbeValue -Name 'os_version' -Value ([string]$operatingSystem.Version)
    Write-ProbeValue -Name 'os_architecture' -Value ([string]$operatingSystem.OSArchitecture)
    Write-ProbeValue -Name 'computer_model' -Value (
        "{0} {1}" -f $computerSystem.Manufacturer, $computerSystem.Model)
    Write-ProbeValue -Name 'cpu_name' -Value (
        (($processors | Select-Object -ExpandProperty Name) -join ' + '))
    Write-ProbeValue -Name 'physical_cores' -Value ([string]$physicalCores)
    Write-ProbeValue -Name 'logical_processors' -Value ([string]$logicalProcessors)
    Write-ProbeValue -Name 'memory_total_bytes' -Value (
        [string]([uint64]$computerSystem.TotalPhysicalMemory))
    Write-ProbeValue -Name 'memory_available_bytes' -Value (
        [string]([uint64]$operatingSystem.FreePhysicalMemory * 1KB))
}
catch {
    Write-ProbeValue -Name 'probe_error' -Value $_.Exception.Message
    # Hardware metadata is optional. Runtime and backend self-tests remain
    # authoritative when WMI/CIM access is restricted by local policy.
    $exitCode = 0
}

try {
    if ([string]::IsNullOrWhiteSpace($OutputPath)) {
        $probeLines | Write-Output
    }
    else {
        $parent = Split-Path -Parent $OutputPath
        if ($parent -and -not (Test-Path -LiteralPath $parent)) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }
        $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
        [System.IO.File]::WriteAllLines($OutputPath, $probeLines, $utf8NoBom)
    }
}
catch {
    Write-Error ("Unable to write hardware probe result: {0}" -f $_.Exception.Message)
    exit 1
}

exit $exitCode
