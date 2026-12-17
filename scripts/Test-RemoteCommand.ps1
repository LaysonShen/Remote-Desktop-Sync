[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, ValueFromPipeline = $true)]
    [string]$Text,

    [switch]$Json
)

begin {
    $parts = New-Object System.Collections.Generic.List[string]
}

process {
    $parts.Add($Text)
}

end {
    $command = $parts -join "`n"
    $tokens = $null
    $parseErrors = $null
    [void][Management.Automation.Language.Parser]::ParseInput($command, [ref]$tokens, [ref]$parseErrors)

    $errors = @($parseErrors | ForEach-Object {
        [pscustomobject]@{
            Message = $_.Message
            Line = $_.Extent.StartLineNumber
            Column = $_.Extent.StartColumnNumber
            Text = $_.Extent.Text
        }
    })

    $result = [pscustomobject]@{
        Valid = ($errors.Count -eq 0)
        Length = $command.Length
        ErrorCount = $errors.Count
        Errors = $errors
    }

    if ($Json) {
        $result | ConvertTo-Json -Depth 5
    }
    elseif ($result.Valid) {
        'VALID'
    }
    else {
        foreach ($errorItem in $errors) {
            $displayText = $errorItem.Text.Replace("`r", '\r').Replace("`n", '\n')
            "INVALID at $($errorItem.Line):$($errorItem.Column): $($errorItem.Message) [$displayText]"
        }
    }

    if (-not $result.Valid) {
        exit 1
    }
}