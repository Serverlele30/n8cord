// IMA-ADPCM mono für die Sprache N8 <-> Server (gleiches Format wie server/lib/audio.js)
// Paket: flags(1) rate/1000(1) seq(2 BE) pred(2 LE) index(1) n(2 BE) + n/2 Bytes
#ifndef ADPCM_H
#define ADPCM_H

#include <QByteArray>

struct AdpcmState {
    int pred;
    int index;
    AdpcmState() : pred(0), index(0) {}
};

namespace Adpcm {
enum { FlagStart = 1, FlagEnd = 2 };
// pcm: n Abtastwerte (16 bit mono), n gerade
QByteArray encode(AdpcmState &st, const short *pcm, int n, int rate, int seq, int flags);
// Gibt die Abtastwerte zurück (leer bei Fehler); flags/rate/seq werden gesetzt
QByteArray decode(const QByteArray &pkt, int *flags, int *rate, int *seq);
}

#endif
