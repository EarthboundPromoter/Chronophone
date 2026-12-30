// names.cpp - game functions found by their full names in the running executable, never by a fixed address.
//
// The game's executable keeps, for its crash reports, a record for every Haxe function: class name, function
// name, full name, source file and line. Every function opens by referring to its own record. So: list the
// records of the names the mod wants (in the data section), find the instructions that refer to them (in the
// code section), and take the enclosing function from the executable's own function table. This is the same
// scan as the survey's namemap.py, run in memory at start, for a handful of names. It holds for any build
// that keeps those records.
#include "mod.h"
#include <map>
#include <algorithm>

// A wanted name may end in "#last": of the several functions sharing the name (a method and the closures
// declared inside it), that asks for the one declared on the highest line instead of the method itself.
// "#outer": when several functions share the name AND its lowest line (a one-line method with a closure in it),
// that asks for the one placed highest in the executable, which is the method itself: the compiler places a
// method's closures before it.
struct Want { std::string name, key; bool last, outer; unsigned long long rva; unsigned line; int records; unsigned rec; };
static std::vector<Want> wants;
static volatile long scan_done;
static int total_records;
static std::vector<unsigned> recs_kept;
bool names_is_record(unsigned rva) { return std::binary_search(recs_kept.begin(), recs_kept.end(), rva); }
unsigned names_record_of(const char *fullName)
{
    for (auto &w : wants) if (w.key == fullName) return w.rva ? w.rec : 0;
    return 0;
}

void names_want(const char *fullName)
{
    for (auto &w : wants) if (w.key == fullName) return;
    Want w; w.key = fullName; w.name = fullName; w.last = false; w.rva = 0; w.records = 0; w.rec = 0;
    size_t h = w.name.find("#last"); if (h != std::string::npos) { w.name.erase(h); w.last = true; }
    w.outer = false; h = w.name.find("#outer"); if (h != std::string::npos) { w.name.erase(h); w.outer = true; }
    w.line = w.last ? 0 : 0xffffffff; wants.push_back(w);
}
bool names_done() { return scan_done != 0; }
int names_records() { return total_records; }
// (the askers3 review, N1) how many function records carry a wanted name (a method and its closures), as the scan counted
// them; 0 when not found or not wanted (hooks.cpp sig_install: a "#last" signal's)
int names_count(const char *fullName)
{
    for (auto &w : wants) if (w.key == fullName) return w.records;
    return 0;
}
unsigned long long names_rva(const char *fullName)
{
    for (auto &w : wants) if (w.key == fullName) return w.rva;
    return 0;
}

struct Sec { unsigned va, size; };
static bool find_sec(const char *name, Sec &s)
{
    IMAGE_NT_HEADERS *nt = (IMAGE_NT_HEADERS *)(g.base + ((IMAGE_DOS_HEADER *)g.base)->e_lfanew);
    IMAGE_SECTION_HEADER *sh = IMAGE_FIRST_SECTION(nt);
    for (int i = 0; i < nt->FileHeader.NumberOfSections; i++)
        if (strncmp((const char *)sh[i].Name, name, 8) == 0) { s.va = sh[i].VirtualAddress; s.size = sh[i].Misc.VirtualSize; return true; }
    return false;
}

static void scan_body()
{
    Sec data, rdata, text, pdata;
    if (!find_sec(".data", data) || !find_sec(".rdata", rdata) || !find_sec(".text", text) || !find_sec(".pdata", pdata)) { log_line("names", "a section is missing from the executable"); return; }
    unsigned long long B = (unsigned long long)g.base, lo = B + rdata.va, hi = lo + rdata.size;
    // 1. every function record: four pointers into the read-only data (class, function, full name, file), then the line
    std::vector<unsigned> recs;                 // record addresses, ascending
    std::map<unsigned, std::vector<int> > rec2want; std::map<unsigned, unsigned> rec_line;
    const unsigned long long *q = (const unsigned long long *)(g.base + data.va);
    size_t nq = data.size / 8;
    for (size_t i = 0; i + 4 < nq; i++) {
        if (q[i] < lo || q[i] >= hi || q[i + 1] < lo || q[i + 1] >= hi || q[i + 2] < lo || q[i + 2] >= hi || q[i + 3] < lo || q[i + 3] >= hi) continue;
        const char *full = (const char *)q[i + 2];
        size_t maxlen = (size_t)(hi - q[i + 2]); if (maxlen > 300) maxlen = 300;
        if (!memchr(full, 0, maxlen) || !strchr(full, '.')) continue;
        const char *cls = (const char *)q[i], *fn = (const char *)q[i + 1];
        size_t lc = strnlen(cls, 300), lf = strnlen(fn, 300), lfull = strlen(full);
        if (lc + 1 + lf != lfull || memcmp(full, cls, lc) != 0 || full[lc] != '.' || memcmp(full + lc + 1, fn, lf) != 0) continue;
        unsigned rva = (unsigned)(data.va + i * 8);
        recs.push_back(rva); total_records++;
        for (size_t w = 0; w < wants.size(); w++) if (wants[w].name == full) { rec2want[rva].push_back((int)w); rec_line[rva] = (unsigned)(q[i + 4] & 0xffffffff); wants[w].records++; }
    }
    recs_kept = recs;
    if (rec2want.empty()) return;
    // 2. the instructions that take a record's address (lea reg,[rip+disp32]), each placed in its enclosing
    //    function by the executable's own function table. A function is named by the FIRST record it refers to;
    //    a later reference is another function's body copied inline (the FlxG.switchState trap), counted below.
    const unsigned char *t = g.base + text.va; size_t tn = text.size;
    const RUNTIME_FUNCTION *rf = (const RUNTIME_FUNCTION *)(g.base + pdata.va); size_t nrf = pdata.size / sizeof(RUNTIME_FUNCTION);
    struct First { unsigned ia, rec; };
    std::map<unsigned, First> first;            // function start -> its lowest record reference
    std::map<unsigned, std::vector<unsigned> > wanted_refs; // wanted record -> functions referring to it
    const unsigned char *p = t + 1, *end = t + tn - 6;
    while (p < end && (p = (const unsigned char *)memchr(p, 0x8d, (size_t)(end - p))) != 0) {
        if ((p[-1] == 0x48 || p[-1] == 0x4c) && (p[1] & 0xc7) == 0x05) {
            int disp; memcpy(&disp, p + 2, 4);
            unsigned ia = (unsigned)(text.va + (p - 1 - t));
            unsigned tgt = (unsigned)(ia + 7 + disp);
            if (tgt >= data.va && tgt < data.va + data.size && std::binary_search(recs.begin(), recs.end(), tgt)) {
                size_t a = 0, b = nrf;
                while (a < b) { size_t m = (a + b) / 2; if (rf[m].BeginAddress <= ia) a = m + 1; else b = m; }
                if (a > 0) {
                    unsigned fs = rf[a - 1].BeginAddress;
                    auto it = first.find(fs);
                    if (it == first.end() || ia < it->second.ia) { First f; f.ia = ia; f.rec = tgt; first[fs] = f; }
                    if (rec2want.count(tgt)) wanted_refs[tgt].push_back(fs);
                }
            }
        }
        p++;
    }
    // 3. each wanted name: the function whose first record is the name's; of several (closures inside a method), the lowest line
    for (auto &wr : wanted_refs) for (int wi : rec2want[wr.first]) {
        Want &w = wants[wi]; unsigned line = rec_line[wr.first]; int inlined = 0;
        for (unsigned fs : wr.second) {
            if (first[fs].rec == wr.first) { if (w.last ? line >= w.line : (line < w.line || (w.outer && line == w.line && fs > w.rva))) { w.line = line; w.rva = fs; w.rec = wr.first; } }
            else inlined++;
        }
        if (inlined) log_line("names", "%s (line %u) is also copied inline into %d other place%s; a hook on it will not see those", w.name.c_str(), line, inlined, inlined == 1 ? "" : "s");
    }
}

void names_scan()
{
    DWORD t0 = GetTickCount();
    __try { scan_body(); }
    __except (EXCEPTION_EXECUTE_HANDLER) { log_line("FAULT", "the name scan faulted (code %lx)", GetExceptionCode()); }
    for (auto &w : wants) log_line("names", "%s -> %s%llx (line %u, %d record%s)", w.key.c_str(), w.rva ? "rva " : "NOT FOUND ", w.rva, (w.line == 0xffffffff ? 0 : w.line), w.records, w.records == 1 ? "" : "s");
    log_line("names", "scan took %lu ms; %d function records seen", GetTickCount() - t0, total_records);
    InterlockedExchange(&scan_done, 1);
}
