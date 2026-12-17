[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Mandatory = $true)]
    [string]$SpecPath,

    [string]$Path,

    [switch]$Apply,

    [string]$BackupDirectory
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Get-SpecProperty {
    param($Object, [string]$Name, $Default = $null)
    if ($null -ne $Object -and $Object.PSObject.Properties.Name -contains $Name) {
        return $Object.$Name
    }
    return $Default
}

function Register-CodePageProvider {
    $providerType = [Type]::GetType('System.Text.CodePagesEncodingProvider, System.Text.Encoding.CodePages')
    if ($null -ne $providerType) {
        $instance = $providerType.GetProperty('Instance').GetValue($null)
        [Text.Encoding]::RegisterProvider($instance)
    }
}

function Get-TextEncoding {
    param([string]$Name, [bool]$WithBom = $false)
    Register-CodePageProvider
    $n = $Name.Trim().ToLowerInvariant()
    switch ($n) {
        'utf8' { return (New-Object Text.UTF8Encoding($WithBom)) }
        'utf-8' { return (New-Object Text.UTF8Encoding($WithBom)) }
        'utf8bom' { return (New-Object Text.UTF8Encoding($true)) }
        'ascii' { return [Text.Encoding]::ASCII }
        'unicode' { return (New-Object Text.UnicodeEncoding($false, $WithBom)) }
        'utf16' { return (New-Object Text.UnicodeEncoding($false, $WithBom)) }
        'utf16le' { return (New-Object Text.UnicodeEncoding($false, $WithBom)) }
        'bigendianunicode' { return (New-Object Text.UnicodeEncoding($true, $WithBom)) }
        default {
            try {
                return [Text.Encoding]::GetEncoding($Name)
            }
            catch {
                throw "Unsupported encoding '$Name'. Use a code page name supported by the host, for example gb2312, gbk, utf8, or utf8bom."
            }
        }
    }
}

function Get-BomInfo {
    param([byte[]]$Bytes)
    if ($Bytes.Length -ge 4 -and $Bytes[0] -eq 0xFF -and $Bytes[1] -eq 0xFE -and $Bytes[2] -eq 0x00 -and $Bytes[3] -eq 0x00) {
        return [pscustomobject]@{ Family = 'utf32le'; Length = 4 }
    }
    if ($Bytes.Length -ge 3 -and $Bytes[0] -eq 0xEF -and $Bytes[1] -eq 0xBB -and $Bytes[2] -eq 0xBF) {
        return [pscustomobject]@{ Family = 'utf8'; Length = 3 }
    }
    if ($Bytes.Length -ge 4 -and $Bytes[0] -eq 0x00 -and $Bytes[1] -eq 0x00 -and $Bytes[2] -eq 0xFE -and $Bytes[3] -eq 0xFF) {
        return [pscustomobject]@{ Family = 'utf32be'; Length = 4 }
    }
    if ($Bytes.Length -ge 2 -and $Bytes[0] -eq 0xFF -and $Bytes[1] -eq 0xFE) {
        return [pscustomobject]@{ Family = 'utf16le'; Length = 2 }
    }
    if ($Bytes.Length -ge 2 -and $Bytes[0] -eq 0xFE -and $Bytes[1] -eq 0xFF) {
        return [pscustomobject]@{ Family = 'utf16be'; Length = 2 }
    }
    return [pscustomobject]@{ Family = 'none'; Length = 0 }
}

function Normalize-Newlines {
    param([AllowEmptyString()][string]$Text)
    return $Text.Replace("`r`n", "`n").Replace("`r", "`n")
}

function Get-OccurrenceCount {
    param([string]$Haystack, [string]$Needle)
    if ([string]::IsNullOrEmpty($Needle)) { return 0 }
    $count = 0
    $index = 0
    while ($true) {
        $found = $Haystack.IndexOf($Needle, $index, [StringComparison]::Ordinal)
        if ($found -lt 0) { break }
        $count++
        $index = $found + $Needle.Length
    }
    return $count
}

$resolvedSpec = (Resolve-Path -LiteralPath $SpecPath).Path
$spec = Get-Content -Raw -LiteralPath $resolvedSpec | ConvertFrom-Json
$specBase = Split-Path -Parent $resolvedSpec

if ([string]::IsNullOrWhiteSpace($Path)) {
    $Path = [string](Get-SpecProperty $spec 'file' '')
}
if ([string]::IsNullOrWhiteSpace($Path)) {
    throw 'No target path. Set "file" in the spec or pass -Path.'
}
if (-not [IO.Path]::IsPathRooted($Path)) {
    $Path = Join-Path $specBase $Path
}
$Path = [IO.Path]::GetFullPath($Path)
if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
    throw "Target file not found: $Path"
}

$encodingName = [string](Get-SpecProperty $spec 'encoding' '')
if ([string]::IsNullOrWhiteSpace($encodingName)) {
    throw 'The spec must declare "encoding". Legacy files cannot be detected safely.'
}
$lineEndingSetting = ([string](Get-SpecProperty $spec 'lineEnding' 'preserve')).ToLowerInvariant()

$bytes = [IO.File]::ReadAllBytes($Path)
$bom = Get-BomInfo $bytes
$specLower = $encodingName.ToLowerInvariant()

if ($bom.Family -eq 'utf8' -and $specLower -notin @('utf8', 'utf-8', 'utf8bom')) {
    throw "File has a UTF-8 BOM but the spec says '$encodingName'."
}
if ($bom.Family -eq 'utf16le' -and $specLower -notin @('unicode', 'utf16', 'utf16le')) {
    throw "File has a UTF-16 LE BOM but the spec says '$encodingName'."
}
if ($bom.Family -eq 'utf16be' -and $specLower -ne 'bigendianunicode') {
    throw "File has a UTF-16 BE BOM but the spec says '$encodingName'."
}
if ($bom.Family -in @('utf32le', 'utf32be')) {
    throw "UTF-32 input is not supported by this guard: $($bom.Family)"
}

$hasBom = $bom.Length -gt 0
$encoding = Get-TextEncoding -Name $encodingName -WithBom $hasBom
$text = $encoding.GetString($bytes, $bom.Length, $bytes.Length - $bom.Length)

$crlfCount = ([regex]::Matches($text, "`r`n")).Count
$lfCount = ([regex]::Matches($text, "(?<!`r)`n")).Count
$crCount = ([regex]::Matches($text, "`r(?!`n)")).Count
$endingKinds = @(@($crlfCount, $lfCount, $crCount) | Where-Object { $_ -gt 0 }).Count
$dominantEnding = if ($crlfCount -ge $lfCount -and $crlfCount -ge $crCount) { "`r`n" } elseif ($lfCount -ge $crCount) { "`n" } else { "`r" }

switch ($lineEndingSetting) {
    'preserve' {
        if ($endingKinds -gt 1) {
            throw "Mixed line endings detected (CRLF=$crlfCount, LF=$lfCount, CR=$crCount). Specify lineEnding as crlf or lf after reviewing the file."
        }
        $targetEnding = $dominantEnding
    }
    'crlf' { $targetEnding = "`r`n" }
    'lf' { $targetEnding = "`n" }
    'cr' { $targetEnding = "`r" }
    default { throw "Unsupported lineEnding '$lineEndingSetting'. Use preserve, crlf, lf, or cr." }
}

$normalized = Normalize-Newlines $text
$replacements = @(Get-SpecProperty $spec 'replacements' @())
if ($replacements.Count -eq 0) {
    throw 'The spec has no replacements.'
}

$replacementReport = New-Object System.Collections.Generic.List[object]
foreach ($replacement in $replacements) {
    $id = [string](Get-SpecProperty $replacement 'id' '')
    $find = [string](Get-SpecProperty $replacement 'find' '')
    $replace = [string](Get-SpecProperty $replacement 'replace' '')
    $expected = [int](Get-SpecProperty $replacement 'expectedCount' 1)
    if ([string]::IsNullOrEmpty($find)) {
        throw "Replacement '$id' has an empty find anchor."
    }
    $findNormalized = Normalize-Newlines $find
    $replaceNormalized = Normalize-Newlines $replace
    $count = Get-OccurrenceCount -Haystack $normalized -Needle $findNormalized
    if ($count -ne $expected) {
        throw "Replacement '$id' expected $expected occurrence(s) but found $count."
    }
    $normalized = $normalized.Replace($findNormalized, $replaceNormalized)
    $replacementReport.Add([pscustomobject]@{
        id = $id
        expectedCount = $expected
        replaced = $count
    })
}

$assertions = @(Get-SpecProperty $spec 'assertions' @())
foreach ($assertion in $assertions) {
    $needle = Normalize-Newlines ([string](Get-SpecProperty $assertion 'text' ''))
    $min = [int](Get-SpecProperty $assertion 'min' 1)
    $maxValue = Get-SpecProperty $assertion 'max' $null
    $count = Get-OccurrenceCount -Haystack $normalized -Needle $needle
    if ($count -lt $min) {
        throw "Assertion failed: '$needle' found $count time(s), minimum is $min."
    }
    if ($null -ne $maxValue -and $count -gt [int]$maxValue) {
        throw "Assertion failed: '$needle' found $count time(s), maximum is $maxValue."
    }
}

$forbidden = @(Get-SpecProperty $spec 'forbidden' @())
foreach ($item in $forbidden) {
    $needle = Normalize-Newlines ([string](Get-SpecProperty $item 'text' ''))
    $count = Get-OccurrenceCount -Haystack $normalized -Needle $needle
    if ($count -gt 0) {
        throw "Forbidden text remains $count time(s): '$needle'."
    }
}

$resultText = $normalized.Replace("`n", $targetEnding)
$resultBytes = $encoding.GetPreamble() + $encoding.GetBytes($resultText)
$beforeHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash
$status = 'dry-run'
$backupPath = $null
$afterHash = $null

if ($Apply) {
    if (-not $BackupDirectory) {
        $BackupDirectory = Join-Path (Split-Path -Parent $Path) '.remote-desktop-sync-backups'
    }
    New-Item -ItemType Directory -Force -Path $BackupDirectory | Out-Null
    $timestamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
    $backupCandidate = Join-Path $BackupDirectory ("{0}.{1}.bak" -f [IO.Path]::GetFileName($Path), $timestamp)

    if ($PSCmdlet.ShouldProcess($Path, 'Apply anchored patch')) {
        Copy-Item -LiteralPath $Path -Destination $backupCandidate -Force
        $backupPath = $backupCandidate
        [IO.File]::WriteAllBytes($Path, $resultBytes)
        $afterHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash
        $status = 'applied'
    }
    else {
        $status = 'whatif'
    }
}

[pscustomobject]@{
    status = $status
    path = $Path
    encoding = $encodingName
    bom = $bom.Family
    lineEnding = $(if ($targetEnding -eq "`r`n") { 'crlf' } elseif ($targetEnding -eq "`n") { 'lf' } else { 'cr' })
    beforeSha256 = $beforeHash
    afterSha256 = $afterHash
    backup = $backupPath
    replacements = $replacementReport
    assertions = $assertions.Count
    forbidden = $forbidden.Count
} | ConvertTo-Json -Depth 6