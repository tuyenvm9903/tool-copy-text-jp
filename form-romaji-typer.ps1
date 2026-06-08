#Requires -Version 5.1
<#
.SYNOPSIS
  Gõ chữ Nhật (Kanji) vào Fujitsu FORM — FORM không hỗ trợ Ctrl+V / double-click paste.

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File tools\form-romaji-typer.ps1 -Hotkey

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File tools\form-romaji-typer.ps1 -Watch
#>
param(
    [string]$Csv,
    [switch]$Hotkey,
    [switch]$Watch,
    [string]$HotkeyName = 'F9',
    [double]$Delay = 2.0,
    [int]$IntervalMs = 20
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$ClipboardPrefix = 'FORM_JP>>>'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

if (-not ('FormInjector' -as [type])) {
    Add-Type -ReferencedAssemblies System.Windows.Forms @"
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;

public static class FormInjector {
    private const int INPUT_KEYBOARD = 1;
    private const uint KEYEVENTF_KEYUP = 0x0002;
    private const uint KEYEVENTF_UNICODE = 0x0004;
    private const uint WM_CHAR = 0x0102;

    private static bool prevF6, prevF8, prevCombo;

    [StructLayout(LayoutKind.Sequential)]
    private struct INPUT {
        public uint type;
        public InputUnion union;
    }

    [StructLayout(LayoutKind.Explicit)]
    private struct InputUnion {
        [FieldOffset(0)] public KEYBDINPUT ki;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct KEYBDINPUT {
        public ushort wVk;
        public ushort wScan;
        public uint dwFlags;
        public uint time;
        public UIntPtr dwExtraInfo;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct GUITHREADINFO {
        public int cbSize;
        public int flags;
        public IntPtr hwndActive;
        public IntPtr hwndFocus;
        public IntPtr hwndCapture;
        public IntPtr hwndMenuOwner;
        public IntPtr hwndMoveSize;
        public IntPtr hwndCaret;
        public int rcLeft;
        public int rcTop;
        public int rcRight;
        public int rcBottom;
    }

    [DllImport("user32.dll", SetLastError = true)]
    private static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);

    [DllImport("user32.dll")]
    private static extern short GetAsyncKeyState(int vKey);

    [DllImport("user32.dll")]
    private static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessage(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

    [DllImport("user32.dll")]
    private static extern bool GetGUIThreadInfo(uint idThread, ref GUITHREADINFO lpsi);

    public static string ClipboardPrefix = "FORM_JP>>>";
    public static string LogPath = Path.Combine(Path.GetTempPath(), "form-jp-inject.log");

    private static void Log(string msg) {
        string line = DateTime.Now.ToString("HH:mm:ss") + " " + msg;
        Console.WriteLine(line);
        try { File.AppendAllText(LogPath, line + Environment.NewLine, Encoding.UTF8); } catch { }
    }

    public static string GetClipboardJapanese() {
        try {
            if (!Clipboard.ContainsText()) return "";
            string clip = Clipboard.GetText() ?? "";
            if (clip.StartsWith(ClipboardPrefix))
                return clip.Substring(ClipboardPrefix.Length).Trim();
            return clip.Trim();
        } catch { return ""; }
    }

    private static bool IsDown(int vk) {
        return (GetAsyncKeyState(vk) & 0x8000) != 0;
    }

    public static bool CheckHotkeyPressed() {
        bool f6 = IsDown(0x75);
        bool f8 = IsDown(0x77);
        bool combo = IsDown(0x11) && IsDown(0x12) && IsDown(0x4A);
        bool fire = (f6 && !prevF6) || (f8 && !prevF8) || (combo && !prevCombo);
        prevF6 = f6;
        prevF8 = f8;
        prevCombo = combo;
        return fire;
    }

    public static IntPtr GetTargetHwnd() {
        IntPtr fg = GetForegroundWindow();
        uint pid;
        uint tid = GetWindowThreadProcessId(fg, out pid);
        var gti = new GUITHREADINFO();
        gti.cbSize = Marshal.SizeOf(typeof(GUITHREADINFO));
        if (GetGUIThreadInfo(tid, ref gti)) {
            if (gti.hwndCaret != IntPtr.Zero) return gti.hwndCaret;
            if (gti.hwndFocus != IntPtr.Zero) return gti.hwndFocus;
        }
        return fg;
    }

    public static string GetWindowTitle(IntPtr hwnd) {
        var sb = new StringBuilder(256);
        GetWindowText(hwnd, sb, 256);
        return sb.ToString();
    }

    private static void KeyUnicode(char c) {
        var down = new INPUT {
            type = INPUT_KEYBOARD,
            union = new InputUnion { ki = new KEYBDINPUT { wScan = c, dwFlags = KEYEVENTF_UNICODE } }
        };
        var up = new INPUT {
            type = INPUT_KEYBOARD,
            union = new InputUnion { ki = new KEYBDINPUT { wScan = c, dwFlags = KEYEVENTF_UNICODE | KEYEVENTF_KEYUP } }
        };
        SendInput(1, new INPUT[] { down }, Marshal.SizeOf(typeof(INPUT)));
        SendInput(1, new INPUT[] { up }, Marshal.SizeOf(typeof(INPUT)));
    }

    public static void TypeText(string text, int intervalMs) {
        if (string.IsNullOrEmpty(text)) return;
        IntPtr fg = GetForegroundWindow();
        IntPtr target = GetTargetHwnd();
        Log("[FORM] Top: " + GetWindowTitle(fg));
        Log("[FORM] Target HWND: " + target.ToString("X"));

        foreach (char c in text) {
            if (c == '\r') continue;
            if (c == '\n') SendMessage(target, WM_CHAR, (IntPtr)13, IntPtr.Zero);
            else if (c == '\t') SendMessage(target, WM_CHAR, (IntPtr)9, IntPtr.Zero);
            else {
                SendMessage(target, WM_CHAR, (IntPtr)c, IntPtr.Zero);
                if (target == fg) KeyUnicode(c);
            }
            if (intervalMs > 0) Thread.Sleep(intervalMs);
        }
    }

    public static void InjectFromClipboard(int intervalMs) {
        System.Media.SystemSounds.Beep.Play();
        string text = GetClipboardJapanese();
        if (string.IsNullOrWhiteSpace(text)) {
            Log("[!] Clipboard trong - click dong chu Nhat trong launcher.");
            return;
        }
        Log("[OK] Go: " + text);
        Thread.Sleep(200);
        TypeText(text, intervalMs);
        Log("[OK] Xong.");
    }
}
"@
}

function Import-JapaneseCsv {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        throw "CSV not found: $Path"
    }
    $rows = Import-Csv -LiteralPath $Path -Encoding UTF8
    if (-not $rows) { return @() }

    $cols = $rows[0].PSObject.Properties.Name
    $rowKey = ($cols | Where-Object { $_ -in @('Row', 'row') } | Select-Object -First 1)
    $colKey = ($cols | Where-Object { $_ -in @('Col', 'col') } | Select-Object -First 1)
    $jpKey = ($cols | Where-Object { $_ -in @('Chữ Nhật', 'Literal', 'Japanese', '日本語') } | Select-Object -First 1)
    $readingKey = ($cols | Where-Object { $_ -in @('Cách đọc Hiragana/Katakana', 'Reading', 'Kana') } | Select-Object -First 1)
    $romajiKey = ($cols | Where-Object { $_ -match 'Romaji' } | Select-Object -First 1)

    if (-not $jpKey) { throw "CSV thiếu cột chữ Nhật (Chữ Nhật / Literal)" }

    $out = @()
    foreach ($r in $rows) {
        $jp = [string]$r.$jpKey
        if ([string]::IsNullOrWhiteSpace($jp)) { continue }
        $out += [pscustomobject]@{
            Row = if ($rowKey) { [int]$r.$rowKey } else { 0 }
            Col = if ($colKey) { [int]$r.$colKey } else { 0 }
            Japanese = $jp.Trim()
            Reading = if ($readingKey) { [string]$r.$readingKey } else { '' }
            Romaji = if ($romajiKey) { [string]$r.$romajiKey } else { '' }
        }
    }
    return $out | Sort-Object Row, Col
}

function Send-JapaneseText {
    param(
        [string]$Text,
        [int]$IntervalMs = 30
    )
    [FormInjector]::TypeText($Text, $IntervalMs)
}

function Get-ClipboardJapanese {
    [FormInjector]::ClipboardPrefix = $ClipboardPrefix
    return [FormInjector]::GetClipboardJapanese()
}

function Resolve-HotkeyVk {
    param([string]$Name)
    switch ($Name.ToUpperInvariant()) {
        'F1'  { return 0x70 }
        'F2'  { return 0x71 }
        'F3'  { return 0x72 }
        'F4'  { return 0x73 }
        'F5'  { return 0x74 }
        'F6'  { return 0x75 }
        'F7'  { return 0x76 }
        'F8'  { return 0x77 }
        'F9'  { return 0x78 }
        'F10' { return 0x79 }
        'F11' { return 0x7A }
        'F12' { return 0x7B }
        default { throw "Hotkey không hỗ trợ: $Name (dùng F1–F12)" }
    }
}

function Start-HotkeyInjector {
    param(
        [string]$KeyName,
        [int]$IntervalMs
    )

    [FormInjector]::ClipboardPrefix = $ClipboardPrefix
    $preview = Get-ClipboardJapanese
    $logPath = [FormInjector]::LogPath

    Write-Host '=== FORM Japanese Injector ===' -ForegroundColor Cyan
    Write-Host ''
    Write-Host 'BUOC 1: Launcher -> click dong chu Nhat (copy TRUOC)'
    Write-Host 'BUOC 2: FORM -> menu 項目(I) -> 固定リテラル'
    Write-Host '         -> click vi tri Row/Col (con tro den)'
    Write-Host 'BUOC 3: Nhan F6 hoac F8 hoac Ctrl+Alt+J'
    Write-Host ''
    Write-Host 'Phim: F6 / F8 / Ctrl+Alt+J  (F9 = PF9 CAN trong FORM)'
    Write-Host "Log: $logPath"
    Write-Host ''
    if ($preview) {
        Write-Host "Clipboard: $preview" -ForegroundColor Yellow
    } else {
        Write-Host 'Clipboard TRONG - click dong trong launcher!' -ForegroundColor Red
    }
    Write-Host ''
    Write-Host 'Dang cho phim... (Ctrl+C de thoat)' -ForegroundColor Green
    Write-Host ''

    $lastFire = [DateTime]::MinValue
    while ($true) {
        if ([FormInjector]::CheckHotkeyPressed()) {
            $now = [DateTime]::UtcNow
            if (($now - $lastFire).TotalMilliseconds -gt 800) {
                [FormInjector]::InjectFromClipboard($IntervalMs)
                $lastFire = $now
            }
            Start-Sleep -Milliseconds 400
        }
        Start-Sleep -Milliseconds 40
    }
}

function Start-JapaneseWatch {
    param([double]$DelaySec, [int]$IntervalMs)
    $last = ''
    Write-Host '=== FORM Japanese Injector (Watch) ===' -ForegroundColor Cyan
    Write-Host 'FORM không paste được — script sẽ GÕ Kanji trực tiếp.'
    Write-Host '1) Giữ script chạy'
    Write-Host '2) Mở mfg-to-smd-launcher.html → click dòng chữ Nhật'
    Write-Host '3) Trong ${DelaySec}s click vào ô text FORM (con trỏ đen)'
    Write-Host "Prefix clipboard: $ClipboardPrefix"
    Write-Host 'Ctrl+C để dừng.'
    Write-Host ''
    while ($true) {
        $clip = ''
        try {
            if ([System.Windows.Forms.Clipboard]::ContainsText()) {
                $clip = [System.Windows.Forms.Clipboard]::GetText()
            }
        } catch { }

        if ($clip -and $clip -ne $last -and $clip.StartsWith($ClipboardPrefix)) {
            $payload = $clip.Substring($ClipboardPrefix.Length).Trim()
            if ($payload) {
                Write-Host "Nhận: $payload"
                Write-Host "Gõ sau ${DelaySec}s — focus FORM ngay!"
                Start-Sleep -Seconds $DelaySec
                Send-JapaneseText -Text $payload -IntervalMs $IntervalMs
                Write-Host 'Xong.' -ForegroundColor Green
            }
            $last = $clip
        }
        Start-Sleep -Milliseconds 200
    }
}

function Show-JapaneseGui {
    param([object[]]$Entries)

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'FORM Japanese Injector'
    $form.Size = New-Object System.Drawing.Size(920, 580)
    $form.StartPosition = 'CenterScreen'

    $info = New-Object System.Windows.Forms.Label
    $info.AutoSize = $false
    $info.Size = New-Object System.Drawing.Size(880, 52)
    $info.Location = New-Object System.Drawing.Point(12, 10)
    $info.Text = "FORM không hỗ trợ Ctrl+V. Chọn dòng → focus FORM → script gõ Kanji (SendInput Unicode)."
    $form.Controls.Add($info)

    $delayLabel = New-Object System.Windows.Forms.Label
    $delayLabel.Text = 'Delay (giây):'
    $delayLabel.Location = New-Object System.Drawing.Point(12, 68)
    $delayLabel.AutoSize = $true
    $form.Controls.Add($delayLabel)

    $delayBox = New-Object System.Windows.Forms.TextBox
    $delayBox.Text = '2'
    $delayBox.Width = 48
    $delayBox.Location = New-Object System.Drawing.Point(100, 64)
    $form.Controls.Add($delayBox)

    $status = New-Object System.Windows.Forms.Label
    $status.AutoSize = $true
    $status.Location = New-Object System.Drawing.Point(170, 68)
    $status.Text = 'Sẵn sàng.'
    $form.Controls.Add($status)

    $grid = New-Object System.Windows.Forms.DataGridView
    $grid.Location = New-Object System.Drawing.Point(12, 98)
    $grid.Size = New-Object System.Drawing.Size(880, 400)
    $grid.ReadOnly = $true
    $grid.AllowUserToAddRows = $false
    $grid.SelectionMode = 'FullRowSelect'
    $grid.MultiSelect = $false
    $grid.AutoSizeColumnsMode = 'Fill'
    $form.Controls.Add($grid)

    $btnOpen = New-Object System.Windows.Forms.Button
    $btnOpen.Text = 'Mở CSV…'
    $btnOpen.Location = New-Object System.Drawing.Point(12, 512)
    $btnOpen.Width = 100
    $form.Controls.Add($btnOpen)

    $btnType = New-Object System.Windows.Forms.Button
    $btnType.Text = 'Gõ Kanji dòng chọn'
    $btnType.Location = New-Object System.Drawing.Point(120, 512)
    $btnType.Width = 140
    $form.Controls.Add($btnType)

    $btnWatch = New-Object System.Windows.Forms.Button
    $btnWatch.Text = 'Bật Watch (browser click)'
    $btnWatch.Location = New-Object System.Drawing.Point(270, 512)
    $btnWatch.Width = 160
    $form.Controls.Add($btnWatch)

    $script:AllEntries = @($Entries)

    function Set-GridData {
        param([object[]]$Data)
        $grid.DataSource = $null
        $grid.DataSource = $Data
        if ($grid.Columns['Japanese']) { $grid.Columns['Japanese'].HeaderText = 'Chữ Nhật' }
        if ($grid.Columns['Reading']) { $grid.Columns['Reading'].HeaderText = 'Kana' }
        if ($grid.Columns['Romaji']) { $grid.Columns['Romaji'].HeaderText = 'Romaji' }
    }

    Set-GridData -Data $script:AllEntries

    $typeAction = {
        if ($grid.CurrentRow -eq $null) { return }
        $jp = [string]$grid.CurrentRow.Cells['Japanese'].Value
        if ([string]::IsNullOrWhiteSpace($jp)) { return }
        $delaySec = 2.0
        [void][double]::TryParse($delayBox.Text, [ref]$delaySec)
        if ($delaySec -lt 0.5) { $delaySec = 0.5 }
        for ($i = [int][math]::Ceiling($delaySec); $i -ge 1; $i--) {
            $status.Text = "Focus FORM — gõ sau ${i}s…"
            $form.Refresh()
            Start-Sleep -Seconds 1
        }
        $status.Text = 'Đang gõ Kanji…'
        $form.Refresh()
        Send-JapaneseText -Text $jp -IntervalMs $IntervalMs
        $status.Text = "Đã gõ: $jp"
    }

    $btnType.Add_Click({ & $typeAction })
    $grid.Add_CellDoubleClick({ & $typeAction })

    $btnWatch.Add_Click({
        $delaySec = 2.0
        [void][double]::TryParse($delayBox.Text, [ref]$delaySec)
        $form.Hide()
        try {
            Start-JapaneseWatch -DelaySec $delaySec -IntervalMs $IntervalMs
        } finally {
            $form.Show()
        }
    })

    $btnOpen.Add_Click({
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Filter = 'CSV (*.csv)|*.csv|All (*.*)|*.*'
        $dlg.InitialDirectory = $ScriptDir
        if ($dlg.ShowDialog() -eq 'OK') {
            $script:AllEntries = Import-JapaneseCsv -Path $dlg.FileName
            Set-GridData -Data $script:AllEntries
            $status.Text = "Đã load $($script:AllEntries.Count) dòng từ $($dlg.FileName)"
        }
    })

    if (-not $script:AllEntries.Count) {
        $status.Text = 'Mở CSV hoặc dùng -Watch với browser launcher.'
    }

    [void]$form.ShowDialog()
}

$entries = @()
if ($Csv) {
    $entries = Import-JapaneseCsv -Path $Csv
}

if ($Watch) {
    Start-JapaneseWatch -DelaySec $Delay -IntervalMs $IntervalMs
} elseif ($Hotkey -or (-not $Csv)) {
    Start-HotkeyInjector -KeyName $HotkeyName -IntervalMs $IntervalMs
} else {
    Show-JapaneseGui -Entries $entries
}
