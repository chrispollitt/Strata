// inset.mjs (printable PDF) and directory.mjs (e-ink PNG), run as the scripts are run, on a synthetic workbook.
import test from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { createRequire } from "node:module";
import { makeWorkbook, rmDir, sample, tmpDir } from "./helpers.mjs";

const { PDFDocument } = createRequire(new URL("../../enterphone-display/", import.meta.url))("pdf-lib");

const ed = new URL("../../enterphone-display/", import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, "$1");
const dir = tmpDir();
test.after(() => rmDir(dir));
const node = (script, ...args) => spawnSync(process.execPath, [join(ed, script), ...args], { encoding: "utf8" });

test("inset.mjs writes a one-page Letter PDF, two halves of half the entries each", async () => {
  const xlsx = await makeWorkbook(join(dir, "in.xlsx"), sample);
  const out = join(dir, "inset.pdf");
  const r = node("inset.mjs", "--xlsx", xlsx, "--out", out);
  assert.equal(r.status, 0, r.stderr);
  assert.match(r.stdout, /4 entries, 2 rows -> /);
  const pdf = readFileSync(out);
  assert.equal(pdf.subarray(0, 5).toString(), "%PDF-");
  const doc = await PDFDocument.load(pdf);
  assert.equal(doc.getPageCount(), 1, "one page");
  const { width, height } = doc.getPage(0).getSize();
  assert.deepEqual([width, height], [612, 792], "Letter, portrait");
});

test("inset.mjs shortens a long 'Last, First' to 'Last, F.' and says so", async () => {
  const xlsx = await makeWorkbook(join(dir, "long.xlsx"), [
    [101, "", "", "Constantinescu, Bartholomew", 555, "", "", ""],
  ]);
  const r = node("inset.mjs", "--xlsx", xlsx, "--out", join(dir, "long.pdf"));
  assert.equal(r.status, 0, r.stderr);
  assert.match(r.stderr + r.stdout, /printed as "Constantinescu, B\."/);
});

test("inset.mjs passes the naming-convention warnings on", async () => {
  const xlsx = await makeWorkbook(join(dir, "conv.xlsx"), sample);
  const r = node("inset.mjs", "--xlsx", xlsx, "--out", join(dir, "conv.pdf"));
  assert.match(r.stderr, /"adams, Ann" does not follow the naming convention/);
});

test("inset.mjs fails with a clear message for a missing workbook", () => {
  const r = node("inset.mjs", "--xlsx", join(dir, "missing.xlsx"), "--out", join(dir, "x.pdf"));
  assert.equal(r.status, 1);
  assert.match(r.stderr, /inset\.mjs: cannot read .*missing\.xlsx/);
  assert.ok(!existsSync(join(dir, "x.pdf")), "no PDF is left behind");
});

test("directory.mjs writes a PNG of the panel's size", async () => {
  const xlsx = await makeWorkbook(join(dir, "panel.xlsx"), sample);
  const base = join(dir, "directory");
  const r = node("directory.mjs", "--xlsx", xlsx, "--cols", "3", "--out", base);
  assert.equal(r.status, 0, r.stderr);
  assert.match(r.stdout, /4 entries, 3 columns of 2 -> .*directory\.png \(1872x1404\)/);
  const png = readFileSync(base + ".png");
  assert.equal(png.subarray(1, 4).toString(), "PNG");
  assert.equal(png.readUInt32BE(16), 1872, "width");
  assert.equal(png.readUInt32BE(20), 1404, "height");
});

test("the real building: 42 entries make 21 rows", async () => {
  const rows = Array.from({ length: 42 }, (_, i) => [100 + i, "", "", `Name${String.fromCharCode(65 + (i % 26))}${String.fromCharCode(97 + Math.floor(i / 26))}`, 555 + i, "", "", ""]);
  const xlsx = await makeWorkbook(join(dir, "full.xlsx"), rows);
  const r = node("inset.mjs", "--xlsx", xlsx, "--out", join(dir, "full.pdf"));
  assert.equal(r.status, 0, r.stderr);
  assert.match(r.stdout, /42 entries, 21 rows -> /);
});
