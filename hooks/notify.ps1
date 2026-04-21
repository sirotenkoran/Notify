# Claude Code Hook - Sound & Custom WPF Notification
# Reads settings from notify-config.json

param()

# --- Resolve plugin root (works both as Claude Code plugin and standalone) ---
$pluginRoot = $env:CLAUDE_PLUGIN_ROOT
if (-not $pluginRoot) { $pluginRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path) }

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# --- Read JSON from stdin ---
$jsonInput = [Console]::In.ReadToEnd()
$data = $jsonInput | ConvertFrom-Json -ErrorAction SilentlyContinue
$eventName = $data.hook_event_name

# --- Log file path (used sparingly to avoid file-lock issues with concurrent runs) ---
$script:logFile = Join-Path $pluginRoot "notify.log"
$logFile = $script:logFile

# --- Load config ---
$configPath = Join-Path $pluginRoot "notify-config.json"
$config = @{
    sound       = @{ enabled = $true; volume = 1.0 }
    customPopup = @{ enabled = $true; monitor = "claude" }
    nativeToast = @{ enabled = $true }
}
if (Test-Path $configPath) {
    try {
        $loaded = Get-Content $configPath -Raw | ConvertFrom-Json
        $config.sound.enabled       = [bool]$loaded.sound.enabled
        $config.sound.volume        = [double]$loaded.sound.volume
        $config.customPopup.enabled = [bool]$loaded.customPopup.enabled
        $config.customPopup.monitor = $loaded.customPopup.monitor
        $config.nativeToast.enabled = [bool]$loaded.nativeToast.enabled
    } catch {}
}

$soundsDir = Join-Path $pluginRoot "sounds"

# --- Helper: Find Claude Code screen(s) based on config ---
function Get-TargetScreens {
    $monitorMode = $config.customPopup.monitor

    if ($monitorMode -eq "primary") {
        return @([System.Windows.Forms.Screen]::PrimaryScreen)
    }

    # Find Claude Code window (always needed)
    $claudeProcess = Get-Process | Where-Object {
        ($_.Name -match "(?i)claude" -or $_.MainWindowTitle -match "(?i)claude") -and
        $_.MainWindowHandle -ne 0
    } | Select-Object -First 1

    if ($monitorMode -eq "claude") {
        if ($claudeProcess) {
            return @([System.Windows.Forms.Screen]::FromHandle($claudeProcess.MainWindowHandle))
        }
        return @([System.Windows.Forms.Screen]::PrimaryScreen)
    }

    # "both" — primary + non-primary monitors.
    # If native toast is enabled, skip primary (toast already covers it).
    $result  = @{}
    $skipPrimary = [bool]$config.nativeToast.enabled

    if (-not $skipPrimary) {
        $primary = [System.Windows.Forms.Screen]::PrimaryScreen
        $result[$primary.DeviceName] = $primary
    }

    Get-Process | Where-Object { $_.MainWindowHandle -ne 0 } | ForEach-Object {
        try {
            $s = [System.Windows.Forms.Screen]::FromHandle($_.MainWindowHandle)
            if (-not $s.Primary -and -not $result.ContainsKey($s.DeviceName)) {
                $result[$s.DeviceName] = $s
            }
        } catch {}
    }

    return $result.Values
}

# --- Helper: Show native Windows toast (WinRT) ---
function Show-Toast {
    param([string]$Title, [string]$Message)
    if (-not $config.nativeToast.enabled) { return }
    try {
        [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
        [Windows.UI.Notifications.ToastNotification, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
        [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null

        $t = [System.Net.WebUtility]::HtmlEncode($Title)
        $m = [System.Net.WebUtility]::HtmlEncode($Message)
        $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
        $xml.LoadXml("<?xml version=`"1.0`"?><toast><visual><binding template=`"ToastText02`"><text id=`"1`">$t</text><text id=`"2`">$m</text></binding></visual></toast>")
        $toast = New-Object Windows.UI.Notifications.ToastNotification $xml
        [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier("PowerShell.ClaudeCode").Show($toast)
    } catch {}
}

# --- Helper: Build a WPF window for a given screen (no Show yet) ---
function New-PopupWindow {
    param(
        [string]$Title,
        [string]$Message,
        [string]$AccentColor,
        [string]$IconText,
        [System.Windows.Forms.Screen]$Screen
    )

    $safeTitle   = [System.Security.SecurityElement]::Escape($Title)
    $safeMessage = [System.Security.SecurityElement]::Escape($Message)

    # WPF Window.Left/Top use logical (DIP) units.
    # WinForms WorkingArea for the PRIMARY monitor returns logical units,
    # but virtual-desktop X/Y positions of NON-PRIMARY monitors are in physical pixels.
    # We detect the real DPI scale via Graphics.DpiX (system DPI / 96).
    $g        = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
    $dpiScale = $g.DpiX / 96.0
    $g.Dispose()

    if ($Screen.Primary) {
        # Use WPF SystemParameters directly — already in logical units.
        $wpfWorkArea = [System.Windows.SystemParameters]::WorkArea
        $rightEdge   = $wpfWorkArea.Right
        $bottomEdge  = $wpfWorkArea.Bottom
    } else {
        $bounds     = $Screen.WorkingArea
        $rightEdge  = [Math]::Floor($bounds.Right  / $dpiScale)
        $bottomEdge = [Math]::Floor($bounds.Bottom / $dpiScale)
    }
    $xaml = @"
<Window
    xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
    WindowStyle="None" AllowsTransparency="True" Background="Transparent"
    Topmost="True" ShowInTaskbar="False" Width="320" Height="90">
  <Border CornerRadius="10" Background="#E61E1E2E"
          BorderBrush="$AccentColor" BorderThickness="1">
    <Border.Effect>
      <DropShadowEffect Color="Black" BlurRadius="18" ShadowDepth="4" Opacity="0.55"/>
    </Border.Effect>
    <Grid Margin="14,12,14,12">
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="32"/>
        <ColumnDefinition Width="*"/>
      </Grid.ColumnDefinitions>
      <Border Grid.Column="0" Width="26" Height="26" CornerRadius="13"
              Background="$AccentColor" VerticalAlignment="Center">
        <TextBlock Text="$IconText" Foreground="#1E1E2E" FontWeight="Bold"
                   FontSize="13" HorizontalAlignment="Center" VerticalAlignment="Center"/>
      </Border>
      <StackPanel Grid.Column="1" Margin="10,0,0,0" VerticalAlignment="Center">
        <TextBlock Text="$safeTitle" FontFamily="Segoe UI" FontWeight="SemiBold"
                   FontSize="12" Foreground="White"/>
        <TextBlock Text="$safeMessage" FontFamily="Segoe UI" FontSize="11"
                   Foreground="#A6ADC8" TextWrapping="Wrap" Margin="0,3,0,0"/>
      </StackPanel>
    </Grid>
  </Border>
</Window>
"@
    try {
        $reader = [System.Xml.XmlReader]::Create([System.IO.StringReader]$xaml)
        $win    = [System.Windows.Markup.XamlReader]::Load($reader)
        if (-not $win) { return $null }
        $win.Left = $rightEdge - 336
        $win.Top  = $bottomEdge - 106
        return $win
    } catch {
        return $null
    }
}

# --- Helper: Show popup (and/or play sound) ---
# Sound playback is independent of popup visibility: if sound.enabled is true
# and a valid SoundFile is given, the sound plays even when customPopup.enabled
# is false. When popup is off, we pump the dispatcher ourselves so MediaPlayer
# can finish playback before the script exits.
function Show-Popup {
    param(
        [string]$Title,
        [string]$Message,
        [string]$AccentColor = "#89B4FA",
        [string]$IconText    = "i",
        [string]$SoundFile   = ""
    )

    # Start sound (async — MediaPlayer needs a message pump to actually play)
    $script:_player = $null
    if ($config.sound.enabled -and $SoundFile -and (Test-Path $SoundFile)) {
        try {
            $script:_player = New-Object System.Windows.Media.MediaPlayer
            $script:_player.Volume = [double]$config.sound.volume
            $script:_player.Open([uri]::new($SoundFile))
            $script:_player.Play()
        } catch { $script:_player = $null }
    }

    if (-not $config.customPopup.enabled) {
        # No popup to pump the dispatcher → pump it here until the sound ends
        # (or a safety timeout fires, in case MediaEnded never does).
        if ($script:_player) {
            $frame = New-Object System.Windows.Threading.DispatcherFrame
            $script:_player.Add_MediaEnded({ $frame.Continue = $false }.GetNewClosure())
            $timer = New-Object System.Windows.Threading.DispatcherTimer
            $timer.Interval = [TimeSpan]::FromSeconds(5)
            $timer.Add_Tick({ $frame.Continue = $false }.GetNewClosure())
            $timer.Start()
            [System.Windows.Threading.Dispatcher]::PushFrame($frame)
            $timer.Stop()
        }
        return
    }

    $screens = Get-TargetScreens

    $windows = @()
    foreach ($screen in $screens) {
        $win = New-PopupWindow -Title $Title -Message $Message `
                               -AccentColor $AccentColor -IconText $IconText -Screen $screen
        if ($win) { $windows += $win }
    }

    if ($windows.Count -eq 0) { return }

    foreach ($win in $windows) {
        # Create timer BEFORE closures so GetNewClosure captures it correctly
        $capturedWin   = $win
        $capturedTimer = New-Object System.Windows.Threading.DispatcherTimer
        $capturedTimer.Interval = [TimeSpan]::FromMilliseconds(4000)

        $tickHandler = {
            $capturedTimer.Stop()
            $capturedWin.Close()
        }.GetNewClosure()

        $capturedTimer.Add_Tick($tickHandler)

        $loadedHandler = {
            $capturedTimer.Start()
        }.GetNewClosure()

        $win.Add_Loaded($loadedHandler)
    }

    # Show all windows simultaneously; ShowDialog on last one pumps the message loop
    for ($i = 0; $i -lt ($windows.Count - 1); $i++) {
        $windows[$i].Show()
    }

    $windows[-1].ShowDialog() | Out-Null
}

# --- Route by event type ---
try {
    switch ($eventName) {

        "PermissionRequest" {
            Show-Toast -Title "Action Required" -Message "Claude is waiting for your input."
            Show-Popup -Title "Action Required" -Message "Claude is waiting for your input." `
                       -AccentColor "#FAB387" -IconText "!" `
                       -SoundFile "$soundsDir\mixkit-kids-cartoon-close-bells-2256.wav"
        }

        "Stop" {
            Show-Toast -Title "Claude Code - Done" -Message "Claude has finished working."
            Show-Popup -Title "Claude Code - Done" -Message "Claude has finished working." `
                       -AccentColor "#A6E3A1" -IconText "v" `
                       -SoundFile "$soundsDir\mixkit-cartoon-positive-sound-2255.wav"
        }

        "SubagentStop" {
            Show-Toast -Title "Subagent Done" -Message "A background agent has completed its task."
            Show-Popup -Title "Subagent Done" -Message "A background agent has completed its task." `
                       -AccentColor "#89B4FA" -IconText "i" `
                       -SoundFile "$soundsDir\mixkit-bubble-pop-up-alert-notification-2357.wav"
        }

        "StopFailure" {
            Show-Toast -Title "Claude Code - Error" -Message "Claude encountered an error."
            Show-Popup -Title "Claude Code - Error" -Message "Claude encountered an error." `
                       -AccentColor "#F38BA8" -IconText "x" `
                       -SoundFile "$soundsDir\mixkit-cartoon-girl-saying-no-no-no-2257.wav"
        }

        default {
            Show-Popup -Title "Claude Code" -Message "Notification." `
                       -SoundFile "$soundsDir\mixkit-bubble-pop-up-alert-notification-2357.wav"
        }
    }
} catch {}

exit 0
