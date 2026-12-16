// VORLAGE ohne echte Schlüssel. Echte src/serverkey.h erzeugt server/tools/genkeys.js
// (sie steht in .gitignore und gehört NICHT ins Repo).
// Neue Schlüssel: node tools/genkeys.js (im Server-Ordner), dann App neu bauen.
#ifndef SERVERKEY_H
#define SERVERKEY_H

// Öffentlicher Schlüssel von n8-discord (fest eingebaut = Schutz gegen Man-in-the-Middle)
static const unsigned char N8C_SERVER_PK[32] = {
    0 /* 32 Bytes – mit server/tools/genkeys.js erzeugen */
};

// Kopplungswort: Ein neues N8 meldet sich damit beim ersten Verbinden an.
#define N8C_PAIR_WORD "BITTE-MIT-GENKEYS-ERZEUGEN"

// Server (feste IP, kein DNS nötig). Überschreibbar mit E:\N8Cord\server.txt ("host:port").
#define N8C_SERVER_HOST "45.129.183.3"
#define N8C_SERVER_PORT 8571

#endif
