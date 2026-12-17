[CmdletBinding()]
param(
    [string]$Path = (Join-Path $env:TEMP ("remote-capture-{0}.png" -f (Get-Date -Format 'yyyyMMdd_HHmmss_fff'))),
    [string]$WindowTitle,
    [int]$X,
    [int]$Y,
    [int]$Width,
    [int]$Height,
    [switch]$Ocr,
    [switch]$IncludeBounds,
    [string]$Language
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'RemoteUi.ps1')

$imagePath = Save-RemoteScreenshot -Path $Path -WindowTitle $WindowTitle -X $X -Y $Y -Width $Width -Height $Height
if (-not $Ocr) {
    return $imagePath
}

try {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
    $null = [Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime]
    $null = [Windows.Graphics.Imaging.BitmapDecoder, Windows.Foundation, ContentType = WindowsRuntime]

    $asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
        $_.Name -eq 'AsTask' -and
        $_.GetParameters().Count -eq 1 -and
        $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
    })[0]

    function Await-WinRt {
        param($Operation, [Type]$ResultType)
        $asTask = $asTaskGeneric.MakeGenericMethod($ResultType)
        $netTask = $asTask.Invoke($null, @($Operation))
        $netTask.Wait(-1) | Out-Null
        return $netTask.Result
    }

    $file = Await-WinRt ([Windows.Storage.StorageFile]::GetFileFromPathAsync($imagePath)) ([Windows.Storage.StorageFile])
    $stream = Await-WinRt ($file.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])
    $decoder = Await-WinRt ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder])
    $bitmap = Await-WinRt ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])

    if ($Language) {
        $languageObject = New-Object -TypeName Windows.Globalization.Language -ArgumentList $Language
        $engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromLanguage($languageObject)
    }
    else {
        $engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
    }
    if ($null -eq $engine) {
        throw 'No Windows OCR engine is available for the requested language.'
    }

    $result = Await-WinRt ($engine.RecognizeAsync($bitmap)) ([Windows.Media.Ocr.OcrResult])
    if ($IncludeBounds) {
        foreach ($line in $result.Lines) {
            $word = $line.Words | Select-Object -First 1
            [pscustomobject]@{
                X = [int]$word.BoundingRect.X
                Y = [int]$word.BoundingRect.Y
                Width = [int]$word.BoundingRect.Width
                Height = [int]$word.BoundingRect.Height
                Text = $line.Text
            }
        }
    }
    else {
        foreach ($line in $result.Lines) { $line.Text }
    }
}
catch {
    Write-Warning ("Windows OCR is unavailable: {0}. Screenshot saved at {1}" -f $_.Exception.Message, $imagePath)
    return $imagePath
}