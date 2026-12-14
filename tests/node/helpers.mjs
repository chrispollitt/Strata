// Builds a synthetic "Contacts & Roles.xlsx" for the tests (made-up names only, never the real workbook).
import { createRequire } from "node:module";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

// exceljs is installed under enterphone-display, so resolve it from there
const require = createRequire(new URL("../../enterphone-display/", import.meta.url));
const ExcelJS = require("exceljs");

export const HEADER = ["Suite", "Owner", "Renter", "Enterphone_Display", "Buzzer", "Owner_Phone", "Renter_Phone", "Parking_Stall"];

export const tmpDir = () => mkdtempSync(join(tmpdir(), "strata-test-"));
export const rmDir = (d) => rmSync(d, { recursive: true, force: true });

// rows: arrays in HEADER order. Options: sheet (default "All Units"), header (default HEADER).
export async function makeWorkbook(file, rows, { sheet = "All Units", header = HEADER } = {}) {
  const wb = new ExcelJS.Workbook();
  const ws = wb.addWorksheet(sheet);
  ws.addRow(header);
  for (const r of rows) ws.addRow(r);
  await wb.xlsx.writeFile(file);
  return file;
}

// Three clean rows, one with two names, one with no buzzer (must be left out), one with no name yet.
export const sample = [
  [101, "Olsen", "", "Smith, Bob", 555, "6045550101", "", ""],
  [102, "Tran", "", "Zed / Adams, C.", 556, "6045550102", "", ""],
  [103, "Quinn", "", "adams, Ann", 557, "", "", ""],
  [104, "", "", "?", 558, "", "", ""],
  [105, "Lee", "", "Ignored, Nobody", "", "", "", ""],
];
