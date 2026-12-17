# Guarded Patch Specification

`Invoke-AnchoredPatch.ps1` reads a JSON spec and performs exact, ordinal replacements with fail-closed assertions.

## Schema

```json
{
  "file": "D:\\work\\target.cpp",
  "encoding": "gb2312",
  "lineEnding": "preserve",
  "replacements": [
    {
      "id": "rename-marker",
      "find": "OLD_EXACT_TEXT",
      "replace": "NEW_EXACT_TEXT",
      "expectedCount": 1
    }
  ],
  "assertions": [
    { "text": "NEW_EXACT_TEXT", "min": 1, "max": 1 }
  ],
  "forbidden": [
    { "text": "OLD_EXACT_TEXT" }
  ]
}
```

Fields:

- `file` - absolute path or a path relative to the spec file.
- `encoding` - required; for example `gb2312`, `gbk`, `utf8`, `utf8bom`, or `unicode`.
- `lineEnding` - `preserve` (default), `crlf`, or `lf`.
- `replacements` - ordered exact replacements. `expectedCount` defaults to 1.
- `assertions` - text that must remain present after replacement. `min` defaults to 1; `max` is optional.
- `forbidden` - text that must be absent after replacement.

## Rules for writing anchors

- Include enough surrounding syntax to be unique.
- Keep anchors on one line when possible to avoid line-ending ambiguity.
- Do not include volatile timestamps, generated IDs, or whitespace that may differ remotely.
- Prefer several small replacements over one huge block.
- Re-read the remote region before changing an anchor that does not match.
- Never lower `expectedCount` merely to make a failed patch pass.

## Safe operating sequence

```powershell
# Validate only
.\Invoke-AnchoredPatch.ps1 -SpecPath .\patch-spec.json

# Apply after reviewing the dry-run output
.\Invoke-AnchoredPatch.ps1 -SpecPath .\patch-spec.json -Apply
```

The script refuses to write when anchors, counts, assertions, or encoding setup are invalid. On apply it creates a timestamped backup beside the target unless `-BackupDirectory` is supplied.