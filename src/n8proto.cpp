#include "n8proto.h"
#include <string.h>

extern "C" {
#include "tweetnacl.h"
}

namespace n8m {

static const unsigned MAX_FRAME = 4u << 20;   // 4 MB, wie der Server

static void wipe(void *p, unsigned n)
{
    volatile u8 *v = (volatile u8 *)p;
    while (n--) *v++ = 0;
}

static void putU64(u8 *p, u64 v)
{
    for (int i = 7; i >= 0; --i) { p[i] = (u8)(v & 0xff); v >>= 8; }
}

bool KeyPair::generate()
{
    if (!randomBytes(sk, 32))
        return false;
    crypto_scalarmult_base(pk, sk);
    return true;
}

void KeyPair::fromSecret(const u8 sk32[32])
{
    memcpy(sk, sk32, 32);
    crypto_scalarmult_base(pk, sk);
}

void pairToken(const std::string &word, u8 out[32])
{
    // wie der Hub: Leerzeichen am Rand weg, Kleinbuchstaben (QR-Code ist in Großbuchstaben)
    size_t a = word.find_first_not_of(" \t\r\n");
    size_t b = word.find_last_not_of(" \t\r\n");
    if (a == std::string::npos) { memset(out, 0, 32); return; }
    std::string w = word.substr(a, b - a + 1);
    for (size_t i = 0; i < w.size(); ++i)
        if (w[i] >= 'A' && w[i] <= 'Z') w[i] = (char)(w[i] - 'A' + 'a');
    u8 h[64];
    crypto_hash(h, (const u8 *)w.data(), w.size());
    memcpy(out, h, 32);
}

std::string esc(const std::string &s)
{
    std::string o;
    o.reserve(s.size() + 8);
    for (size_t i = 0; i < s.size(); ++i) {
        char c = s[i];
        if (c == '\\') o += "\\\\";
        else if (c == '\t') o += "\\t";
        else if (c == '\n') o += "\\n";
        else if (c == '\r') ;
        else o += c;
    }
    return o;
}

std::string unesc(const std::string &s)
{
    std::string o;
    o.reserve(s.size());
    for (size_t i = 0; i < s.size(); ++i) {
        if (s[i] == '\\' && i + 1 < s.size()) {
            char n = s[++i];
            o += (n == 't') ? '\t' : (n == 'n') ? '\n' : n;
        } else {
            o += s[i];
        }
    }
    return o;
}

std::string toHex(const u8 *p, unsigned n)
{
    static const char *d = "0123456789abcdef";
    std::string o;
    for (unsigned i = 0; i < n; ++i) { o += d[p[i] >> 4]; o += d[p[i] & 15]; }
    return o;
}

static int hexv(char c)
{
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

bool fromHex(const std::string &hex, u8 *out, unsigned n)
{
    if (hex.size() < n * 2) return false;
    for (unsigned i = 0; i < n; ++i) {
        int a = hexv(hex[2 * i]), b = hexv(hex[2 * i + 1]);
        if (a < 0 || b < 0) return false;
        out[i] = (u8)(a * 16 + b);
    }
    return true;
}

// ------------------------------------------------------------ secretbox-Helfer
// TweetNaCl will 32 Nullbytes vor dem Klartext und liefert 16 Nullbytes vor dem Chiffrat.

static void makeNonce(u8 n[24], u64 ctr)
{
    memset(n, 0, 16);
    putU64(n + 16, ctr);
}

static std::string sbSeal(const std::string &plain, const u8 n[24], const u8 k[32])
{
    std::string m(32, '\0');
    m += plain;
    std::string c(m.size(), '\0');
    crypto_secretbox((u8 *)&c[0], (const u8 *)m.data(), m.size(), n, k);
    return c.substr(16);
}

static bool sbOpen(const std::string &box, const u8 n[24], const u8 k[32], std::string &plain)
{
    if (box.size() < 16) return false;
    std::string c(16, '\0');
    c += box;
    std::string m(c.size(), '\0');
    if (crypto_secretbox_open((u8 *)&m[0], (const u8 *)c.data(), c.size(), n, k) != 0)
        return false;
    plain = m.substr(32);
    return true;
}

// ------------------------------------------------------------ Session

Session::Session() : m_txCtr(0), m_rxCtr(0)
{
    memset(m_tx, 0, 32);
    memset(m_rx, 0, 32);
}

void Session::setKeys(const u8 tx[32], const u8 rx[32])
{
    memcpy(m_tx, tx, 32);
    memcpy(m_rx, rx, 32);
    m_txCtr = 0;
    m_rxCtr = 0;
}

void Session::wipe()
{
    n8m::wipe(m_tx, 32);
    n8m::wipe(m_rx, 32);
    m_txCtr = m_rxCtr = 0;
}

std::string Session::seal(const std::string &plain)
{
    u8 n[24];
    makeNonce(n, m_txCtr++);
    return sbSeal(plain, n, m_tx);
}

bool Session::open(const std::string &box, std::string &plain)
{
    u8 n[24];
    makeNonce(n, m_rxCtr);
    if (!sbOpen(box, n, m_rx, plain))
        return false;
    ++m_rxCtr;
    return true;
}

// ------------------------------------------------------------ Handshake

ClientHandshake::ClientHandshake(const u8 serverPk[32], const KeyPair &client, const u8 pair[32])
    : m_client(client)
{
    memcpy(m_spk, serverPk, 32);
    memcpy(m_pair, pair, 32);
    memset(&m_eph, 0, sizeof(m_eph));
}

ClientHandshake::~ClientHandshake()
{
    wipe(&m_eph, sizeof(m_eph));
    wipe(&m_client, sizeof(m_client));
}

std::string ClientHandshake::hello(u64 unixTime, unsigned short version)
{
    if (!m_eph.generate())
        return std::string();

    // P = c_spk | pair | ts | ver
    std::string p((const char *)m_client.pk, 32);
    p.append((const char *)m_pair, 32);
    u8 ts[8];
    putU64(ts, unixTime);
    p.append((const char *)ts, 8);
    p += (char)(version >> 8);
    p += (char)(version & 0xff);

    u8 k1[32];
    crypto_box_beforenm(k1, m_spk, m_eph.sk);
    u8 zn[24];
    memset(zn, 0, 24);
    std::string m(32, '\0');
    m += p;
    std::string c(m.size(), '\0');
    crypto_box_afternm((u8 *)&c[0], (const u8 *)m.data(), m.size(), zn, k1);
    wipe(k1, 32);

    std::string out("N8D1");
    out.append((const char *)m_eph.pk, 32);
    out += c.substr(16);
    return out;
}

bool ClientHandshake::finish(const std::string &reply, Session &session, std::string &welcome)
{
    if (reply.size() < 32 + 16)
        return false;
    const u8 *sEpk = (const u8 *)reply.data();

    u8 buf[8 + 32 * 5];
    memcpy(buf, "n8cord-1", 8);
    crypto_scalarmult(buf + 8, m_eph.sk, sEpk);        // dh1
    crypto_scalarmult(buf + 40, m_eph.sk, m_spk);      // dh2
    crypto_scalarmult(buf + 72, m_client.sk, sEpk);    // dh3
    memcpy(buf + 104, m_eph.pk, 32);
    memcpy(buf + 136, sEpk, 32);
    u8 K[64];
    crypto_hash(K, buf, sizeof(buf));
    wipe(buf, sizeof(buf));

    session.setKeys(K /* c2s */, K + 32 /* s2c */);
    wipe(K, 64);
    wipe(&m_eph, sizeof(m_eph));

    if (!session.open(reply.substr(32), welcome)) {
        session.wipe();
        return false;
    }
    return welcome.compare(0, 7, "WELCOME") == 0;
}

// ------------------------------------------------------------ Blöcke

std::string frame(const std::string &payload)
{
    unsigned n = (unsigned)payload.size();
    std::string o;
    o += (char)((n >> 24) & 0xff);
    o += (char)((n >> 16) & 0xff);
    o += (char)((n >> 8) & 0xff);
    o += (char)(n & 0xff);
    o += payload;
    return o;
}

bool takeFrame(std::string &buf, std::string &payload, bool &tooBig)
{
    tooBig = false;
    if (buf.size() < 4) return false;
    const u8 *p = (const u8 *)buf.data();
    unsigned n = ((unsigned)p[0] << 24) | ((unsigned)p[1] << 16) | ((unsigned)p[2] << 8) | p[3];
    if (n > MAX_FRAME) { tooBig = true; return false; }
    if (buf.size() < 4 + n) return false;
    payload = buf.substr(4, n);
    buf.erase(0, 4 + n);
    return true;
}

} // namespace n8m
