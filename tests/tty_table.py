# Strata::Table under a real pseudo-terminal (Cygwin or Linux): width from the terminal or COLUMNS, paging, the too-narrow error.
# Run by tests/tty.test.sh:  python3 tests/tty_table.py <bin/lib dir> <scratch file for the pager output>
import os, pty, sys, fcntl, termios, struct, select, time, signal

LIB = sys.argv[1]; OUT = sys.argv[2]
PROG = r'''use utf8; binmode(STDOUT, ":utf8"); use Strata::Table qw(print_rows);
print_rows(header => ["Unit","Owner","Fobs","Notes"],
  rows => [["101","Dwayne Finlayson","64,65,66,132,133,134,135","a rather long note about this unit that needs wrapping"],["102","Cote, Eric","(none)","short"]]);'''

def run(cols, env_extra, prog=None, rows=24, keys=()):
    pid, fd = pty.fork()
    if pid == 0:
        env = {k: v for k, v in os.environ.items() if k not in ("COLUMNS", "STRATA_TABLE", "STRATA_PAGER", "PAGER", "LESS")}
        env.update(env_extra)
        os.execvpe("perl", ["perl", "-I" + LIB, "-e", prog or PROG], env)
    fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", rows, cols, 0, 0))
    buf = b""; t0 = time.time(); sent = 0
    while time.time() - t0 < 15:
        r, _, _ = select.select([fd], [], [], 0.5)
        if not r and sent < len(keys):
            os.write(fd, keys[sent].encode()); sent += 1; continue
        if r:
            try: d = os.read(fd, 4096)
            except OSError: break
            if not d: break
            buf += d
        else:
            try:
                p, st = os.waitpid(pid, os.WNOHANG)
            except ChildProcessError: break
            if p: return buf.decode("utf8", "replace").replace("\r", ""), os.waitstatus_to_exitcode(st)
    try:
        p, st = os.waitpid(pid, 0)
        return buf.decode("utf8", "replace").replace("\r", ""), os.waitstatus_to_exitcode(st)
    except Exception:
        os.kill(pid, signal.SIGKILL); return buf.decode("utf8", "replace"), -9

def widest(t): return max((len(l) for l in t.splitlines()), default=0)
res = []
# 1. 60-column terminal, no COLUMNS, pager captured to a file: wrapped to 60 from the terminal's own size, paged
if os.path.exists(OUT): os.remove(OUT)
text, rc = run(60, {"STRATA_PAGER": "cat > " + OUT})
paged = open(OUT, encoding="utf8").read() if os.path.exists(OUT) else None
res.append(("terminal size is used, table goes to the pager", rc == 0 and text.strip() == "" and paged is not None and widest(paged) <= 60 and "Finlayson" in paged and widest(paged) > 40, f"rc={rc} shown={text.strip()[:40]!r} paged_width={widest(paged or '')}"))
# 2. 34-column terminal: too narrow -> error and exit 1, nothing paged
if os.path.exists(OUT): os.remove(OUT)
text, rc = run(34, {"STRATA_PAGER": "cat > " + OUT})
res.append(("too narrow: error on the terminal, exit 1, nothing paged", rc == 1 and "needs at least" in text and "widen the terminal" in text and not os.path.exists(OUT), f"rc={rc} text={text.strip()[:110]!r}"))
# 3. wide terminal, paging off: printed directly, unwrapped
text, rc = run(200, {"STRATA_PAGER": "off"})
res.append(("wide terminal, STRATA_PAGER=off: printed directly, unwrapped", rc == 0 and "a rather long note about this unit that needs wrapping |" in text, f"rc={rc} width={widest(text)}"))
# 4. COLUMNS wins over the terminal size
if os.path.exists(OUT): os.remove(OUT)
text, rc = run(200, {"STRATA_PAGER": "cat > " + OUT, "COLUMNS": "50"})
paged = open(OUT, encoding="utf8").read() if os.path.exists(OUT) else ""
res.append(("COLUMNS=50 beats a 200-column terminal", rc == 0 and 0 < widest(paged) <= 50, f"rc={rc} paged_width={widest(paged)}"))
# 5. the real less: a short table appears on screen (-F) and the program ends by itself
text, rc = run(80, {})
res.append(("real less, short table: shown, ends without waiting for a key", rc == 0 and "Finlayson" in text, f"rc={rc} shown={'Finlayson' in text}"))

# 6./7. a table taller than the screen: the field names are repainted when scrolling (less --header), and without the lock they are not
TALL = r'''use Strata::Table qw(print_rows);
print_rows(header => ["Unit","Owner"], rows => [ map { [ sprintf("%03d", $_), "Name$_" ] } 1..60 ]);'''
text, rc = run(60, {}, prog=TALL, rows=12, keys=(" ", " ", "q"))
locked = text.count("Unit")
text, rc2 = run(60, {"STRATA_PAGER": "env less -FRX"}, prog=TALL, rows=12, keys=(" ", " ", "q"))
unlocked = text.count("Unit")
res.append(("scrolling a tall table: the field names stay on screen (less --header)", rc == 0 and rc2 == 0 and unlocked == 1 and locked > 1, f"rc={rc},{rc2} header seen {locked}x locked vs {unlocked}x without the lock"))
for name, ok, info in res: print(("PASS " if ok else "FAIL ") + name + "   [" + info + "]")
sys.exit(0 if all(o for _, o, _ in res) else 1)
