#!/usr/bin/env python3
"""
FORM Romaji Typer — companion for mfg-to-smd-launcher.html

Loads Japanese/Romaji report CSV and types romaji into the active window
(Fujitsu FORM / NetCOBOL FORM) via Windows SendInput.

Modes:
  python form-romaji-typer.py              GUI: click a row → countdown → type
  python form-romaji-typer.py --watch      Watch clipboard (FORM_ROMaji>>> prefix)
  python form-romaji-typer.py --click-form Calibrated click-in-FORM → type row romaji
"""

from __future__ import annotations

import argparse
import csv
import json
import re
import sys
import threading
import time
import tkinter as tk
from dataclasses import dataclass
from pathlib import Path
from tkinter import filedialog, messagebox, ttk

if sys.platform != "win32":
    raise SystemExit("This tool only runs on Windows.")

import ctypes
from ctypes import wintypes

user32 = ctypes.windll.user32
kernel32 = ctypes.windll.kernel32

CLIPBOARD_PREFIX = "FORM_ROMaji>>>"
CONFIG_NAME = "form-romaji-typer-config.json"
SCRIPT_DIR = Path(__file__).resolve().parent

# Virtual-key codes for SendInput
VK = {
    "backspace": 0x08,
    "tab": 0x09,
    "enter": 0x0D,
    "escape": 0x1B,
    "space": 0x20,
}


@dataclass
class RomajiEntry:
    row: int
    col: int
    japanese: str
    reading: str
    romaji: str

    @property
    def key(self) -> tuple[int, int]:
        return (self.row, self.col)


def send_ascii(text: str, interval: float = 0.012) -> None:
    """Type ASCII romaji into the focused window."""
    if not text:
        return
    for ch in text:
        if ch == "\n":
            _tap_key(VK["enter"])
        elif ch == "\t":
            _tap_key(VK["tab"])
        else:
            _tap_char(ch)
        if interval:
            time.sleep(interval)


def _tap_key(vk: int) -> None:
    inp = INPUT(type=INPUT_KEYBOARD, ki=KEYBDINPUT(wVk=vk, wScan=0, dwFlags=0, time=0, dwExtraInfo=0))
    inp_up = INPUT(type=INPUT_KEYBOARD, ki=KEYBDINPUT(wVk=vk, wScan=0, dwFlags=KEYEVENTF_KEYUP, time=0, dwExtraInfo=0))
    user32.SendInput(1, ctypes.byref(inp), ctypes.sizeof(INPUT))
    user32.SendInput(1, ctypes.byref(inp_up), ctypes.sizeof(INPUT))


def _tap_char(ch: str) -> None:
    if len(ch) != 1:
        return
    packed = user32.VkKeyScanW(ord(ch))
    if packed == -1:
        code = ord(ch)
        inp = INPUT(
            type=INPUT_KEYBOARD,
            ki=KEYBDINPUT(wVk=0, wScan=code, dwFlags=KEYEVENTF_UNICODE, time=0, dwExtraInfo=0),
        )
        inp_up = INPUT(
            type=INPUT_KEYBOARD,
            ki=KEYBDINPUT(wVk=0, wScan=code, dwFlags=KEYEVENTF_UNICODE | KEYEVENTF_KEYUP, time=0, dwExtraInfo=0),
        )
        user32.SendInput(1, ctypes.byref(inp), ctypes.sizeof(INPUT))
        user32.SendInput(1, ctypes.byref(inp_up), ctypes.sizeof(INPUT))
        return

    vk = packed & 0xFF
    shift = (packed >> 8) & 0xFF
    if shift & 1:
        _tap_key(0x10)  # Shift
    _tap_key(vk)
    if shift & 1:
        _tap_key_up(0x10)


def _tap_key_up(vk: int) -> None:
    inp_up = INPUT(type=INPUT_KEYBOARD, ki=KEYBDINPUT(wVk=vk, wScan=0, dwFlags=KEYEVENTF_KEYUP, time=0, dwExtraInfo=0))
    user32.SendInput(1, ctypes.byref(inp_up), ctypes.sizeof(INPUT))


# SendInput structs
ULONG_PTR = ctypes.c_ulonglong if ctypes.sizeof(ctypes.c_void_p) == 8 else ctypes.c_ulong
KEYEVENTF_KEYUP = 0x0002
KEYEVENTF_UNICODE = 0x0004
INPUT_KEYBOARD = 1


class KEYBDINPUT(ctypes.Structure):
    _fields_ = [
        ("wVk", wintypes.WORD),
        ("wScan", wintypes.WORD),
        ("dwFlags", wintypes.DWORD),
        ("time", wintypes.DWORD),
        ("dwExtraInfo", ULONG_PTR),
    ]


class INPUT(ctypes.Structure):
    class _I(ctypes.Union):
        _fields_ = [("ki", KEYBDINPUT)]

    _anonymous_ = ("i",)
    _fields_ = [("type", wintypes.DWORD), ("i", _I)]


def get_clipboard_text() -> str:
    CF_UNICODETEXT = 13
    if not user32.OpenClipboard(0):
        return ""
    try:
        handle = user32.GetClipboardData(CF_UNICODETEXT)
        if not handle:
            return ""
        ptr = kernel32.GlobalLock(handle)
        if not ptr:
            return ""
        try:
            return ctypes.wstring_at(ptr)
        finally:
            kernel32.GlobalUnlock(handle)
    finally:
        user32.CloseClipboard()


def get_foreground_window_title() -> str:
    buf = ctypes.create_unicode_buffer(512)
    hwnd = user32.GetForegroundWindow()
    if not hwnd:
        return ""
    user32.GetWindowTextW(hwnd, buf, 512)
    return buf.value


def load_csv(path: Path) -> list[RomajiEntry]:
    text = path.read_text(encoding="utf-8-sig")
    reader = csv.DictReader(text.splitlines())
    if not reader.fieldnames:
        raise ValueError("CSV has no header row")

    fields = {f.strip(): f for f in reader.fieldnames}
    row_key = _pick(fields, "Row", "row")
    col_key = _pick(fields, "Col", "col")
    jp_key = _pick(fields, "Chữ Nhật", "Literal", "Japanese", "日本語")
    reading_key = _pick(fields, "Cách đọc Hiragana/Katakana", "Reading", "Kana")
    romaji_key = _pick(fields, "Romaji / cách gõ", "Romaji", "Romaji")

    if not romaji_key:
        raise ValueError("CSV must have a Romaji column (e.g. 'Romaji / cách gõ')")

    entries: list[RomajiEntry] = []
    for raw in reader:
        romaji = (raw.get(romaji_key) or "").strip()
        if not romaji:
            continue
        try:
            row = int(raw.get(row_key) or 0)
            col = int(raw.get(col_key) or 0)
        except ValueError:
            continue
        entries.append(
            RomajiEntry(
                row=row,
                col=col,
                japanese=(raw.get(jp_key) or "").strip() if jp_key else "",
                reading=(raw.get(reading_key) or "").strip() if reading_key else "",
                romaji=romaji,
            )
        )
    entries.sort(key=lambda e: (e.row, e.col))
    return entries


def _pick(fields: dict[str, str], *names: str) -> str | None:
    for name in names:
        if name in fields:
            return fields[name]
    return None


def group_by_row(entries: list[RomajiEntry]) -> dict[int, list[RomajiEntry]]:
    grouped: dict[int, list[RomajiEntry]] = {}
    for e in entries:
        grouped.setdefault(e.row, []).append(e)
    return grouped


def load_config() -> dict:
    path = SCRIPT_DIR / CONFIG_NAME
    if path.exists():
        return json.loads(path.read_text(encoding="utf-8"))
    return {}


def save_config(data: dict) -> None:
    (SCRIPT_DIR / CONFIG_NAME).write_text(json.dumps(data, indent=2), encoding="utf-8")


def type_with_countdown(romaji: str, delay: float, status_cb=None) -> None:
    if status_cb:
        for left in range(int(delay), 0, -1):
            status_cb(f"Focus FORM — gõ sau {left}s…")
            time.sleep(1)
        status_cb("Đang gõ romaji…")
    else:
        time.sleep(delay)
    send_ascii(romaji)
    if status_cb:
        status_cb(f"Đã gõ: {romaji}")


def run_watch(entries: list[RomajiEntry], delay: float) -> None:
    known = {e.romaji for e in entries}
    last = ""
    print("Clipboard watch ON — click dòng trong mfg-to-smd-launcher.html (hoặc copy romaji).")
    print("Prefix:", CLIPBOARD_PREFIX)
    print("Ctrl+C to stop.")
    while True:
        try:
            clip = get_clipboard_text()
        except Exception:
            clip = ""
        if clip and clip != last:
            payload = clip
            if clip.startswith(CLIPBOARD_PREFIX):
                payload = clip[len(CLIPBOARD_PREFIX) :]
            payload = payload.strip()
            if payload and (payload in known or clip.startswith(CLIPBOARD_PREFIX)):
                print(f"Detected → typing in {delay}s: {payload}")
                time.sleep(delay)
                send_ascii(payload)
                print("Done.")
            last = clip
        time.sleep(0.25)


def run_click_form(entries: list[RomajiEntry], delay: float) -> None:
    try:
        from pynput import mouse
    except ImportError:
        raise SystemExit("Install pynput for --click-form: pip install pynput")

    cfg = load_config()
    cal = cfg.get("form_calibration") or {}
    row1_y = cal.get("row1_y")
    row_height = cal.get("row_height")
    form_title = cal.get("window_title", "FORM")

    if not row1_y or not row_height:
        print("Chưa calibrate. Chạy: python form-romaji-typer.py --calibrate")
        raise SystemExit(1)

    by_row = group_by_row(entries)

    def on_click(x, y, button, pressed):
        if not pressed or button != mouse.Button.left:
            return
        title = get_foreground_window_title()
        if form_title.lower() not in title.lower():
            return
        row = int((y - row1_y) / row_height) + 1
        if row < 1:
            return
        row_entries = by_row.get(row, [])
        if not row_entries:
            print(f"Row {row}: không có romaji trong CSV")
            return
        # Type each field on the row; Tab between fields (common FORM workflow)
        parts = [e.romaji for e in row_entries]
        payload = "\t".join(parts)
        print(f"FORM row {row} → {payload}")
        time.sleep(delay)
        send_ascii(payload)

    print(f"Click-in-FORM mode ON (title contains '{form_title}'). Ctrl+C to stop.")
    with mouse.Listener(on_click=on_click) as listener:
        listener.join()


def run_calibrate() -> None:
    try:
        from pynput import mouse
    except ImportError:
        raise SystemExit("Install pynput: pip install pynput")

    clicks: list[tuple[float, float]] = []
    print("Calibration: click Row 1 trong FORM, rồi Row 2. Nhấn Esc để hủy.")

    def on_click(x, y, button, pressed):
        if pressed and button == mouse.Button.left:
            clicks.append((x, y))
            print(f"  Point {len(clicks)}: y={y:.0f}")
            if len(clicks) >= 2:
                return False

    with mouse.Listener(on_click=on_click) as listener:
        listener.join()

    if len(clicks) < 2:
        print("Cancelled.")
        return

    row1_y = clicks[0][1]
    row_height = clicks[1][1] - clicks[0][1]
    if row_height <= 0:
        print("Row 2 phải thấp hơn Row 1.")
        return

    cfg = load_config()
    cfg["form_calibration"] = {
        "row1_y": row1_y,
        "row_height": row_height,
        "window_title": "FORM",
    }
    save_config(cfg)
    print(f"Saved: row1_y={row1_y:.1f}, row_height={row_height:.1f}")


class TyperApp:
    def __init__(self, entries: list[RomajiEntry]) -> None:
        self.entries = entries
        self.delay = 2.0
        self.root = tk.Tk()
        self.root.title("FORM Romaji Typer")
        self.root.geometry("920x560")
        self.root.minsize(640, 400)

        top = ttk.Frame(self.root, padding=8)
        top.pack(fill=tk.X)
        ttk.Label(
            top,
            text="Click dòng → focus cửa sổ FORM → tự gõ romaji (bật IME tiếng Nhật trước).",
            wraplength=860,
        ).pack(anchor=tk.W)
        ttk.Button(top, text="Mở CSV khác…", command=self.open_csv).pack(anchor=tk.W, pady=(6, 0))

        ctrl = ttk.Frame(self.root, padding=(8, 0))
        ctrl.pack(fill=tk.X)
        ttk.Label(ctrl, text="Delay (giây):").pack(side=tk.LEFT)
        self.delay_var = tk.StringVar(value="2.0")
        ttk.Entry(ctrl, textvariable=self.delay_var, width=6).pack(side=tk.LEFT, padx=(4, 12))
        self.status_var = tk.StringVar(value="Sẵn sàng.")
        ttk.Label(ctrl, textvariable=self.status_var).pack(side=tk.LEFT)

        cols = ("row", "col", "jp", "reading", "romaji")
        tree_frame = ttk.Frame(self.root, padding=8)
        tree_frame.pack(fill=tk.BOTH, expand=True)
        self.tree = ttk.Treeview(tree_frame, columns=cols, show="headings", selectmode="browse")
        for cid, title, width in [
            ("row", "Row", 50),
            ("col", "Col", 50),
            ("jp", "Chữ Nhật", 180),
            ("reading", "Kana", 220),
            ("romaji", "Romaji / cách gõ", 280),
        ]:
            self.tree.heading(cid, text=title)
            self.tree.column(cid, width=width, anchor=tk.W)
        scroll = ttk.Scrollbar(tree_frame, orient=tk.VERTICAL, command=self.tree.yview)
        self.tree.configure(yscrollcommand=scroll.set)
        self.tree.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)
        scroll.pack(side=tk.RIGHT, fill=tk.Y)
        self.tree.bind("<Double-1>", self.on_double_click)
        self.tree.bind("<Return>", self.on_double_click)

        btn_row = ttk.Frame(self.root, padding=8)
        btn_row.pack(fill=tk.X)
        ttk.Button(btn_row, text="Gõ romaji dòng đã chọn", command=self.type_selected).pack(side=tk.LEFT)
        ttk.Button(btn_row, text="Gõ cả hàng (Tab giữa các ô)", command=self.type_row).pack(side=tk.LEFT, padx=8)

        self.fill_tree()

    def fill_tree(self) -> None:
        for item in self.tree.get_children():
            self.tree.delete(item)
        for i, e in enumerate(self.entries):
            self.tree.insert("", tk.END, iid=str(i), values=(e.row, e.col, e.japanese, e.reading, e.romaji))

    def open_csv(self) -> None:
        path = filedialog.askopenfilename(
            title="Chọn Japanese report CSV",
            filetypes=[("CSV", "*.csv"), ("All", "*.*")],
            initialdir=str(SCRIPT_DIR),
        )
        if not path:
            return
        try:
            self.entries = load_csv(Path(path))
            self.fill_tree()
            self.status_var.set(f"Đã load {len(self.entries)} dòng từ {Path(path).name}")
        except Exception as exc:
            messagebox.showerror("Lỗi CSV", str(exc))

    def _delay(self) -> float:
        try:
            return max(0.5, float(self.delay_var.get()))
        except ValueError:
            return 2.0

    def on_double_click(self, _event=None) -> None:
        self.type_selected()

    def type_selected(self) -> None:
        sel = self.tree.selection()
        if not sel:
            return
        e = self.entries[int(sel[0])]
        self._type_async(e.romaji)

    def type_row(self) -> None:
        sel = self.tree.selection()
        if not sel:
            return
        e = self.entries[int(sel[0])]
        same_row = [x.romaji for x in self.entries if x.row == e.row]
        self._type_async("\t".join(same_row))

    def _type_async(self, romaji: str) -> None:
        delay = self._delay()

        def worker() -> None:
            type_with_countdown(romaji, delay, self.status_var.set)

        threading.Thread(target=worker, daemon=True).start()


def main() -> None:
    parser = argparse.ArgumentParser(description="Type romaji into FORM from MFG report CSV")
    parser.add_argument("csv", nargs="?", help="Japanese report .csv from mfg-to-smd-launcher")
    parser.add_argument("--watch", action="store_true", help="Watch clipboard for FORM_ROMaji>>> prefix")
    parser.add_argument("--click-form", action="store_true", help="Type romaji when clicking a row inside FORM")
    parser.add_argument("--calibrate", action="store_true", help="Calibrate FORM row Y positions for --click-form")
    parser.add_argument("--delay", type=float, default=2.0, help="Seconds before typing (default 2)")
    args = parser.parse_args()

    if args.calibrate:
        run_calibrate()
        return

    csv_path = Path(args.csv) if args.csv else None
    entries: list[RomajiEntry] = []

    if csv_path:
        if not csv_path.exists():
            raise SystemExit(f"File not found: {csv_path}")
        entries = load_csv(csv_path)
    elif args.watch or args.click_form:
        raise SystemExit("CSV path required for --watch or --click-form")

    if args.watch:
        if not entries:
            raise SystemExit("CSV has no romaji rows")
        run_watch(entries, args.delay)
        return

    if args.click_form:
        if not entries:
            raise SystemExit("CSV has no romaji rows")
        run_click_form(entries, args.delay)
        return

    app = TyperApp(entries)
    if not entries:
        app.status_var.set("Mở file japanese_text_report.csv (Download từ launcher) hoặc kéo CSV vào đây.")
    app.root.mainloop()


if __name__ == "__main__":
    main()
