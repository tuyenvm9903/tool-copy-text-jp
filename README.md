# tool-copy-text-jp

Công cụ copy và gõ chữ Nhật (Kanji) vào Fujitsu FORM / NetCOBOL FORM từ file MFG.

**Clone:** `git clone https://github.com/tuyenvm9903/tool-copy-text-jp.git`

**Yêu cầu:** Windows 10/11, PowerShell 5.1+ (có sẵn), trình duyệt (Chrome/Edge). Không cần Python hay npm.

## Quick start

### 1. Mở launcher phân tích MFG

Double-click **`start-launcher.bat`** hoặc mở `mfg-to-smd-launcher.html` bằng browser.

- Kéo thả file `.MFG` vào trang
- Xem preview FORM, bảng Row/Col/日本語/Romaji
- **Click dòng** → copy text (Kanji) | **Shift+click cột Màu** → copy mã màu
- **Input Report** → click dòng → copy Row/Col/Length/PIC (vẽ item trong FORM)

### 2. Gõ Kanji vào FORM (FORM không hỗ trợ Ctrl+V)

| Bước | Việc làm |
|------|----------|
| ① | Launcher → click dòng chữ Nhật (copy **trước**) |
| ② | Double-click `form-jp-inject-watch.bat` |
| ③ | FORM → menu **項目(I)** → **固定リテラル** → click đúng Row/Col |
| ④ | Nhấn **F8** (hoặc F6 / Ctrl+Alt+J) để gõ text |

Cửa sổ bat phải hiện `Clipboard: ...` (chữ Nhật). Nếu `Clipboard TRONG` → làm lại bước ①.

Log: `%TEMP%\form-jp-inject.log`

### 3. Đổi màu text (cùng bat, phím F7)

| Bước | Việc làm |
|------|----------|
| ① | Launcher → **Shift+click** ô cột **Màu** (H/R/W/C/Y/M/B) |
| ② | FORM → chọn item **固定リテラル** cần đổi màu |
| ③ | Nhấn **F7** (hoặc Ctrl+Alt+K) |

Macro menu FORM nằm trong `form-helper-config.json` (mặc định `%ti` = Alt+I → menu 形式). Nếu menu FORM khác phiên bản, sửa file này.

### Phím tắt

| Phím | Loại field | Ghi chú |
|------|------------|---------|
| **Shift+N** | 数字(N) — PIC 9 | Input Report → click vị trí → **F2** |
| **Shift+S** | 数字(N) — PIC S |同上 |
| **Shift+A** | 英数字(A) — PIC X |同上 |
| **Shift+J** | 日本語(J) |同上 |
| **Shift+M** | 混在(M) |同上 |
| **Shift+F** | 固定リテラル(F) | Text / gạch chân → **F8** |
| **F8** | Gõ text | Sau Shift+F + click vị trí |
| **F7** | Màu | Shift+click cột Màu |
| **F2** | 桁数 (Length) | Sau Shift+N/A/S + click vị trí |
| F9 | — | **Không dùng** — FORM gán PF9 = CAN |

Macro menu FORM: `form-helper-config.json` → `fieldTypeMacros`

## Files

| File | Mô tả |
|------|--------|
| `mfg-to-smd-launcher.html` | Launcher chính — parse MFG, preview, bảng Japanese |
| `jef-hex-decode.js` | Decode JEF hex → tiếng Nhật |
| `form-jp-inject-watch.bat` | Chạy injector (double-click) |
| `form-romaji-typer.ps1` | Script PowerShell — F8 gõ text, F7 đổi màu |
| `form-helper-config.json` | Macro SendKeys cho từng mã màu (H/R/W/…) |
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
