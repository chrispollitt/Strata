// enterphone-display/entries.mjs: reading the sheet, sorting, warnings, errors, the naming convention.
import test from "node:test";
import assert from "node:assert/strict";
import { join } from "node:path";
import { loadEntries, conforms, shorten } from "../../enterphone-display/entries.mjs";
import { HEADER, makeWorkbook, rmDir, sample, tmpDir } from "./helpers.mjs";

const dir = tmpDir();
test.after(() => rmDir(dir));

// run fn with console.warn collected
async function warnings(fn) {
  const seen = [];
  const orig = console.warn;
  console.warn = (m) => seen.push(String(m));
  try { return [await fn(), seen]; } finally { console.warn = orig; }
}

test("keeps rows with a Buzzer, splits names on '/', sorts by the first name ignoring case", async () => {
  const f = await makeWorkbook(join(dir, "a.xlsx"), sample);
  const [rows] = await warnings(() => loadEntries(f));
  // "?" sorts first, then "adams, Ann" (case ignored), "Smith, Bob", "Zed"
  assert.deepEqual(rows.map((r) => r.suite), [104, 103, 101, 102]);
});

test("names and buzz codes come through as written", async () => {
  const f = await makeWorkbook(join(dir, "b.xlsx"), sample);
  const [rows] = await warnings(() => loadEntries(f));
  const byName = Object.fromEntries(rows.map((r) => [r.suite, r]));
  assert.equal(byName[102].name1, "Zed");
  assert.equal(byName[102].name2, "Adams, C.");
  assert.equal(byName[102].buzz, 556);
  assert.equal(rows.length, 4, "the row without a Buzzer is left out");
  assert.ok(!rows.some((r) => r.suite === 105));
});

test("warns about a suite with no name, and about names off the convention", async () => {
  const f = await makeWorkbook(join(dir, "c.xlsx"), sample);
  const [, w] = await warnings(() => loadEntries(f));
  assert.ok(w.some((m) => /suite 104 has no enterphone name/.test(m)), w.join("\n"));
  assert.ok(w.some((m) => /suite 103: "adams, Ann" does not follow the naming convention/.test(m)), w.join("\n"));
  assert.ok(!w.some((m) => /suite 101/.test(m)), "a conforming name draws no warning");
});

test("warns when a suite has more than two names", async () => {
  const f = await makeWorkbook(join(dir, "d.xlsx"), [[201, "", "", "Aa / Bb / Cc", 600, "", "", ""]]);
  const [rows, w] = await warnings(() => loadEntries(f));
  assert.equal(rows[0].name2, "Bb");
  assert.ok(w.some((m) => /3 names/.test(m)), w.join("\n"));
});

test("reads formula, rich text and hyperlink cells as text", async () => {
  const f = join(dir, "e.xlsx");
  const { createRequire } = await import("node:module");
  const ExcelJS = createRequire(new URL("../../enterphone-display/", import.meta.url))("exceljs");
  const wb = new ExcelJS.Workbook();
  const ws = wb.addWorksheet("All Units");
  ws.addRow(HEADER);
  ws.addRow([301, "", "", { formula: '"Berg"&", Cy"', result: "Berg, Cy" }, 700]);
  ws.addRow([302, "", "", { richText: [{ text: "Dahl, " }, { text: "Ed" }] }, 701]);
  ws.addRow([303, "", "", { text: "Fox, Al", hyperlink: "https://example.com" }, 702]);
  await wb.xlsx.writeFile(f);
  const [rows] = await warnings(() => loadEntries(f));
  assert.deepEqual(rows.map((r) => r.name1), ["Berg, Cy", "Dahl, Ed", "Fox, Al"]);
});

test("a missing file, sheet or column is a one-line error that says what was found", async () => {
  await assert.rejects(loadEntries(join(dir, "nope.xlsx")), /cannot read .*nope\.xlsx/);

  const noSheet = await makeWorkbook(join(dir, "f.xlsx"), sample, { sheet: "Other" });
  await assert.rejects(loadEntries(noSheet), /no sheet "All Units".*sheets: Other/);

  const oldHeader = ["Owner List", "Suite", "Enterphone Name", "Buzz"];       // the names before the rename
  const noCol = await makeWorkbook(join(dir, "g.xlsx"), [], { header: oldHeader });
  await assert.rejects(loadEntries(noCol), /no column Enterphone_Display, Buzzer.*columns found: Owner List, Suite, Enterphone Name, Buzz/);

  const noRows = await makeWorkbook(join(dir, "h.xlsx"), [[101, "", "", "Aa", "", "", "", ""]]);
  await assert.rejects(loadEntries(noRows), /no rows with a Buzzer code/);
});

test("the naming convention: Last, First | Last, F. | Last | L., F.", () => {
  for (const ok of ["Smith", "Smith, Bob", "Smith, B.", "B., S.", "O'Brien, Pat", "Côté, Éric", "Van Dyke, Al", "Smith-Jones, Kim"]) {
    assert.ok(conforms(ok), `${ok} should conform`);
  }
  for (const bad of ["", "smith", "smith, bob", "Smith,Bob", "B. S.", "Smith, bob", "Smith, B", "Smith, Bob, Jr"]) {
    assert.ok(!conforms(bad), `${JSON.stringify(bad)} should not conform`);
  }
});

test("shorten: 'Last, First' becomes 'Last, F.' and nothing else changes", () => {
  assert.equal(shorten("Constantinescu, Bartholomew"), "Constantinescu, B.");
  assert.equal(shorten("Côté, Éric"), "Côté, É.");
  for (const same of ["Smith", "Smith, B.", "B., S.", "Smith, Al"]) assert.equal(shorten(same), same);
});
