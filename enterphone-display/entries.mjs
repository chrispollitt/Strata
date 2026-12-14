// The enterphone entries from Contacts & Roles.xlsx, shared by directory.mjs (e-ink PNG) and inset.mjs (printable PDF).
// As in the old spreadsheet query: sheet "All Units", split "Enterphone_Display" on "/", keep the rows that have a Buzzer code
// (rather than dropping the last two), sort by the first name ignoring case.
import ExcelJS from "exceljs";
import { homedir } from "node:os";
import { join } from "node:path";

export const SHEET = "All Units";
export const defaultXlsx = join(homedir(), "OneDrive/!Shared/Strata/docs/Contacts & Roles.xlsx");

// A cell's text: plain values, formula results, rich text and hyperlinks all come back as text (never "[object Object]").
const text = (v) => {
  if (v == null) return "";
  if (typeof v !== "object") return String(v);
  if (v.result !== undefined) return text(v.result);
  if (Array.isArray(v.richText)) return v.richText.map((t) => t.text).join("");
  if (v.text !== undefined) return text(v.text);
  if (v.error) return "";
  return String(v);
};

// Returns [{ name1, name2, buzz, suite }]. Throws an Error with a one-line message if the workbook is not as expected.
export async function loadEntries(xlsx) {
  const wb = new ExcelJS.Workbook();
  try {
    await wb.xlsx.readFile(xlsx);
  } catch (e) {
    throw new Error(`cannot read ${xlsx}: ${e.message}`);
  }
  const ws = wb.getWorksheet(SHEET);
  if (!ws) throw new Error(`no sheet "${SHEET}" in ${xlsx} (sheets: ${wb.worksheets.map((s) => s.name).join(", ")})`);

  const head = {};
  ws.getRow(1).eachCell((c, i) => (head[text(c.value).trim()] = i));
  const missing = ["Suite", "Enterphone_Display", "Buzzer"].filter((n) => !head[n]);
  if (missing.length) {
    throw new Error(`sheet "${SHEET}" has no column ${missing.join(", ")} (columns found: ${Object.keys(head).join(", ")})`);
  }
  const cell = (row, name) => text(row.getCell(head[name]).value).trim();

  const rows = [];
  ws.eachRow((row, n) => {
    if (n === 1) return;
    const buzz = Number(cell(row, "Buzzer"));
    if (!Number.isInteger(buzz) || buzz <= 0) return;
    const parts = cell(row, "Enterphone_Display").split("/").map((s) => s.trim());
    const [name1 = "", name2 = ""] = parts;
    const suite = Number(cell(row, "Suite"));
    if (parts.length > 2) console.warn(`warning: suite ${suite} has ${parts.length} names; only "${name1}" and "${name2}" are shown`);
    rows.push({ name1, name2, buzz, suite });
  });
  if (!rows.length) throw new Error(`no rows with a Buzzer code in sheet "${SHEET}"`);
  rows.sort((a, b) => a.name1.localeCompare(b.name1, "en", { sensitivity: "base" }));
  for (const r of rows) {
    if (!r.name1 || r.name1 === "?") console.warn(`warning: suite ${r.suite} has no enterphone name`);
    for (const n of [r.name1, r.name2]) {
      if (n && n !== "?" && !conforms(n)) console.warn(`warning: suite ${r.suite}: "${n}" does not follow the naming convention (Last, First | Last, F. | Last | L., F.)`);
    }
  }
  return rows;
}

// The convention for Enterphone_Display names: "Last, First", "Last, F.", "Last", or initials only ("L., F.").
const LAST = "\\p{Lu}[\\p{L}'’ -]*";
const FORMS = [
  new RegExp(`^${LAST}$`, "u"),                          // Last
  new RegExp(`^${LAST}, \\p{Lu}[\\p{L}'’-]+$`, "u"),     // Last, First
  new RegExp(`^${LAST}, \\p{Lu}\\.$`, "u"),              // Last, F.
  new RegExp(`^\\p{Lu}\\., \\p{Lu}\\.$`, "u"),           // L., F.
];
export const conforms = (name) => FORMS.some((re) => re.test(name));

// Shorter form of a name that is too long to print: "Last, First" becomes "Last, F." (anything else is returned as it is).
export const shorten = (name) => name.replace(/^(.+, )(\p{Lu})[\p{L}'’-]{2,}$/u, "$1$2.");
