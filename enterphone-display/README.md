# enterphone-display

Builds the enterphone directory (the paper sheet by the door) from
`Contacts & Roles.xlsx`, as a step towards an e-ink display driven by a
Raspberry Pi on the VR180 network (wired, over PoE). The target panel is a 7.8" 1872x1404
e-ink display (about 6.2 x 4.7 in).

## Usage

The usual way in is `bin/enterphone-directory.sh print` (paper insert PDF) or `bin/enterphone-directory.sh panel` (e-ink image
to the Pi, after you have looked at it and said yes), which call the scripts below. Run them directly for the options.

```sh
npm install
node directory.mjs [--cols 3] [--width 1872] [--height 1404] [--out directory] [--xlsx file]
```

Defaults: the file in `~/OneDrive/!Shared/Strata/docs`, 3 columns, 1872x1404.

Outputs (git-ignored, since they contain resident names):

- `<out>.json` - the sorted entries (`name1`, `name2`, `buzz`, `suite`)
- `<out>.png` - the directory, pure black and white, ready for the panel

`--cols 2` gives two columns of 21 rows, the structure of the printed sheet;
`--cols 3` (3 columns of 14 rows) suits the landscape panel better and gives
larger text (about 14 pt, against 10 pt on paper). The panel image is sized for
the panel (1872x1404, about 6.2 x 4.7 in), not for the paper insert.

## The paper insert (PDF)

```sh
node inset.mjs [--xlsx file] [--out file.pdf]
```

Writes `VR180 Enterphone Directory Inset.pdf` next to `Contacts & Roles.xlsx`
(in `~/OneDrive/!Shared/Strata/docs`) unless `--out` says otherwise. It replaces
the manual "VR180 Enterphone Directory Inset Only.xlsx" (a Power Query plus a
`Print` sheet): same entries and sort order, in the layout and size of that
sheet (two halves of 21 rows, Arial 14, grey cell borders, about 5.1 x 5.25 in
at the top left of a Letter page). Print it at 100% (no "fit to page") and cut
along the borders. This is a separate layout from the panel image: the insert
is a different size from the e-ink panel, so only the data is shared
(`entries.mjs`).

`program_enterphone.sh` rewrites the PDF after every successful run (and, when `ENTERPHONE_DISPLAY_HOST` is set, the panel image),
so the paper and the panel are built from the same data at the same moment. Run `node inset.mjs` by hand after editing the sheet.

## Name convention

`Enterphone_Display` holds one or two names separated by `/`. Each name is
`Last, First`, `Last, F.`, `Last`, or initials only, `L., F.`. The scripts warn
about any other form (`?`, meaning no name yet, gets its own warning). On the
paper insert, a `Last, First` that does not fit is printed as `Last, F.` before
the text is shrunk or cut with an ellipsis, and a note says so.

## How it works

Both outputs do what the "Enterphone Directory Inset Only" workbook did (`entries.mjs`):

1. Read the `All Units` sheet.
2. Split `Enterphone_Display` on `/` into two name cells.
3. Keep the rows that have a Buzzer code.
4. Sort by the first name column, ignoring case.
5. Panel image: lay the rows out in columns, one font size for the whole sheet
   (the largest that fits every name), then threshold to black and white.
   Paper insert: the fixed layout described above.

A warning is printed for entries with no name (for example `?`); those sort
first.

## To do

- Decide what to show for a suite with no name yet (currently `?`).
- Rebuild automatically when `Contacts & Roles.xlsx` changes.
- Pi side: fetch the image, redraw the panel only when it changes.
- Enclosure and mounting at the door; rain and condensation are the main risks.
