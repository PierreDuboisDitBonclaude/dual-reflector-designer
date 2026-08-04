[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string[]]$Root,
    [string]$ReportPath = ''
)

$ErrorActionPreference = 'Stop'
$resolvedRoots = @()
foreach ($candidate in $Root) {
    if (-not (Test-Path -LiteralPath $candidate -PathType Container)) {
        throw "Release audit root does not exist: $candidate"
    }
    $resolvedRoots += (Resolve-Path -LiteralPath $candidate).Path
}

$errors = [System.Collections.Generic.List[string]]::new()
$warnings = [System.Collections.Generic.List[string]]::new()
$forbiddenProductPattern = '(?i)' + 'TIC' + 'RA|' + 'GRA' + 'SP'
$privateSpreadsheetPattern = '(?i)' + 'ex' + 'cel|gregory\s+sheet'
$historicalRevisionPattern = '(?i)\bRev(?:ision)?\s+\d+\b'
$localAbsolutePathPattern = '(?i)C:' + '\\' + 'Users\\|/' +
    'Users/|/' + 'home/'
$files = @($resolvedRoots | ForEach-Object {
    Get-ChildItem -LiteralPath $_ -Recurse -File -Force
})

$forbiddenExtensions = @(
    '.mat', '.fig', '.cut', '.tci', '.tor', '.out', '.log', '.xlsx',
    '.xls', '.xlsm', '.mp4', '.avi', '.mov', '.bak', '.tmp'
)
$allowedBinaryExtensions = @('.dll', '.oct', '.mexw64', '.ptx', '.ico')
$forbiddenPathPatterns = @(
    '(?i)(^|[\\/])tests?([\\/]|$)',
    '(?i)(^|[\\/])(benchmarks?|results?|diagnostics?|screenshots?)([\\/]|$)',
    '(?i)(^|[\\/])Dual Reflector Designer Rev \d+([\\/]|$)',
    '(?i)(^|[\\/])(old|archive|backup)([\\/]|$)'
)
$forbiddenFilePatterns = @(
    '(?i)^(test|verify|diagnose|study|benchmark_)',
    '(?i)(screenshot|recording|aufzeichnung)',
    '(?i)^ocl_tests\.m$'
)

foreach ($file in $files) {
    $fullPath = $file.FullName
    $relative = $fullPath
    foreach ($rootPath in $resolvedRoots) {
        if ($fullPath.StartsWith($rootPath, [StringComparison]::OrdinalIgnoreCase)) {
            $relative = $fullPath.Substring($rootPath.Length).TrimStart('\', '/')
            break
        }
    }
    $extension = $file.Extension.ToLowerInvariant()
    if ($forbiddenExtensions -contains $extension) {
        $errors.Add("Forbidden release file type: $relative")
    }
    foreach ($pattern in $forbiddenPathPatterns) {
        if ($relative -match $pattern) {
            $errors.Add("Forbidden release path: $relative")
            break
        }
    }
    foreach ($pattern in $forbiddenFilePatterns) {
        if ($file.Name -match $pattern -and $file.Name -ne 'DRDHardwareBenchmark.m') {
            $errors.Add("Forbidden development file: $relative")
            break
        }
    }

    $isText = $extension -in @(
        '.m', '.ps1', '.cmd', '.bat', '.md', '.txt', '.json', '.yml',
        '.yaml', '.iss', '.cff', '.gitignore', '.gitattributes', '.cu',
        '.cc', '.cpp', '.h', '.hpp', '.svg', '.docsrc'
    ) -or $file.Name -in @('LICENSE', 'NOTICE')
    if ($isText) {
        try {
            $content = Get-Content -LiteralPath $fullPath -Raw -ErrorAction Stop
            if ($content -match $localAbsolutePathPattern) {
                $errors.Add("Local absolute path found: $relative")
            }
            if ($content -match $forbiddenProductPattern) {
                $errors.Add("Unapproved product reference found: $relative")
            }
            if ($content -match $privateSpreadsheetPattern) {
                $errors.Add("Private spreadsheet trace found: $relative")
            }
            if ($extension -eq '.m' -and $content -match $historicalRevisionPattern) {
                $errors.Add("Historical revision label found in product code: $relative")
            }
        } catch {
            $warnings.Add("Could not inspect text content: $relative")
        }
    }

    if ($extension -in @('.dll', '.oct', '.mexw64', '.ptx') -and
            $relative -notmatch '(?i)^(runtime|native_cpu|octave_native|cuda|third_party)[\\/]') {
        $errors.Add("Native binary outside an approved runtime path: $relative")
    }
}

$summary = [ordered]@{
    audited_at_utc = [DateTime]::UtcNow.ToString('o')
    roots = $resolvedRoots
    file_count = $files.Count
    byte_count = ($files | Measure-Object Length -Sum).Sum
    error_count = $errors.Count
    warning_count = $warnings.Count
    errors = @($errors)
    warnings = @($warnings)
}

if ($ReportPath) {
    $reportFullPath = [System.IO.Path]::GetFullPath($ReportPath)
    $reportDir = Split-Path -Parent $reportFullPath
    if ($reportDir) {
        New-Item -ItemType Directory -Path $reportDir -Force | Out-Null
    }
    $utf8 = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText(
        $reportFullPath,
        ($summary | ConvertTo-Json -Depth 8) + [Environment]::NewLine,
        $utf8)
}

if ($errors.Count -gt 0) {
    $errors | ForEach-Object { Write-Error $_ }
    throw "Release audit failed with $($errors.Count) error(s)."
}

Write-Host "Release audit passed: $($files.Count) files, $($warnings.Count) warning(s)."
return [pscustomobject]$summary
