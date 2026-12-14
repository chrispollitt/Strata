// Build the printable enterphone directory inset (the paper sheet by the door) from Contacts & Roles.xlsx.
// Usage: node inset.mjs [--xlsx file] [--out file.pdf]
// Replaces the manual "VR180 Enterphone Directory Inset Only.xlsx" (a Power Query plus a Print sheet): the same entries, sorted
// the same way, in the same layout and size, as a PDF to print at 100% on Letter and cut out along the borders.
// (The e-ink panel image from directory.mjs is a different size and layout; only the data is shared, see entries.mjs.)
import { PDFDocument, StandardFonts, rgb } from "pdf-lib";
import { writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { parseArgs } from "node:util";
import { defaultXlsx, loadEntries, shorten } from "./entries.mjs";

const die = (msg) => { console.error(`inset.mjs: ${msg}`); process.exit(1); };

const { values: o } = parseArgs({
  options: {
    xlsx: { type: "string", default: defaultXlsx },
    out: { type: "string" },
  },
});
const out = o.out ?? join(dirname(o.xlsx), "VR180 Enterphone Directory Inset.pdf");

let rows;
try {
  rows = await loadEntries(o.xlsx);
} catch (e) {
  die(e.message);
}

// Geometry of the old Print sheet, in points (Excel column widths 11.14, 13.43, 6, 2, 10, 17.14, 5.86 characters = 83, 99, 47, 19, 75,
// 125, 46 pixels at 96 dpi; rows 18 pt; Arial 14; Letter portrait with Excel's default margins 0.7 in left, 0.75 in top).
const PX = 0.75;
const LEFT = [83, 99, 47].map((p) => p * PX);      // name 1, name 2, buzz
const GAP = 19 * PX;
const RIGHT = [75, 125, 46].map((p) => p * PX);
const ROW = 18, FONT = 14, MIN_FONT = 8, PAD = 3;
const PAGE_W = 612, PAGE_H = 792, X0 = 0.7 * 72, Y0 = 0.75 * 72;
const LINE = rgb(0.651, 0.651, 0.651);              // Excel's light grey cell border
const LINE_DARK = rgb(0.5, 0.5, 0.5);               // the darker right edge of the left buzz cell

const per = Math.ceil(rows.length / 2);
if (per > 21) console.warn(`warning: ${rows.length} entries need ${per} rows; the old inset held 21 (42 entries), so this one is taller`);

const pdf = await PDFDocument.create();
pdf.setTitle("VR180 Enterphone Directory");
const font = await pdf.embedFont(StandardFonts.Helvetica);      // Arial's metric twin
const page = pdf.addPage([PAGE_W, PAGE_H]);

// Standard PDF fonts hold Latin-1 only: keep accents where possible, strip them otherwise, "?" as the last resort.
const PLAIN = { "Ł": "L", "ł": "l", "Đ": "D", "đ": "d", "Ħ": "H", "ħ": "h", "ı": "i" };   // letters with no accent to strip
const printable = (s) => [...s.normalize("NFC")].map((ch) => {
  try { font.encodeText(ch); return ch; } catch {}
  const base = PLAIN[ch] ?? ch.normalize("NFD")[0];
  try { font.encodeText(base); return base; } catch { return "?"; }
}).join("");

const line = (x1, y1, x2, y2, color = LINE) => page.drawLine({ start: { x: x1, y: y1 }, end: { x: x2, y: y2 }, thickness: 0.5, color });
function box(x, top, w, rightColor = LINE) {
  const b = top - ROW;
  line(x, top, x + w, top);                          // top
  line(x, b, x + w, b);                              // bottom
  line(x, top, x, b);                                // left
  line(x + w, top, x + w, b, rightColor);            // right
}

const textW = (text, size) => font.widthOfTextAtSize(printable(text), size);
function put(text, x, top, w, align = "left", size = FONT) {
  if (textW(text, size) > w - 2 * PAD) {            // too long at full size: "Last, First" becomes "Last, F." before anything shrinks
    const short = shorten(text);
    if (short !== text && textW(short, size) <= w - 2 * PAD) { console.warn(`note: "${text}" printed as "${short}"`); text = short; }
  }
  const s = printable(text);
  if (!s) return;
  let shown = s;
  while (size > MIN_FONT && font.widthOfTextAtSize(shown, size) > w - 2 * PAD) size -= 0.5;
  if (font.widthOfTextAtSize(shown, size) > w - 2 * PAD) {
    // still too wide at the smallest size: cut it with an ellipsis rather than print over the next cell
    while (shown.length > 1 && font.widthOfTextAtSize(shown + "…", size) > w - 2 * PAD) shown = shown.slice(0, -1);
    shown += "…";
    console.warn(`warning: "${text}" does not fit its cell even at ${size} pt: printed as "${shown}"`);
  }
  const tw = font.widthOfTextAtSize(shown, size);
  page.drawText(shown, { x: align === "right" ? x + w - PAD - tw : x + PAD, y: top - ROW + 4, size, font, color: rgb(0, 0, 0) });
}

function drawHalf(list, x, [w1, w2, w3], dark) {
  list.forEach((r, i) => {
    const top = PAGE_H - (Y0 + i * ROW);
    if (r.name2) {                                   // two names: a cell each, the split follows the text (long names get room)
      const total = w1 + w2;
      let n1 = r.name1, n2 = r.name2;
      const tooLong = () => textW(n1, FONT) + textW(n2, FONT) + 4 * PAD > total;
      for (const which of textW(n1, FONT) >= textW(n2, FONT) ? [1, 2] : [2, 1]) {   // "Last, First" -> "Last, F.", longest first
        if (!tooLong()) break;
        const was = which === 1 ? n1 : n2, short = shorten(was);
        if (short === was) continue;
        console.warn(`note: "${was}" printed as "${short}"`);
        if (which === 1) n1 = short; else n2 = short;
      }
      let size = FONT;
      while (size > MIN_FONT && textW(n1, size) + textW(n2, size) + 4 * PAD > total) size -= 0.5;
      const t1 = textW(n1, size), t2 = textW(n2, size), spare = total - t1 - t2 - 4 * PAD;
      const c1 = spare >= 0 ? t1 + 2 * PAD + spare / 2 : total * t1 / (t1 + t2);     // too long even when small: share the room by length
      box(x, top, c1); box(x + c1, top, total - c1);
      put(n1, x, top, c1, "left", size); put(n2, x + c1, top, total - c1, "left", size);
    } else {                                         // one name: one cell across both
      box(x, top, w1 + w2);
      put(r.name1, x, top, w1 + w2);                 // a long name shrinks only if it would not fit across both
    }
    box(x + w1 + w2, top, w3, dark ? LINE_DARK : LINE);
    put(String(r.buzz), x + w1 + w2, top, w3, "right");
  });
}
drawHalf(rows.slice(0, per), X0, LEFT, true);
drawHalf(rows.slice(per), X0 + LEFT.reduce((a, b) => a + b) + GAP, RIGHT, false);

writeFileSync(out, await pdf.save());
console.log(`${rows.length} entries, ${per} rows -> ${out}`);
