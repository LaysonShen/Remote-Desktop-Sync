# Remote Desktop Sync

A Codex skill for applying reviewed file changes on GUI-only remote desktops where clipboard sharing and direct file transfer are unreliable or unavailable.

The workflow is intentionally conservative: inspect the remote state, calibrate the input target, type a small guarded patch, preserve encoding and line endings, and verify the result before reporting success.

## Contents

```text
Remote-Desktop-Sync/
|-- SKILL.md
|-- agents/openai.yaml
|-- scripts/
|   |-- RemoteUi.ps1
|   |-- Invoke-AnchoredPatch.ps1
|   |-- New-RemoteBootstrap.ps1
|   `-- Capture-Ocr.ps1
|-- references/
|   |-- remote-session-playbook.md
|   |-- transport-and-encoding.md
|   `-- patch-spec.md
`-- assets/patch-spec.example.json
```

## Requirements

- Windows host for the PowerShell helpers.
- A visible remote-desktop window that accepts keyboard and mouse input.
- Windows PowerShell 5.1 or PowerShell 7 for the scripts. Windows OCR additionally requires a WinRT-capable host, Windows 10+, and an OCR language pack; when unavailable, `Capture-Ocr.ps1` returns the saved screenshot path with a warning.
- Explicit user authorization for any remote mutation.

## Quick start

1. Review the local diff and record the exact anchors.
2. Foreground the remote window and calibrate its bounds.
3. Copy the guarded patch script to the remote side through typed terminal commands.
4. Run it in dry-run mode, then apply mode.
5. Verify the remote hash, assertions, build, and UI state.