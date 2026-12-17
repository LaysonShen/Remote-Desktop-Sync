# Remote Session Playbook

## 1. Preflight

Record the following before typing anything:

- Authorized remote path or paths.
- Local source path and commit or diff identifier.
- Remote window title and monitor layout.
- Remote operating system, shell, and current working directory.
- Target file size, timestamp, SHA256, encoding, and line endings.
- Whether an editor has the file open and may hold a stale buffer.

If multiple copies of the repository exist, resolve the target copy by path and hash. Do not choose by visual similarity alone.

## 2. Window calibration

1. Enumerate visible top-level windows and their bounds.
2. Activate the intended window by handle, not by clicking guessed coordinates.
3. Confirm the foreground-window handle matches.
4. Capture the window or a region of it.
5. Use OCR or visual inspection to locate the terminal, editor, or dialog.
6. Click only after the target control is visible.

Coordinates are global desktop coordinates. They change when monitors, scaling, window position, or Citrix sessions change. Store them for the current session only.

## 3. Establish the remote baseline

Run non-mutating commands in the remote terminal:

```powershell
$p = 'D:\path\to\target.cpp'
Get-Item -LiteralPath $p | Select-Object FullName,Length,LastWriteTime
Get-FileHash -Algorithm SHA256 -LiteralPath $p
```

Also inspect the first bytes or use an editor status bar to confirm encoding and line endings. When an editor is open, reload from disk before patching so that its old buffer cannot overwrite the change later.

## 4. Prepare a guarded change

The remote command should be small and deterministic:

- Exact anchors, not line numbers.
- Expected occurrence count for every replacement.
- A backup before writing.
- Assertions that must exist afterward.
- Forbidden text that must be absent afterward.
- A machine-readable success marker.

`scripts/Invoke-AnchoredPatch.ps1` implements this contract. Run it first without `-Apply`; it validates the anchors and emits the planned result. Then run it with `-Apply`.

## 5. Type the bootstrap safely

Keep one line short enough to inspect. For long content, type a bootstrap that reconstructs a script from base64 chunks, then execute the reconstructed file. Verify the reconstructed file hash before running it.

Recommended sequence:

```text
type chunk commands
reconstruct script
compare script hash with the hash computed locally
run dry-run
run apply
verify target hash and assertions
remove temporary files
```

## 6. Verify beyond the patch

The patcher's assertions prove only that the intended text changed. Also run the narrowest available project check:

- Syntax parser or linter.
- Compile or build command authorized by the user.
- Unit test.
- Application launch and a UI screenshot or OCR check.

If the environment cannot run a check, say exactly which check was skipped.

Screenshots, OCR text, terminal transcripts, bootstrap payloads, and backups may contain sensitive data. Keep them in a temporary location, restrict access, and remove them when the task is complete.

## 7. Failure recovery

- **Wrong window:** stop typing, foreground the correct window, and re-calibrate.
- **Wrong path:** stop. Do not continue the patch. Restore from the recorded baseline if anything changed.
- **Anchor count mismatch:** do not weaken the assertion. Re-read the remote region and update the local spec deliberately.
- **Encoding damage:** restore the backup immediately and choose the correct encoding before retrying.
- **Partial command entry:** press Escape or Ctrl+C, clear the line, inspect the echo, and retype from a known boundary.
- **Stale editor buffer:** choose Reload/Revert in the editor before making another disk change.
- **Unreadable screenshot:** move the window, increase scale, capture a smaller region, or type a command that writes verifiable text output to a file.

## 8. Completion evidence

Report:

```text
Remote path:
Before SHA256:
After SHA256:
Backup:
Anchors:
Assertions:
Build or UI check:
Unverified items:
```

Do not claim success from a screenshot alone when a file hash or command exit code can be checked.