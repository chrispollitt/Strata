# Strata

Scripts that run the day-to-day admin of the VR180 strata building: looking up units, fobs and keys, programming the
enterphone, filing council minutes on the website, and producing the enterphone directory (a printed insert and an
e-ink panel).

The resident data itself (the `Contacts & Roles.xlsx` workbook, the fob database) is **not** in this repository, and must
never be: this repository is public. See [Privacy](#privacy).

## What is here

| Folder | What it is |
|---|---|
| [`bin/`](bin/) | Command-line scripts (shell and Perl): unit, fob and key queries, enterphone programming, minutes and brochure upload, e-mail check. Each one is described in [`bin/README.md`](bin/README.md). |
| [`enterphone-display/`](enterphone-display/) | Node scripts that turn the enterphone names into a **printable PDF insert** and a **picture for the e-ink panel**, plus the Raspberry Pi side that draws the panel. See [`enterphone-display/README.md`](enterphone-display/README.md). |
| [`webautomation/`](webautomation/) | The Playwright test that adds a fob in the MESH admin site (called by `bin/add_fob.sh`). See [`webautomation/README.md`](webautomation/README.md). |
| [`tests/`](tests/) | Tests for the above; see [Tests](#tests). |
| [`setup.sh`](setup.sh) | Installs or checks the prerequisites; see [Setup](#setup). |

## Where the data lives

- **`~/OneDrive/!Shared/Strata/docs/Contacts & Roles.xlsx`** is the source of truth for who lives where. The scripts read
  its first sheet, `All Units`, whose columns are
  `Suite, Owner, Renter, Enterphone_Display, Buzzer, Owner_Phone, Renter_Phone, Parking_Stall, Owner_Email, Facebook, Year, NOTES`.
  A script that cannot find a column it needs says which columns it found instead.
- **`Enterphone_Display`** holds the name shown on the enterphone, in one of the forms `Last, First`, `Last, F.`, `Last`
  or `L., F.`. Two people in one suite are written `Name1 / Name2`. The scripts warn about any other form.
- **Conversions:** the Perl scripts convert the workbook's sheets to CSV in `~/OneDrive/!Shared/Strata/docs/tmp` and
  query those; they redo the conversion when the workbook is newer.
- **Logins** (the fob database, the MESH site, the enterphone's own phone number and access code, the web host) come
  from the `auth` vault and are never stored in this repository. The website uploads use `ssh-wwl`, which handles the
  web host's two-factor login.

## Everyday use

```sh
bin/unit-query.pl unit 301               # one unit: buzz code, owner, phones, fobs, keys, laundry card, parking
bin/unit-query.pl owner smith         # search by owner, phone, renter, fob, key, ... (no arguments: every unit)
                                         # (on a terminal: a wrapped table through less; piped: plain text; STRATA_TABLE=box|plain|pager to choose)
bin/add_fob.sh 301 12345                 # add a fob to a unit in MESH
bin/program_enterphone.sh 565 6045550100 # program a buzz code to ring a phone (needs the Android phone on adb)
bin/check_email.pl                       # fetch new council-minutes PDFs from the mailbox into ~/Downloads
bin/copy-minutes-to-website.sh           # file them in OneDrive and upload them to the website

bin/enterphone-directory.sh print        # the printable insert (PDF), opened for you; print at 100% and cut it out
bin/enterphone-directory.sh panel        # the e-ink image: shown to you first, sent to the panel only if you say yes
```

## Setup

```sh
./setup.sh           # install what can be installed, then list what is still missing
./setup.sh --check   # only report (exit status 1 if something the scripts need is missing)
```

It checks the tools the scripts call, runs `npm install` in `enterphone-display/` and `webautomation/` (and downloads
Playwright's Chromium for `add_fob.sh`), and installs missing CPAN modules with `cpanm`. It can only *report* what is
yours and not on CPAN: `auth`, `ssh-wwl`, `Excel2CSV` and `CygPath` (in `~/user_perl`, which must be on `PERL5LIB`), and
`Win32::OLE` with Excel. It never touches the vault, the phone, the web host or the database, and is safe to re-run.

## Requirements

Not everything is needed for everything; `setup.sh` checks all of this.

- **`node`** (and `npm install` once in `enterphone-display/` and in `webautomation/`) for the directory and the fob test.
- **Perl** with the modules the `bin/*.pl` scripts `use` (they query the CSV conversions and the fob database), your own
  `Excel2CSV` in `~/user_perl`, and Excel on Windows (`Excel2CSV` drives it to read the workbook).
- **`auth`**, the password vault tool, and **`ssh-wwl`** for the web host.
- **`adb`** and an Android phone for `program_enterphone.sh`.
- **Cygwin or Git Bash** on Windows; the scripts also work under plain Linux.

## Tests

```sh
tests/run.sh              # everything
tests/run.sh add_fob      # only the shell tests with that name
```

- The **shell tests** run the scripts against stand-in `auth`, `adb`, `npx`, `node` and file-opener commands, so they
  never touch the vault, a phone, the network or a real file viewer. They cover the argument checks, the error paths,
  the PIN being kept out of the output, and the confirm-before-send step of the panel mode. They also check that every
  script parses and that no spreadsheets, generated images, or retired paths are tracked.
- The **node tests** (`tests/node`, run with `node --test`) build a synthetic workbook with made-up names, then check
  reading and sorting, the naming-convention warnings, the error messages, and that the PDF and PNG come out at the
  right size. They are skipped, with a note, until `npm install` has been run in `enterphone-display/`.
- The **Perl** scripts are only syntax-checked, and only where their modules are installed (otherwise the check is
  skipped): they need the real database to do anything. The Raspberry Pi side (`enterphone-display/pi/`) and the real
  panel, phone, web host and MESH site are not tested by this suite.

## Privacy

- Never commit the workbook, CSV conversions, fob logs, the generated PDF or image (they carry residents' names),
  or any password, PIN or key. `*.xlsx`, `*.csv` and the generated `directory.*` files are git-ignored, and a test fails
  if one is tracked.
- Documentation and examples use placeholders, not real phone numbers or access codes.
- A pre-commit hook scans for secrets. A line that only *reads* a secret from a variable, and so trips the scan, is
  marked with a `# allowlist secret` comment.
