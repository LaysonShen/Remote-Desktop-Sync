[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ScriptPath,

    [string]$RemotePath = 'C:\Temp\remote_patch.ps1',

    [ValidateRange(200, 10000)]
    [int]$ChunkSize = 3500,

    [ValidateSet('Chunked', 'EncodedCommand')]
    [string]$Mode = 'Chunked',

    [switch]$IncludeRun
)

$ErrorActionPreference = 'Stop'
$resolved = (Resolve-Path -LiteralPath $ScriptPath).Path
$bytes = [IO.File]::ReadAllBytes($resolved)
$hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $resolved).Hash

if ($Mode -eq 'EncodedCommand') {
    $text = [IO.File]::ReadAllText($resolved, [Text.Encoding]::UTF8)
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($text))
    "powershell -NoProfile -EncodedCommand $encoded"
    return
}

$base64 = [Convert]::ToBase64String($bytes)
$quotedRemote = $RemotePath.Replace("'", "''")
"`$b = ''"
for ($offset = 0; $offset -lt $base64.Length; $offset += $ChunkSize) {
    $length = [Math]::Min($ChunkSize, $base64.Length - $offset)
    "`$b += '$($base64.Substring($offset, $length))'"
}
"[IO.File]::WriteAllBytes('$quotedRemote', [Convert]::FromBase64String(`$b))"
"`$h = (Get-FileHash -Algorithm SHA256 -LiteralPath '$quotedRemote').Hash"
"if (`$h -ne '$hash') { throw `"Bootstrap hash mismatch: `$h`" }"
if ($IncludeRun) {
    "& '$quotedRemote'"
}