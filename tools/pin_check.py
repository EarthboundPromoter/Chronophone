# (perf/look-checks-native step 12; step 11's review, N5) THE PINS AT THE BUILD. The dev build and the ride build run the two
# native families that copy reader functions (the reads family, src/jreads_pins.h; the look family, src/jsync_pins.h). Each
# family's guard (pump.cpp load_readers and the family's ready, through jpins.h) turns the family off for the session when a
# pinned function's loaded text no longer hashes to its pin: the readers' own copies then answer, and the speed is lost with
# no fault shown. This runs the same scan over the build's own reader texts (tools/embed_readers.py, in the manifest's order)
# and fails the build, naming each stale pin, so a reader edit that changes a pinned function cannot ship without its pin.
# The scan is the guard's (jpins.h pins_scan: the last file that defines a name gives its text; a pin's own file that no
# longer defines it drops it) and the text and hash are jreads.cpp fn_text and fnv1a64's, ported line for line;
# dev/journal_test/look_test.py section 1 checks this file's fn_text against the dll's own on every reader file.
# (step 12's review, N5) It also reads each reader file's bytes, and refuses a lone carriage return inside a pinned function:
# the texts here and the build's embedded ones come through Python's text mode, which takes a lone "\r" as a line end, where
# the dll reading a readers folder's bytes drops it (fn_text), so the two would hash the function apart.
# Usage: python -I tools/pin_check.py dev|ride
import os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, '..', 'src')
sys.path.insert(0, HERE)
import embed_readers

def fn_text(src, name):
    """jreads.cpp fn_text: "\\r" dropped; from the last line starting "<name> = function(" to the first line after it that is
    exactly "};", or that line alone when it ends with "};" (spaces and tabs after it aside). None: no such line"""
    lines = src.replace('\r', '').split('\n'); head = name + ' = function('; at = None
    for i, l in enumerate(lines):
        if l.startswith(head): at = i
    if at is None: return None
    if lines[at].rstrip(' \t').endswith('};'): return lines[at]
    for j in range(at + 1, len(lines)):
        if lines[j] == '};': return '\n'.join(lines[at:j + 1])
    return None

def fnv1a64(b):
    h = 0xcbf29ce484222325
    for c in b: h = ((h ^ c) * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF
    return h

def pins(header):
    """a pins header's lines: (file, name, hash) each"""
    text = open(os.path.join(SRC, header), encoding='utf-8').read()
    return [(f, n, int(h, 16)) for f, n, h in re.findall(r'\{"([\w./]+)", "(\w+)", 0x([0-9a-fA-F]+)ULL\}', text)]

def lone_cr(raw, ps):
    """(step 12's review, N5) of the pins ps ((header, file, name, hash) each), those whose function a lone carriage return in
    raw (a reader file's text as its bytes hold it) reaches: its text as Python's text mode reads it (a lone "\\r" a line end)
    and as the dll reads the bytes (it dropped) differ. [] where raw has none"""
    if not re.search('\r(?!\n)', raw): return []
    tv = raw.replace('\r\n', '\n').replace('\r', '\n'); dv = raw.replace('\r', '')
    return [(hd, f, n) for hd, f, n, h in ps if fn_text(tv, n) != fn_text(dv, n)]

def stale(cfg, headers=('jreads_pins.h',)):
    """the pins whose function, as the build's readers load it, is missing or no longer hashes to its pin, or that a lone
    carriage return reaches (lone_cr): (header, file, name, what) each"""
    got = {}; ps = [(hd, f, n, h) for hd in headers for f, n, h in pins(hd)]; cr = []
    for name in embed_readers.readers_files(cfg=cfg):
        text = embed_readers.reader_text(name, cfg)
        with open(os.path.join(embed_readers.READERS, name), 'rb') as fb: cr += lone_cr(fb.read().decode('utf-8'), ps)
        for hd, f, n, h in ps:
            t = fn_text(text, n) if (n + ' = function(') in text else None
            if t is not None: got[n] = fnv1a64(t.encode('utf-8'))
            elif os.path.basename(name) == f or name == f: got.pop(n, None)
    out = []
    for hd, f, n, h in ps:
        if n not in got: out.append((hd, f, n, 'not loaded'))
        elif got[n] != h: out.append((hd, f, n, 'its text hashes to 0x%016x, the pin says 0x%016x' % (got[n], h)))
    for hd, f, n in cr: out.append((hd, f, n, 'a lone carriage return in its text, which a readers folder would load otherwise; make it a line end'))
    return out

def main():
    cfg = sys.argv[1] if len(sys.argv) > 1 else 'dev'
    if cfg not in ('dev', 'ride'):
        print('pin_check: dev or ride (a release compiles neither family)'); return 2
    bad = stale(cfg)
    for hd, f, n, what in bad:
        print('pin_check: STALE PIN %s %s %s: %s. Re-pin it in src\\%s and change its C++ copy with it (dev\\journal_test\\look_test.py, reads_test.py)' % (hd, f, n, what, hd))
    if bad: return 1
    print('pin_check: %s, every pin loaded with its hash' % cfg)
    return 0

if __name__ == '__main__':
    sys.exit(main())
