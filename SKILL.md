---
name: remote-desktop-sync
description: Apply reviewed code or text changes on a GUI-only remote desktop when clipboard sharing and file transfer are unavailable, using calibrated keyboard/mouse input, terminal commands, and explicit verification.
metadata:
  short-description: Sync changes through a GUI remote desktop
---

# Remote Desktop Sync

Use this skill when the target machine is reachable only through a graphical remote desktop (Citrix, RDP, VNC, console viewer, and similar) and the change must be entered with keyboard or mouse input. Do not use it when SSH, a shared folder, or another direct file channel is available.

The remote desktop is a transport, not the source of truth. Keep the reviewed local diff as the source of truth, apply the smallest possible remote change, and verify the remote result before reporting success.

## Non-negotiable rules

- Confirm the user authorized both the local edit and the remote mutation, including the exact remote path when more than one copy may exist.
- Never type passwords, tokens, private keys, or other secrets into the remote session.
- Do not assume window coordinates or window handles. Enumerate the visible windows, calibrate against the current screen layout, and re-check before input.
- Do not paste a whole local file over a remote file unless the two copies are known to be identical outside the intended change.
- Prefer exact-anchor replacements with expected occurrence counts over line-number edits. Line numbers drift.
- Preserve the target file's encoding, BOM policy, and line endings. Legacy source trees commonly mix GB2312/GBK, UTF-8, CRLF, and LF.
- Back up the remote file and record hashes before writing.
- Stop if the foreground window, path, shell, file hash, anchor count, or post-change assertions do not match expectations.
- Treat an unterminated quote or a continuation prompt as a stop condition. Clear the line and retype from a known boundary instead of pressing Enter repeatedly.
- Clean up temporary scripts and screenshots unless the user asked to keep them.
- Use the skill only for an authorized, visible, interactive session. Do not conceal automation, bypass consent, access unrelated windows, or establish persistence.
- Base64 and `-EncodedCommand` are transport encodings, not encryption. Never put secrets in typed commands, bootstrap payloads, terminal history, screenshots, logs, patch specs, or backups.
- Treat screenshots and OCR output as potentially sensitive. Save them in a temporary location and remove them when the task ends.

## Workflow

1. **Prepare locally.** Make and review the change in a Git worktree. Produce a small diff and a list of exact anchors. Decide whether the remote change is a replacement, insertion, or deletion.
2. **Inspect the remote state.** Confirm the remote window title, monitor bounds, target application, terminal prompt, remote path, file size, timestamp, hash, encoding, and line endings. Revert stale editor buffers before touching the file.
3. **Calibrate input.** Bring the target window to the foreground and verify it programmatically. Take a screenshot and OCR only enough to locate the terminal or editor. Reuse measured coordinates only within the same session and layout.
4. **Choose the smallest transport.** Type short PowerShell or shell commands directly. For multi-line patches, type a compact bootstrap that writes a script, then run it. See `references/transport-and-encoding.md`.
5. **Apply with a guard.** Use `scripts/Invoke-AnchoredPatch.ps1` with a JSON spec, or replicate its contract: exact anchors, expected counts, backup, fail-closed assertions, and post-write hash verification.
6. **Verify remotely.** Re-read the changed region, run the project's syntax check or build command if authorized, and check that no unrelated text changed. For UI work, capture the resulting screen and confirm the expected state visually.
7. **Report evidence.** State the remote path, before/after hashes, assertions that passed, any build or UI checks, and anything that could not be verified.

## Input transport

Remote and local clipboards often look available but silently diverge. Do not depend on clipboard transfer unless the user has explicitly confirmed it works.

Type text in short chunks, wait between chunks, and verify terminal echo or the resulting file hash. Use Unicode `SendInput` for literal text rather than key-name emulation. Use `-EncodedCommand` or a base64 chunk bootstrap when quoting, Unicode, or shell escaping would make a long command fragile.

Before typing a PowerShell command with quotes, here-strings, or nested escapes, validate it locally with `scripts/Test-RemoteCommand.ps1`. If the remote terminal shows a continuation prompt, press `Ctrl+C` or `Esc`, clear the line, confirm a clean prompt, and retype the command as a shorter unit. Never press Enter repeatedly hoping to close an open quote.

## Verification gates

A remote sync is complete only when all applicable gates pass:

- The correct window was foregrounded and the correct remote path exists.
- The anchor and forbidden-text checks pass.
- The backup exists and the after hash differs only as expected.
- The file still decodes with the intended encoding and line-ending policy.
- The project's syntax, compile, or runtime check passes when available.
- The visible UI or terminal output matches the requested result.

## Resources

- `references/remote-session-playbook.md` - detailed operating sequence and recovery guidance.
- `references/transport-and-encoding.md` - typed-command transport, base64 bootstraps, and encoding checks.
- `references/patch-spec.md` - guarded patch specification and examples.
- `scripts/RemoteUi.ps1` - Windows input, window discovery, and screenshot helpers.
- `scripts/Invoke-AnchoredPatch.ps1` - fail-closed anchor patcher with backup and assertions.
- `scripts/New-RemoteBootstrap.ps1` - generate typed base64 bootstrap lines or an encoded command.
- `scripts/Test-RemoteCommand.ps1` - parse a PowerShell command locally and report quote or syntax errors before it is typed.
- `scripts/Capture-Ocr.ps1` - screenshot and Windows OCR helper.
- `assets/patch-spec.example.json` - minimal patch specification.