// A small JSON reader (RFC 8259): enough for GitHub's release list and the install record.
// Strings come out as UTF-8. Nesting is limited, so a hostile answer can't exhaust the stack.
#include "app.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>

const Json *Json::get(const char *key) const
{
    if (type != Obj) return nullptr;
    for (auto &kv : o) if (kv.first == key) return &kv.second;
    return nullptr;
}

std::string Json::str(const char *key) const
{
    const Json *j = get(key);
    return j && j->type == Str ? j->s : std::string();
}

bool Json::flag(const char *key) const
{
    const Json *j = get(key);
    return j && j->type == Bool && j->b;
}

double Json::num(const char *key, double def) const
{
    const Json *j = get(key);
    return j && j->type == Num ? j->n : def;
}

namespace {

struct Parser {
    const std::string &t;
    size_t i = 0;
    std::string err;
    explicit Parser(const std::string &text) : t(text) {}

    void ws() { while (i < t.size() && (t[i] == ' ' || t[i] == '\t' || t[i] == '\r' || t[i] == '\n')) i++; }
    bool fail(const char *what) { if (err.empty()) err = std::string(what) + " at offset " + std::to_string(i); return false; }

    static void put_utf8(std::string &out, unsigned cp)
    {
        if (cp < 0x80) out += (char)cp;
        else if (cp < 0x800) { out += (char)(0xC0 | (cp >> 6)); out += (char)(0x80 | (cp & 0x3F)); }
        else if (cp < 0x10000) { out += (char)(0xE0 | (cp >> 12)); out += (char)(0x80 | ((cp >> 6) & 0x3F)); out += (char)(0x80 | (cp & 0x3F)); }
        else { out += (char)(0xF0 | (cp >> 18)); out += (char)(0x80 | ((cp >> 12) & 0x3F)); out += (char)(0x80 | ((cp >> 6) & 0x3F)); out += (char)(0x80 | (cp & 0x3F)); }
    }

    bool hex4(unsigned &v)
    {
        if (i + 4 > t.size()) return fail("short \\u escape");
        v = 0;
        for (int k = 0; k < 4; k++) {
            char c = t[i++];
            v <<= 4;
            if (c >= '0' && c <= '9') v |= (unsigned)(c - '0');
            else if (c >= 'a' && c <= 'f') v |= (unsigned)(c - 'a' + 10);
            else if (c >= 'A' && c <= 'F') v |= (unsigned)(c - 'A' + 10);
            else return fail("bad \\u escape");
        }
        return true;
    }

    bool string(std::string &out)
    {
        if (i >= t.size() || t[i] != '"') return fail("expected a string");
        i++;
        out.clear();
        while (true) {
            if (i >= t.size()) return fail("unterminated string");
            char c = t[i++];
            if (c == '"') return true;
            if ((unsigned char)c < 0x20) return fail("control character in string");
            if (c != '\\') { out += c; continue; }
            if (i >= t.size()) return fail("unterminated escape");
            char e = t[i++];
            switch (e) {
            case '"': out += '"'; break;
            case '\\': out += '\\'; break;
            case '/': out += '/'; break;
            case 'b': out += '\b'; break;
            case 'f': out += '\f'; break;
            case 'n': out += '\n'; break;
            case 'r': out += '\r'; break;
            case 't': out += '\t'; break;
            case 'u': {
                unsigned cp;
                if (!hex4(cp)) return false;
                if (cp >= 0xD800 && cp <= 0xDBFF) {
                    unsigned lo;
                    if (i + 1 < t.size() && t[i] == '\\' && t[i + 1] == 'u') {
                        i += 2;
                        if (!hex4(lo)) return false;
                        if (lo >= 0xDC00 && lo <= 0xDFFF) cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
                        else { put_utf8(out, 0xFFFD); cp = lo; }
                    } else cp = 0xFFFD;
                } else if (cp >= 0xDC00 && cp <= 0xDFFF) cp = 0xFFFD;
                put_utf8(out, cp);
                break;
            }
            default: return fail("bad escape");
            }
        }
    }

    bool value(Json &v, int depth)
    {
        if (depth > 64) return fail("nested too deeply");
        ws();
        if (i >= t.size()) return fail("unexpected end");
        char c = t[i];
        if (c == '{') {
            i++;
            v.type = Json::Obj;
            ws();
            if (i < t.size() && t[i] == '}') { i++; return true; }
            while (true) {
                ws();
                std::string key;
                if (!string(key)) return false;
                ws();
                if (i >= t.size() || t[i] != ':') return fail("expected ':'");
                i++;
                v.o.emplace_back(key, Json());
                if (!value(v.o.back().second, depth + 1)) return false;
                ws();
                if (i < t.size() && t[i] == ',') { i++; continue; }
                if (i < t.size() && t[i] == '}') { i++; return true; }
                return fail("expected ',' or '}'");
            }
        }
        if (c == '[') {
            i++;
            v.type = Json::Arr;
            ws();
            if (i < t.size() && t[i] == ']') { i++; return true; }
            while (true) {
                v.a.emplace_back();
                if (!value(v.a.back(), depth + 1)) return false;
                ws();
                if (i < t.size() && t[i] == ',') { i++; continue; }
                if (i < t.size() && t[i] == ']') { i++; return true; }
                return fail("expected ',' or ']'");
            }
        }
        if (c == '"') { v.type = Json::Str; return string(v.s); }
        if (t.compare(i, 4, "true") == 0) { v.type = Json::Bool; v.b = true; i += 4; return true; }
        if (t.compare(i, 5, "false") == 0) { v.type = Json::Bool; v.b = false; i += 5; return true; }
        if (t.compare(i, 4, "null") == 0) { v.type = Json::Null; i += 4; return true; }
        if (c == '-' || (c >= '0' && c <= '9')) {
            size_t start = i;
            if (t[i] == '-') i++;
            while (i < t.size() && ((t[i] >= '0' && t[i] <= '9') || t[i] == '.' || t[i] == 'e' || t[i] == 'E' || t[i] == '+' || t[i] == '-')) i++;
            std::string num = t.substr(start, i - start);
            char *end = nullptr;
            v.type = Json::Num;
            v.n = strtod(num.c_str(), &end);
            if (!end || *end) return fail("bad number");
            return true;
        }
        return fail("unexpected character");
    }
};

} // namespace

bool json_parse(const std::string &text, Json &out, std::string *error)
{
    Parser p(text);
    out = Json();
    size_t start = 0;
    if (text.size() >= 3 && (unsigned char)text[0] == 0xEF && (unsigned char)text[1] == 0xBB && (unsigned char)text[2] == 0xBF) start = 3;
    p.i = start;
    bool ok = p.value(out, 0);
    if (ok) {
        p.ws();
        if (p.i != text.size()) ok = p.fail("text after the value");
    }
    if (!ok && error) *error = p.err;
    return ok;
}

std::string json_quote(const std::string &s)
{
    std::string o = "\"";
    for (unsigned char c : s) {
        switch (c) {
        case '"': o += "\\\""; break;
        case '\\': o += "\\\\"; break;
        case '\n': o += "\\n"; break;
        case '\r': o += "\\r"; break;
        case '\t': o += "\\t"; break;
        default:
            if (c < 0x20) { char b[8]; snprintf(b, sizeof b, "\\u%04x", c); o += b; }
            else o += (char)c;
        }
    }
    return o + "\"";
}
