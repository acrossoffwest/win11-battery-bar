Add-Type -Namespace W -Name DPI -MemberDefinition @'
[DllImport("user32.dll")]
public static extern bool SetProcessDPIAware();
'@
[W.DPI]::SetProcessDPIAware() | Out-Null

Add-Type -Namespace W -Name Style -MemberDefinition @'
public const int GWL_EXSTYLE = -20;
public const int WS_EX_TOOLWINDOW = 0x00000080;
[DllImport("user32.dll")]
public static extern int GetWindowLong(System.IntPtr hWnd, int nIndex);
[DllImport("user32.dll")]
public static extern int SetWindowLong(System.IntPtr hWnd, int nIndex, int dwNewLong);
'@

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

[Windows.Devices.Power.Battery, Windows.Devices.Power, ContentType=WindowsRuntime] | Out-Null

function Get-BatteryReport {
    $r = [Windows.Devices.Power.Battery]::AggregateBattery.GetReport()
    $remaining = $r.RemainingCapacityInMilliwattHours
    $full      = $r.FullChargeCapacityInMilliwattHours
    $rate      = $r.ChargeRateInMilliwatts
    $status    = $r.Status.ToString()
    $pct = if ($full -gt 0) { [int][math]::Round(($remaining / [double]$full) * 100) } else { 0 }
    $sec = -1
    if ($rate -gt 0)     { $sec = [int]((($full - $remaining) / [double]$rate) * 3600) }
    elseif ($rate -lt 0) { $sec = [int]((     $remaining     / [double](-$rate)) * 3600) }
    [PSCustomObject]@{ Percent = $pct; Status = $status; Seconds = $sec }
}

function Format-Remaining([int]$seconds) {
    if ($seconds -lt 0) { return '...' }
    $h = [int][math]::Floor($seconds / 3600)
    $m = [int][math]::Floor(($seconds % 3600) / 60)
    if ($h -gt 0) { '{0}h {1:D2}m' -f $h, $m } else { '{0}m' -f $m }
}

Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public static class AppBar {
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int left, top, right, bottom; }

    [StructLayout(LayoutKind.Sequential)]
    public struct APPBARDATA {
        public uint   cbSize;
        public IntPtr hWnd;
        public uint   uCallbackMessage;
        public uint   uEdge;
        public RECT   rc;
        public IntPtr lParam;
    }

    public const uint ABM_NEW      = 0x00;
    public const uint ABM_REMOVE   = 0x01;
    public const uint ABM_QUERYPOS = 0x02;
    public const uint ABM_SETPOS   = 0x03;
    public const uint ABE_BOTTOM   = 3;
    public const uint APPBAR_MSG   = 0x8001;

    [DllImport("shell32.dll")]
    public static extern uint SHAppBarMessage(uint dwMessage, ref APPBARDATA pData);

    public static RECT Register(IntPtr hWnd, int height) {
        APPBARDATA d = new APPBARDATA();
        d.cbSize = (uint)Marshal.SizeOf(d);
        d.hWnd = hWnd;
        d.uCallbackMessage = APPBAR_MSG;
        SHAppBarMessage(ABM_NEW, ref d);
        return SetEdge(hWnd, height);
    }

    public static RECT SetEdge(IntPtr hWnd, int height) {
        APPBARDATA d = new APPBARDATA();
        d.cbSize = (uint)Marshal.SizeOf(d);
        d.hWnd = hWnd;
        d.uEdge = ABE_BOTTOM;
        var screen = Screen.PrimaryScreen.Bounds;
        d.rc.left = screen.Left;
        d.rc.right = screen.Right;
        d.rc.top = screen.Bottom - height;
        d.rc.bottom = screen.Bottom;
        SHAppBarMessage(ABM_QUERYPOS, ref d);
        d.rc.top = d.rc.bottom - height;
        SHAppBarMessage(ABM_SETPOS, ref d);
        return d.rc;
    }

    public static void Unregister(IntPtr hWnd) {
        APPBARDATA d = new APPBARDATA();
        d.cbSize = (uint)Marshal.SizeOf(d);
        d.hWnd = hWnd;
        SHAppBarMessage(ABM_REMOVE, ref d);
    }
}

public class AppBarHook : NativeWindow {
    public event EventHandler PosChanged;
    protected override void WndProc(ref Message m) {
        if ((uint)m.Msg == AppBar.APPBAR_MSG) {
            if ((int)m.WParam == 1) {
                if (PosChanged != null) PosChanged(this, EventArgs.Empty);
            }
        }
        base.WndProc(ref m);
    }
}
'@

$BarHeight = 24

$form = New-Object System.Windows.Forms.Form
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
$form.StartPosition   = [System.Windows.Forms.FormStartPosition]::Manual
$form.ShowInTaskbar   = $false
$form.BackColor       = [System.Drawing.Color]::Magenta
$form.TransparencyKey = [System.Drawing.Color]::Magenta
$form.Text            = 'BatteryAppBar'

$label = New-Object System.Windows.Forms.Label
$label.Dock      = [System.Windows.Forms.DockStyle]::Fill
$label.TextAlign = [System.Drawing.ContentAlignment]::MiddleRight
$label.Padding   = New-Object System.Windows.Forms.Padding 0, 0, 24, 0
$label.ForeColor = [System.Drawing.Color]::White
$label.Font      = New-Object System.Drawing.Font 'Segoe UI', 17, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
$form.Controls.Add($label)

function Update-Display {
    $b = Get-BatteryReport
    $charging = ($b.Status -eq 'Charging')
    $time = Format-Remaining $b.Seconds
    $suffix = if ($charging) { 'to full' } else { 'left' }
    $label.Text = "$($b.Percent)%   $time $suffix"
    $label.ForeColor = if     ($charging)         { [System.Drawing.Color]::FromArgb(120, 230, 130) }
                       elseif ($b.Percent -le 15) { [System.Drawing.Color]::FromArgb(255, 120, 120) }
                       elseif ($b.Percent -le 30) { [System.Drawing.Color]::FromArgb(255, 200, 100) }
                       else                       { [System.Drawing.Color]::White }
}

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 30000
$timer.add_Tick({ Update-Display })
$timer.Start()
Update-Display

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$exit = $menu.Items.Add('Exit')
$exit.add_Click({ $form.Close() })
$form.ContextMenuStrip  = $menu
$label.ContextMenuStrip = $menu

function Apply-Bounds($rc) {
    $form.SetBounds($rc.left, $rc.top, ($rc.right - $rc.left), ($rc.bottom - $rc.top))
}

$form.add_Load({
    $ex = [W.Style]::GetWindowLong($form.Handle, [W.Style]::GWL_EXSTYLE)
    [W.Style]::SetWindowLong($form.Handle, [W.Style]::GWL_EXSTYLE, $ex -bor [W.Style]::WS_EX_TOOLWINDOW) | Out-Null

    $rc = [AppBar]::Register($form.Handle, $BarHeight)
    Apply-Bounds $rc

    $script:hook = New-Object AppBarHook
    $script:hook.AssignHandle($form.Handle)
    $script:hook.add_PosChanged({
        $newRc = [AppBar]::SetEdge($form.Handle, $BarHeight)
        Apply-Bounds $newRc
    })
})

$form.add_FormClosing({
    if ($script:hook) { $script:hook.ReleaseHandle() }
    [AppBar]::Unregister($form.Handle)
})

[System.Windows.Forms.Application]::Run($form)
