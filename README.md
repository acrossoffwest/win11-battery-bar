# win11-battery-bar

A thin transparent battery indicator for Windows 11. Reserves a 24px-tall strip across the bottom of the screen (above the taskbar) using the AppBar API and shows battery percent + estimated time remaining.

Pure PowerShell — no compile step, no .NET SDK, no installer.

## What it shows

- `33%   2h 14m left` — when on battery
- `33%   1h 12m to full` — when charging
- Color-coded: green when charging, orange under 30%, red under 15%, white otherwise

## Why

Windows 11 dropped the time-remaining estimate from the battery flyout, and the deskband API used by tools like BatteryBar Pro was removed too. This is a tiny replacement that uses the official Windows AppBar API to reserve screen space — so it never gets covered by other windows or the taskbar.

## Run it

Double-click `BatteryAppBar.vbs`. The `.vbs` launcher hides the PowerShell console window. The script is `BatteryAppBar.ps1`.

To exit: right-click the bar → Exit. Don't force-kill the process — that orphans the AppBar reservation and leaves a gap above your taskbar until you restart explorer.exe.

## Autostart at login

```powershell
$startup = [Environment]::GetFolderPath('Startup')
$wsh = New-Object -ComObject WScript.Shell
$sc = $wsh.CreateShortcut("$startup\BatteryAppBar.lnk")
$sc.TargetPath = "$PWD\BatteryAppBar.vbs"
$sc.WorkingDirectory = "$PWD"
$sc.Save()
```

To disable: delete the shortcut from `shell:startup`.

## Tweaks

In `BatteryAppBar.ps1`:

- `$BarHeight = 24` — strip height in pixels
- Font size on the `$label.Font` line (currently 17px)
- `$label.TextAlign` — `MiddleRight` / `MiddleLeft` / `MiddleCenter`
- `$label.Padding` — distance from the edge
- Background: set `$form.BackColor` to a non-magic color and remove `$form.TransparencyKey` to get an opaque strip
- Refresh interval: `$timer.Interval = 30000` (ms)

## How it works

- `SHAppBarMessage` (shell32.dll) registers the window as an AppBar — Windows reserves screen space for it and other windows respect the boundary
- `SetProcessDPIAware` ensures coordinates are in physical pixels (otherwise the bar comes out scaled-up on HiDPI displays)
- `WS_EX_TOOLWINDOW` extended style hides it from Alt+Tab
- `TransparencyKey` makes the magic background color (magenta) render as transparent
- `Windows.Devices.Power.Battery` (WinRT) gives charge rate in mW so we can compute time-to-empty *and* time-to-full — the older Win32 `GetSystemPowerStatus` only reports time when discharging
