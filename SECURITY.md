# Security Policy

## Scope

Remote Desktop Sync automates visible keyboard and mouse input in a GUI-only remote session. It is a productivity helper, not a stealth tool, keylogger, credential collector, persistence mechanism, or access-control bypass.

## Trust boundaries

- Typed commands may remain in shell history or terminal scrollback.
- Screenshots and OCR output may capture unrelated sensitive content.
- Base64 and PowerShell `-EncodedCommand` are encodings, not encryption.
- Patch backups and logs may contain source code or sensitive values.
- Remote desktop windows can be spoofed or confused with another session; verify the window and target path before input.

## Requirements for safe use

- Obtain explicit authorization for the remote mutation.
- Never enter passwords, tokens, private keys, or other secrets.
- Verify the foreground window, remote path, encoding, and baseline hash.
- Prefer fail-closed anchored patches with backups and assertions.
- Keep screenshots, bootstrap payloads, and temporary scripts in a temporary location and remove them afterward.

## Reporting

Please report vulnerabilities through GitHub private vulnerability reporting for `LaysonShen/Remote-Desktop-Sync` rather than a public issue.