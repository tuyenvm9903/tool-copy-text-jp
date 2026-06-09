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
$ColorClipboardPrefix = 'FORM_COLOR>>>'
$FieldClipboardPrefix = 'FORM_FIELD>>>'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$configPath = Join-Path $ScriptDir 'form-helper-config.json'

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

    private static bool prevF2, prevF6, prevF7, prevF8;
    private static bool prevCombo, prevColorCombo, prevLenCombo, prevLitCombo, prevNumCombo, prevAlphaCombo;
    private static bool prevShiftN, prevShiftA, prevShiftS, prevShiftF, prevShiftJ, prevShiftM;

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
    public static string ColorClipboardPrefix = "FORM_COLOR>>>";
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

    private static bool ShiftDown() {
        return IsDown(0x10) || IsDown(0xA0) || IsDown(0xA1);
    }

    // 0=none 1=text 2=color 3=numeric 4=alpha 6=length 7=fixed-literal 8=japanese 9=mixed 10=signed
    public static int CheckHotkeyAction() {
        bool f2 = IsDown(0x71);
        bool f6 = IsDown(0x75);
        bool f7 = IsDown(0x76);
        bool f8 = IsDown(0x77);
        bool textCombo = IsDown(0x11) && IsDown(0x12) && IsDown(0x4A);
        bool colorCombo = IsDown(0x11) && IsDown(0x12) && IsDown(0x4B);
        bool lenCombo = IsDown(0x11) && IsDown(0x12) && IsDown(0x4C);
        bool litCombo = IsDown(0x11) && IsDown(0x12) && IsDown(0x46);
        bool numCombo = IsDown(0x11) && IsDown(0x12) && IsDown(0x4E);
        bool alphaCombo = IsDown(0x11) && IsDown(0x12) && IsDown(0x41);
        bool shift = ShiftDown();
        bool sn = shift && IsDown(0x4E);
        bool sa = shift && IsDown(0x41);
        bool ss = shift && IsDown(0x53);
        bool sf = shift && IsDown(0x46);
        bool sj = shift && IsDown(0x4A);
        bool sm = shift && IsDown(0x4D);
        int action = 0;
        if ((sf && !prevShiftF) || (litCombo && !prevLitCombo)) action = 7;
        else if ((f2 && !prevF2) || (lenCombo && !prevLenCombo)) action = 6;
        else if (ss && !prevShiftS) action = 10;
        else if ((sn && !prevShiftN) || (numCombo && !prevNumCombo)) action = 3;
        else if ((sa && !prevShiftA) || (alphaCombo && !prevAlphaCombo)) action = 4;
        else if ((sj && !prevShiftJ)) action = 8;
        else if ((sm && !prevShiftM)) action = 9;
        else if ((f7 && !prevF7) || (colorCombo && !prevColorCombo)) action = 2;
        else if ((f6 && !prevF6) || (f8 && !prevF8) || (textCombo && !prevCombo)) action = 1;
        prevF2 = f2; prevF6 = f6; prevF7 = f7; prevF8 = f8;
        prevCombo = textCombo; prevColorCombo = colorCombo; prevLenCombo = lenCombo;
        prevLitCombo = litCombo; prevNumCombo = numCombo; prevAlphaCombo = alphaCombo;
        prevShiftN = sn; prevShiftA = sa; prevShiftS = ss; prevShiftF = sf;
        prevShiftJ = sj; prevShiftM = sm;
        return action;
    }

    public static string GetClipboardColor() {
        try {
            if (!Clipboard.ContainsText()) return "";
            string clip = Clipboard.GetText() ?? "";
            if (clip.StartsWith(ColorClipboardPrefix))
                return clip.Substring(ColorClipboardPrefix.Length).Trim().ToUpperInvariant();
            return "";
        } catch { return ""; }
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

function Get-HelperConfig {
    if (Test-Path -LiteralPath $configPath) {
        return Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    return [pscustomobject]@{
        colorMacros = [pscustomobject]@{ H = '%ti'; DEFAULT = '%ti' }
        fieldTypeMacros = [pscustomobject]@{
            NumericInputOutput = [pscustomobject]@{ menuMacro = '%in'; hotkey = 'F5' }
            AlphaInputOutput = [pscustomobject]@{ menuMacro = '%ij'; hotkey = 'F4' }
            Output = [pscustomobject]@{ menuMacro = '%io'; hotkey = 'F3' }
        }
    }
}

function Get-ColorMacroConfig {
    return Get-HelperConfig
}

function Get-ClipboardFieldInfo {
    try {
        if (-not [System.Windows.Forms.Clipboard]::ContainsText()) { return $null }
        $clip = [System.Windows.Forms.Clipboard]::GetText()
        if (-not $clip.StartsWith($FieldClipboardPrefix)) { return $null }
        $body = $clip.Substring($FieldClipboardPrefix.Length).TrimStart('|')
        $parts = $body.Split('|')
        if ($parts.Count -lt 6) { return $null }
        return [pscustomobject]@{
            FieldId = $parts[0].Trim()
            MfgType = $parts[1].Trim()
            Row = $parts[2].Trim()
            Col = $parts[3].Trim()
            Length = $parts[4].Trim()
            FormItemType = $parts[5].Trim()
            MenuLabel = if ($parts.Count -gt 6) { $parts[6].Trim() } else { '' }
        }
    } catch { return $null }
}

function Get-FieldTypeMacro {
    param([string]$FormItemType)
    $cfg = Get-HelperConfig
    $macros = $cfg.fieldTypeMacros
    if (-not $macros) { return $null }
    if ($macros.PSObject.Properties.Name -contains $FormItemType) {
        return $macros.$FormItemType
    }
    return $null
}

function Invoke-FormFieldPlacement {
    param(
        [string]$ExpectedType,
        [string]$MacroKey
    )

    $info = Get-ClipboardFieldInfo
    if (-not $info) {
        Write-Host '[!] Clipboard khong co FORM_FIELD>>> — click dong Input Report trong launcher.' -ForegroundColor Red
        [System.Media.SystemSounds]::Beep.Play()
        return
    }
    if ($ExpectedType -and $info.FormItemType -ne $ExpectedType) {
        $pic = $info.FieldId
        Write-Host "[~] Clipboard type=$($info.FormItemType), phim cho $ExpectedType (van chay macro)" -ForegroundColor Yellow
    }

    $key = if ($MacroKey) { $MacroKey } else { $ExpectedType }
    $entry = Get-FieldTypeMacro -FormItemType $key
    if (-not $entry -and $ExpectedType) {
        $entry = Get-FieldTypeMacro -FormItemType $info.FormItemType
    }
    if (-not $entry -or -not $entry.menuMacro) {
        Write-Host "[!] Khong co menuMacro cho: $key" -ForegroundColor Red
        return
    }

    $label = if ($entry.label) { $entry.label } else { $info.MenuLabel }
    $hotkey = if ($entry.hotkey) { $entry.hotkey } else { '?' }
    Write-Host "[OK] $($info.FieldId) Row=$($info.Row) Col=$($info.Col) Len=$($info.Length) -> $label ($hotkey)" -ForegroundColor Green
    Write-Host '     Click vi tri tren luoi FORM, roi F2 go do dai (桁数)' -ForegroundColor Cyan
    Start-Sleep -Milliseconds 250
    [System.Windows.Forms.SendKeys]::SendWait([string]$entry.menuMacro)
    Write-Host '[OK] Da gui menu macro.' -ForegroundColor Green
}

function Invoke-FixedLiteralMenu {
    $cfg = Get-HelperConfig
    $entry = $null
    if ($cfg.fieldTypeMacros -and ($cfg.fieldTypeMacros.PSObject.Properties.Name -contains 'FixedLiteral')) {
        $entry = $cfg.fieldTypeMacros.FixedLiteral
    }
    $macro = if ($entry -and $entry.menuMacro) { $entry.menuMacro } elseif ($cfg.fixedLiteralMacro) { $cfg.fixedLiteralMacro } else { '%if' }
    $hk = if ($entry -and $entry.hotkey) { $entry.hotkey } else { 'Shift+F' }
    Write-Host "[OK] Mo 固定リテラル(F) ($hk) — click vi tri, roi F8 go text/gach chan" -ForegroundColor Green
    Start-Sleep -Milliseconds 250
    [System.Windows.Forms.SendKeys]::SendWait([string]$macro)
    Write-Host '[OK] Da gui menu macro.' -ForegroundColor Green
}

function Inject-FieldLengthFromClipboard {
    $info = Get-ClipboardFieldInfo
    if (-not $info) {
        Write-Host '[!] Clipboard khong co FORM_FIELD>>> — click dong Input Report.' -ForegroundColor Red
        [System.Media.SystemSounds]::Beep.Play()
        return
    }
    if ([string]::IsNullOrWhiteSpace($info.Length) -or $info.Length -eq 'EP') {
        Write-Host "[!] Length khong hop le: $($info.Length)" -ForegroundColor Red
        return
    }
    Write-Host "[OK] Go Length (桁数): $($info.Length) cho $($info.FieldId)" -ForegroundColor Green
    Start-Sleep -Milliseconds 200
    [FormInjector]::TypeText($info.Length, 40)
    Write-Host '[OK] Xong length.' -ForegroundColor Green
}

function Invoke-FormColorMacro {
    param([string]$ColorCode)
    $cfg = Get-ColorMacroConfig
    $code = if ([string]::IsNullOrWhiteSpace($ColorCode)) { 'DEFAULT' } else { $ColorCode.ToUpperInvariant() }
    $macros = $cfg.colorMacros
    $macro = $null
    if ($macros.PSObject.Properties.Name -contains $code) {
        $macro = $macros.$code
    }
    if (-not $macro -and ($macros.PSObject.Properties.Name -contains 'DEFAULT')) {
        $macro = $macros.DEFAULT
    }
    if (-not $macro) {
        Write-Host "[!] Khong co macro cho mau: $code" -ForegroundColor Red
        return
    }
    Write-Host "[OK] Macro mau $code : $macro" -ForegroundColor Green
    Start-Sleep -Milliseconds 250
    [System.Windows.Forms.SendKeys]::SendWait($macro)
}

function Inject-ColorFromClipboard {
    [FormInjector]::ColorClipboardPrefix = $ColorClipboardPrefix
    $color = [FormInjector]::GetClipboardColor()
    if ([string]::IsNullOrWhiteSpace($color)) {
        Write-Host '[!] Clipboard khong co FORM_COLOR>>> — Shift+click cot Mau trong launcher.' -ForegroundColor Red
        [System.Media.SystemSounds]::Beep.Play()
        return
    }
    Write-Host "[OK] Ap dung mau: $color (chon item trong FORM truoc)" -ForegroundColor Green
    Invoke-FormColorMacro -ColorCode $color
    Write-Host '[OK] Xong mau.' -ForegroundColor Green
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
    Write-Host 'ITEM (項目): Shift+N=数字 Shift+A=英数字 Shift+S=PIC S Shift+J=日本語 Shift+M=混在 Shift+F=固定リテラル'
    Write-Host '  click Input/Underline row -> Shift+... -> click vi tri -> F2 (Length) hoac F8 (text/-)'
    Write-Host ''
    Write-Host 'Shift+N/S=数字(N)  Shift+A=英数字(A)  Shift+J=日本語  Shift+M=混在  Shift+F=固定リテラル'
    Write-Host 'F2=桁数  F8=text  F7=mau'
    Write-Host 'Config: form-helper-config.json'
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
        $action = [FormInjector]::CheckHotkeyAction()
        if ($action -ne 0) {
            $now = [DateTime]::UtcNow
            if (($now - $lastFire).TotalMilliseconds -gt 800) {
                switch ($action) {
                    1 { [FormInjector]::InjectFromClipboard($IntervalMs) }
                    2 { Inject-ColorFromClipboard }
                    3 { Invoke-FormFieldPlacement -ExpectedType 'NumericInputOutput' -MacroKey 'NumericInputOutput' }
                    4 { Invoke-FormFieldPlacement -ExpectedType 'AlphaInputOutput' -MacroKey 'AlphaInputOutput' }
                    6 { Inject-FieldLengthFromClipboard }
                    7 { Invoke-FixedLiteralMenu }
                    8 { Invoke-FormFieldPlacement -ExpectedType 'Japanese' -MacroKey 'Japanese' }
                    9 { Invoke-FormFieldPlacement -ExpectedType 'Mixed' -MacroKey 'Mixed' }
                    10 { Invoke-FormFieldPlacement -ExpectedType 'NumericInputOutput' -MacroKey 'SignedNumeric' }
                }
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
