---
name: notify
description: Manage Claude Code notification settings — toggle sound/popups/toasts, change volume, set monitor
argument-hint: "[sound on|off] [sound volume 0-100] [popup on|off] [popup monitor claude|both|primary] [toast on|off] [status]"
allowed-tools: Read, Write
---

Manage Claude Code notification settings stored in `${CLAUDE_PLUGIN_ROOT}/notify-config.json`.

## Arguments
`$ARGUMENTS`

## Config file location
`${CLAUDE_PLUGIN_ROOT}/notify-config.json`

## Config structure
```json
{
  "sound": { "enabled": true, "volume": 1.0 },
  "customPopup": { "enabled": true, "monitor": "claude" },
  "nativeToast": { "enabled": true }
}
```
- `sound.volume` — float from 0.0 to 1.0 (user types 0–100, divide by 100)
- `customPopup.monitor` — `"claude"` (monitor where Claude Code is), `"both"` (all monitors), `"primary"` (main monitor)

## Commands to handle

| User types | What to do |
|---|---|
| `status` or no args | Read config and show a formatted status table |
| `sound on` / `sound off` | Set `sound.enabled` to true/false |
| `sound volume 70` | Set `sound.volume` to 0.70 |
| `popup on` / `popup off` | Set `customPopup.enabled` to true/false |
| `popup monitor both` | Set `customPopup.monitor` to `"both"` |
| `popup monitor claude` | Set `customPopup.monitor` to `"claude"` |
| `popup monitor primary` | Set `customPopup.monitor` to `"primary"` |
| `toast on` / `toast off` | Set `nativeToast.enabled` to true/false |

## Steps
1. Read the current config from the file above
2. Apply the change based on `$ARGUMENTS`
3. Write the updated config back (pretty-printed, 2-space indent)
4. Show a brief confirmation with the new value and a summary table of all settings

## Status table format (for `status` command)
```
Notification Settings
─────────────────────────────────────
Sound          ✓ enabled   volume: 80%
Custom popup   ✓ enabled   monitor: both
Native toast   ✗ disabled
─────────────────────────────────────
```
Use ✓ for enabled, ✗ for disabled.
