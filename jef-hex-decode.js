/**
 * Decode MFG fixed literals encoded as JEF hex (X...).
 * MFGL stores JEF/EBCDIC bytes as hex; pair-wise EUC-JP decode matches FACOM/KDSP output
 * for typical DBCS literals (verified on BUHI1, CP050).
 */
(function (root) {
  const EUC_JP = new TextDecoder('euc-jp', { fatal: false });

  /** Known JEF byte pairs that EUC-JP mis-decodes (FACOM-specific). */
  const JEF_PAIR_OVERRIDES = {
    '76FA': '№'
  };

  function hexToBytes(hex) {
    const clean = String(hex || '').replace(/\s+/g, '').toUpperCase();
    if (!clean || clean.length % 2 !== 0) return [];
    const bytes = new Uint8Array(clean.length / 2);
    for (let i = 0; i < clean.length; i += 2) {
      bytes[i / 2] = parseInt(clean.slice(i, i + 2), 16);
    }
    return bytes;
  }

  function isDbcsLead(byte) {
    return byte === 0x40 || (byte >= 0x41 && byte <= 0xfe);
  }

  function decodePair(bytes, offset) {
    return EUC_JP.decode(bytes.subarray(offset, offset + 2));
  }

  function decodeSingle(byte) {
    if (byte === 0x40) return ' ';
    return EUC_JP.decode(new Uint8Array([byte]));
  }

  function sanitizeLiteralText(text) {
    return String(text || '')
      .replace(/\uFFFD/g, '')
      .replace(/\s+/g, ' ')
      .trim();
  }

  /**
   * @param {string} hex - hex digits only (no X prefix)
   * @returns {{ text: string, status: string, unknown: number }}
   */
  function decodeJefHex(hex) {
    const bytes = hexToBytes(hex);
    if (!bytes.length) {
      return { text: '', status: 'empty', unknown: 0 };
    }

    let out = '';
    let unknown = 0;
    let i = 0;

    while (i < bytes.length) {
      const b = bytes[i];

      if (b === 0x28 || b === 0x29) {
        i += 1;
        continue;
      }

      if (b === 0x40 && i + 1 < bytes.length && bytes[i + 1] === 0x40) {
        out += ' ';
        i += 2;
        continue;
      }

      if (i + 1 < bytes.length && isDbcsLead(b)) {
        const key = bytes[i].toString(16).padStart(2, '0').toUpperCase() +
          bytes[i + 1].toString(16).padStart(2, '0').toUpperCase();
        if (JEF_PAIR_OVERRIDES[key]) {
          out += JEF_PAIR_OVERRIDES[key];
          i += 2;
          continue;
        }
        const ch = decodePair(bytes, i);
        if (ch && !ch.includes('\uFFFD')) {
          out += ch;
          i += 2;
          continue;
        }
        unknown += 1;
        out += '?';
        i += 2;
        continue;
      }

      const ch = decodeSingle(b);
      if (ch && !ch.includes('\uFFFD')) {
        out += ch;
        i += 1;
        continue;
      }

      unknown += 1;
      out += '?';
      i += 1;
    }

    const text = normalizeJefText(sanitizeLiteralText(out));
    let status = 'jef-eucjp';
    if (!text) status = unknown > 0 ? 'jef-failed' : 'empty';
    else if (unknown > 0) status = 'jef-partial';

    return { text, status, unknown };
  }

  function normalizeJefText(text) {
    return String(text || '')
      .replace(/出力Ｂ[vｖ]・?$/g, '出力Ｂ№')
      .replace(/[vｖ]・$/g, '№');
  }

  function extractHexFromAttr(attrRaw) {
    const text = String(attrRaw || '').replace(/\s+/g, '');
    let hex = '';
    const lead = text.match(/X([0-9A-Fa-f]+)/i);
    if (lead) {
      hex = lead[1];
    }
    const cont = text.match(/-([0-9A-Fa-f]+)/gi) || [];
    for (const piece of cont) {
      hex += piece.slice(1);
    }
    return hex.toUpperCase();
  }

  root.JefHexDecode = {
    decodeJefHex,
    hexToBytes,
    extractHexFromAttr,
    sanitizeLiteralText,
    normalizeJefText
  };
})(typeof window !== 'undefined' ? window : globalThis);
