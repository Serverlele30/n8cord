// n8proto – verschlüsselter Kanal N8 <-> n8-discord (aus N8MSG übernommen, Kennung N8D1)
// Reines C++03 ohne Qt, damit es auch am PC gegen den Hub getestet werden kann.
// Beschreibung des Protokolls: server/lib/proto.js (Kopfkommentar).
#ifndef N8PROTO_H
#define N8PROTO_H

#include <string>

namespace n8m {

typedef unsigned char u8;
typedef unsigned long long u64;

// Zufall aus dem System-RNG (Symbian: TRandom, PC: /dev/urandom). false = kein Zufall verfügbar.
bool randomBytes(u8 *out, unsigned long n);

struct KeyPair {
    u8 pk[32];
    u8 sk[32];
    bool generate();                      // neues Schlüsselpaar
    void fromSecret(const u8 sk32[32]);   // pk aus sk berechnen
};

// Pairing-Wort -> 32 Byte (SHA512, erste 32 Byte), leer -> 32 Nullbytes
void pairToken(const std::string &word, u8 out[32]);

// Text-Felder: \\ \t \n escapen / zurück
std::string esc(const std::string &s);
std::string unesc(const std::string &s);

std::string toHex(const u8 *p, unsigned n);
bool fromHex(const std::string &hex, u8 *out, unsigned n);

class Session {
public:
    Session();
    // Klartext -> verschlüsselter Block (ohne Längenpräfix)
    std::string seal(const std::string &plain);
    // Block -> Klartext. false = manipuliert/falsche Reihenfolge -> Verbindung trennen
    bool open(const std::string &box, std::string &plain);
    void setKeys(const u8 tx[32], const u8 rx[32]);
    void wipe();
private:
    u8 m_tx[32], m_rx[32];
    u64 m_txCtr, m_rxCtr;
};

class ClientHandshake {
public:
    ClientHandshake(const u8 serverPk[32], const KeyPair &client, const u8 pair[32]);
    ~ClientHandshake();
    // Erster Block an den Server. Leer = kein Zufall verfügbar.
    std::string hello(u64 unixTime, unsigned short version);
    // Antwort des Servers prüfen; bei Erfolg Session + WELCOME-Text liefern.
    bool finish(const std::string &reply, Session &session, std::string &welcome);
private:
    u8 m_spk[32];
    KeyPair m_client;
    KeyPair m_eph;
    u8 m_pair[32];
};

// Längenpräfix (4 Byte BE)
std::string frame(const std::string &payload);
// Nimmt aus buf einen vollständigen Block, sonst false. tooBig = Fehler.
bool takeFrame(std::string &buf, std::string &payload, bool &tooBig);

} // namespace n8m

#endif
