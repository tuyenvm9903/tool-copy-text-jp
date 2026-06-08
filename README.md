# tool-copy-text-jp

Công cụ copy và gõ chữ Nhật (Kanji) vào Fujitsu FORM / NetCOBOL FORM từ file MFG.

**Clone:** `git clone https://github.com/tuyenvm9903/tool-copy-text-jp.git`

**Yêu cầu:** Windows 10/11, PowerShell 5.1+ (có sẵn), trình duyệt (Chrome/Edge). Không cần Python hay npm.

## Quick start

### 1. Mở launcher phân tích MFG

Double-click **`start-launcher.bat`** hoặc mở `mfg-to-smd-launcher.html` bằng browser.

- Kéo thả file `.MFG` vào trang
- Xem preview FORM, bảng Row/Col/日本語/Romaji
- **Click dòng chữ Nhật** → copy Kanji vào clipboard

### 2. Gõ Kanji vào FORM (FORM không hỗ trợ Ctrl+V)

| Bước | Việc làm |
|------|----------|
| ① | Launcher → click dòng chữ Nhật (copy **trước**) |
| ② | Double-click `form-jp-inject-watch.bat` |
| ③ | FORM → menu **項目(I)** → **固定リテラル** → click đúng Row/Col |
| ④ | Nhấn **F6**, **F8**, hoặc **Ctrl+Alt+J** |

Cửa sổ bat phải hiện `Clipboard: ...` (chữ Nhật). Nếu `Clipboard TRONG` → làm lại bước ①.

Log: `%TEMP%\form-jp-inject.log`

### Phím tắt

| Phím | Ghi chú |
|------|---------|
| F6 / F8 | Gõ Kanji từ clipboard |
| Ctrl+Alt+J | Dự phòng |
| F9 | **Không dùng** — FORM gán PF9 = CAN |

## Files

| File | Mô tả |
|------|--------|
| `mfg-to-smd-launcher.html` | Launcher chính — parse MFG, preview, bảng Japanese |
| `jef-hex-decode.js` | Decode JEF hex → tiếng Nhật |
| `form-jp-inject-watch.bat` | Chạy injector (double-click) |
| `form-romaji-typer.ps1` | Script PowerShell gõ Kanji vào FORM |
| `start-launcher.bat` | Mở launcher trong browser |

## Chạy từ terminal (tùy chọn)

```bat
form-jp-inject-watch.bat
```

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "form-romaji-typer.ps1" -Hotkey
```

## Lưu ý FORM

- FORM là app legacy — **không paste** bằng Ctrl+V hay double-click
- Phải bật **固定リテラル** trước khi gõ text
- PF17 (COPY/複写) chỉ copy **trong** FORM, không lấy text từ clipboard Windows
