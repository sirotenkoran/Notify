# Notify — Windows Notifications for Claude Code

Desktop notifications (WPF popups, Windows toast, sound alerts) for Claude Code lifecycle events.

## Events

| Event | Popup Color | Sound | Description |
|-------|------------|-------|-------------|
| **Stop** | Green | Positive chime | Claude finished working |
| **PermissionRequest** | Orange | Bells | Claude needs your input |
| **SubagentStop** | Blue | Bubble pop | Background agent completed |
| **StopFailure** | Pink | "No no no" | Claude encountered an error |

## Requirements

- Windows 10+
- PowerShell 5.1+
- Claude Code with plugin support

## Installation

```bash
# From GitHub:
claude plugin add youruser/Notify

# From local directory:
claude plugin add C:\path\to\Notify
```

## Configuration

Use the `/notify` slash command to manage settings:

```
/notify status              # Show current settings
/notify sound on|off        # Toggle sound
/notify sound volume 70     # Set volume (0-100)
/notify popup on|off        # Toggle WPF popups
/notify popup monitor claude|both|primary   # Target monitor
/notify toast on|off        # Toggle Windows toast notifications
```

Settings are stored in `notify-config.json` in the plugin root.

## Platform

Windows-only — relies on WPF (PresentationFramework) and WinRT toast APIs.
