# Transport and Encoding

Typed input can be retained in shell history, screenshots can capture unrelated data, and base64 is encoding rather than encryption. Keep the session visible and authorized, avoid secrets, and verify the target before entering commands.

## Typed input

The remote desktop may accept only keyboard and mouse events. Use Unicode text injection for literal characters and explicit virtual keys for Enter, Escape, arrows, and chords.

Practical rules:

- Type in chunks of roughly 15-25 characters.
- Wait 100-150 ms between chunks.
- Wait 1-2 seconds after a long command before pressing Enter.
- Never type a secret.
- Prefer commands that produce short, machine-checkable output.
- If terminal echo is unreliable, verify by writing output to a file and hashing it.

PowerShell constants commonly needed with `RemoteUi.ps1`:

```text
Enter        0x0D
Escape       0x1B
Up           0x26
Down         0x28
Ctrl         0x11
Shift        0x10
Alt          0x12
```

## Quote integrity

Unbalanced quotes are a recovery problem, not a reason to keep pressing Enter.

- Validate PowerShell text locally with `Test-RemoteCommand.ps1` before typing it.
- Prefer a single quoting style and avoid nested quotes in one line.
- For paths, prefer `-LiteralPath` with one pair of single quotes.
- Type the opening and closing delimiter as part of one deliberate line; do not leave a quote open across a long pause.
- If the prompt changes to `>>` or another continuation prompt, press `Ctrl+C` or `Esc`, clear the line, verify the normal prompt returned, and retype a shorter command.
- Never try to close an accidental quote by pressing Enter repeatedly.
- For here-strings, the closing marker must be at the start of its own line with no indentation.
- If quoting becomes nested or long, stop editing it by hand: use `-EncodedCommand`, a base64 bootstrap, or write the script in an editor and run it by path after verifying its hash.

Useful recovery keys in Windows terminals:

```text
Ctrl+C   cancel the current input / continuation
Esc      clear the current PSReadLine input where supported
Ctrl+U   delete from the cursor to the start of the line
```

## Short direct command

Use this when the command has no fragile quoting and fits on one visible line:

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath 'D:\work\target.cpp'
```

## Encoded command

For a script with quotes, Unicode, or nested shell syntax, encode it as UTF-16LE base64 and type:

```text
powershell -NoProfile -EncodedCommand <base64>
```

This avoids shell-escaping problems, but a very long line is hard to verify and retype. Keep encoded commands small.

## Chunked bootstrap

For a larger script, generate the typed lines locally:

```powershell
.\New-RemoteBootstrap.ps1 -ScriptPath .\remote_patch.ps1 -RemotePath C:\Temp\remote_patch.ps1
```

The generated bootstrap looks like this:

```powershell
$b = ''
$b += '<base64 chunk 1>'
$b += '<base64 chunk 2>'
[IO.File]::WriteAllBytes('C:\Temp\remote_patch.ps1', [Convert]::FromBase64String($b))
Get-FileHash -Algorithm SHA256 -LiteralPath 'C:\Temp\remote_patch.ps1'
```

Compare the hash with the locally generated value before executing the script.

## Encoding checks

Never assume UTF-8. Common legacy source files are GB2312/GBK.

PowerShell check:

```powershell
$p = 'D:\work\target.cpp'
$bytes = [IO.File]::ReadAllBytes($p)
'first16=' + (($bytes | Select-Object -First 16 | ForEach-Object { $_.ToString('X2') }) -join ' ')
```

BOM signatures:

```text
EF BB BF  UTF-8 BOM
FF FE     UTF-16 LE
FE FF     UTF-16 BE
```

No BOM does not mean ASCII or UTF-8. Use the editor status bar, project conventions, or a deliberate decode check for legacy encodings.

In .NET Framework PowerShell, code page 936 is commonly available as:

```powershell
[Text.Encoding]::GetEncoding(936)
```

`Invoke-AnchoredPatch.ps1` accepts `gb2312`, `gbk`, `utf8`, `utf8bom`, `unicode`, and other names supported by the host.

## Line endings

Record the dominant line ending before the edit. Preserve it unless the user asks to normalize the file.

```powershell
$t = [IO.File]::ReadAllText($p)
$crlf = ([regex]::Matches($t, "`r`n")).Count
$lf = ([regex]::Matches($t, "(?<!`r)`n")).Count
"CRLF=$crlf LF=$lf"
```

A patcher should normalize only internally for matching and restore the chosen line ending when writing. Mixed-ending files deserve an explicit decision rather than silent normalization.