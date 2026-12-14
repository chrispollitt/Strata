# bin

Helper scripts for running the strata. `~/strata-bin` is a symlink to this
directory, so cron jobs and shells use the repo copy directly.

| Script | What it does |
|---|---|
| `add_fob.sh <unit> <fob>` | Adds a fob to a unit in the MESH admin site by running the Playwright `addfob` test in `../webautomation` (run `npm install` there once). The MESH login comes from the `auth` vault (`https mesh landmark`). The first argument is the **unit**, not the buzz code. |
| `program_enterphone.sh <buzz> <tel>` | Programs an enterphone entry by dialling the buzzer from an Android phone over `adb`. `<buzz>` is the buzz code (555-965), `<tel>` is the 10-digit local number. It then runs `enterphone-directory.sh print` to rewrite the printable insert PDF. If `ENTERPHONE_DISPLAY_HOST` is set (e.g. `pi@enterphone`) and the enterphone ended the call itself (not a timeout or keypress), it then runs `enterphone-directory.sh panel` to rebuild the e-ink directory and send it to the Pi (see `enterphone-display/`); a failure there only prints a warning. |
| `check_garbage.sh` | Lists the days the "Garbage" fob was used (by year and month), by querying the `mesh` Postgres database with `psql`. Writes `check_garbage.out` next to the script, only when the query worked. |
| `enterphone-directory.sh print\|panel` | Builds the enterphone directory from `Contacts & Roles.xlsx` by calling the node scripts in `../enterphone-display` (run `npm install` there once). `print` writes the printable insert PDF next to the workbook (`--xlsx` and `--out` are passed through) and opens it (`--no-open` skips that); `panel` builds the e-ink image, opens it for you to check and asks before copying it to the Pi (host from the argument, else `$ENTERPHONE_DISPLAY_HOST`, else `pi@enterphone`; `--yes` skips the question and with no terminal it refuses to send without `--yes`; `panel --build-only` just builds `directory.png`). Warns about names that break the naming convention. |
| `fob-log-query.pl` | Joins owners from `Contacts & Roles.xlsx` with fobs in the `mesh` database. |
| `unit-query.pl [FIELD VALUE]` | Looks up a unit, buzz code, owner, owner phone, renter, renter phone, enterphone name, fob, key, laundry card or parking stall across the strata spreadsheets and the `mesh` database. |
| `check_email.pl [--all-pdfs]` | Lists the inbox of the strata Gmail account over IMAP and saves the minutes PDFs (`VR0180-*inutes.pdf`; `--all-pdfs` = every PDF) to `~/Downloads`, skipping ones it already has. |
| `copy-minutes-to-website.sh` | Fetches the meeting minutes from email and copies them to the website over ssh/scp. |
| `update-welcome-pdf.sh` | Copies the Welcome Brochure PDF to the website with `scp`. |

## Requirements

- `psql` and a route to the `mesh` server on the 123 network (e.g. host `cpbee`,
  or any machine with `postgresql-client`). The database password is not
  stored in the repo: the scripts get it from the `auth` vault
  (`auth get postgres mesh mesh`; the stored user name is `mesh`).
- Perl with `Modern::Perl`, `DBI`, `DBD::CSV`, `DBD::Pg`, `Net::IMAP::Simple`,
  `Email::MIME` and the local `Excel2CSV` module.
- Gmail access uses an **app password**, from the `auth` vault (`auth get imaps gmail.com`).
- `copy-minutes-to-website.sh` logs in to the web host with `ssh-wwl` (a link to
  `/usr/local/bin/net-login`), which answers the host's MFA code prompt from the vault.
- Source documents live in `~/OneDrive/!Shared/Strata/docs`, except the Welcome
  Brochure, which is in `!CP+MH/Strata/Strata Documents/Welcome Brochure`.

## Notes

- `*.log`, `*.out` and `tmp/` are git-ignored. Scripts started from cron write
  their logs next to themselves.
- `fob-log-query.pl` and `unit-query.pl` convert the spreadsheets to CSV in
  `~/OneDrive/!Shared/Strata/docs/tmp` and stop if that folder is missing.
- The repo is public. Don't commit resident data (spreadsheets, fob logs) or
  credentials.

## Data warnings

`unit-query.pl` leaves out the keys marked `n` in the Key Log's **Active** column (retired keys): they are not listed with
their unit, a holder that only retired keys point at gets no row, and they draw no warning. Blank means active.

`unit-query.pl` checks the Key Log's Suite column and prints warnings on stderr, after the table, for a key held by something
that starts with a digit but is not a suite of the building (for example the key number typed in the Suite column, `198`)
or has a stray character (`202?`). Names such as `Garbage` or `Elevator` are fine. The output itself is unchanged; fix the
cell in `Key Log.xlsx`. The check is `bin/lib/Strata/Data.pm`.

## Table output

`fob-log-query.pl` and `unit-query.pl` print through `lib/Strata/Table.pm`:

- on a **terminal**: a boxed ASCII table.
  - Long values are **wrapped** (at spaces and after commas) so that the table fits the terminal width: `$COLUMNS` if it is
    set and exported, otherwise the terminal's own size. The widest columns give up width first.
  - If the terminal is too narrow even with everything wrapped, the script says so on stderr and exits with status 1:
    `unit-query.pl: the terminal is 80 columns wide but this table needs at least 104 (widen the terminal, or use STRATA_TABLE=plain)`.
  - The table goes through a **pager** (`less -FRX`: a table that fits the screen is just printed and stays on screen; a longer
    one is paged, `q` to leave). The field-name rows stay at the top of the screen while you scroll (`less --header`, needs
    less 630 or newer; with an older less, or a pager that is not plain `less`, they scroll away). The pager is `STRATA_PAGER`,
    else `PAGER`, else `less`; `STRATA_PAGER=off` switches it off.
- **piped or redirected**: the plain text the scripts always printed (one line per unit, names in quotes), so `grep`,
  `awk` and other scripts keep working. No wrapping, no pager (unless `$COLUMNS` is exported and `STRATA_TABLE=box` forces a box).

`STRATA_TABLE=plain|box|pager` forces one of them, for example `STRATA_TABLE=box unit-query.pl | less -S`. `pager` is the
interactive `Term::TablePrint` viewer that `/usr/local/bin/csvsql` uses (arrow keys, `q`); it needs that module and has its own paging.

Tests for these scripts are in `../tests` (`tests/run.sh`); see the top-level README.
