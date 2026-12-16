#!/usr/bin/env node
'use strict';
// Neue Schlüssel für Server UND App erzeugen:
//   node tools/genkeys.js            -> keys/server.key, keys/pair.txt, ../src/serverkey.h
// Danach: Server-Ordner neu hochladen + install.sh, App neu bauen. Altes N8 muss neu gekoppelt werden.
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const nacl = require('tweetnacl');
const host = process.argv[2] || '45.129.183.3';
const port = parseInt(process.argv[3] || '8571', 10);
const dir = path.join(__dirname, '..', 'keys');
fs.mkdirSync(dir, { recursive: true });
const sk = crypto.randomBytes(32);
const pk = Buffer.from(nacl.scalarMult.base(sk));
const words = ['amsel', 'birke', 'dachs', 'eiche', 'fuchs', 'hasel', 'igel', 'kiefer', 'linde', 'marder', 'otter', 'reh', 'specht', 'tanne', 'ulme', 'wiesel'];
const pair = [0, 1, 2].map(() => words[crypto.randomInt(words.length)]).join('-') + '-' + crypto.randomBytes(6).toString('hex');
fs.writeFileSync(path.join(dir, 'server.key'), sk, { mode: 0o600 });
fs.writeFileSync(path.join(dir, 'pair.txt'), pair + '\n', { mode: 0o600 });
const hex = (b) => [...b].map((x) => '0x' + x.toString(16).padStart(2, '0'));
const rows = [hex(pk.subarray(0, 16)).join(', '), hex(pk.subarray(16)).join(', ')];
const h = `// Von server/tools/genkeys.js erzeugt – passt zu server/keys/server.key und pair.txt.
// Neue Schlüssel: node tools/genkeys.js (im Server-Ordner), dann App neu bauen.
#ifndef SERVERKEY_H
#define SERVERKEY_H

// Öffentlicher Schlüssel von n8-discord (fest eingebaut = Schutz gegen Man-in-the-Middle)
static const unsigned char N8C_SERVER_PK[32] = {
    ${rows[0]},
    ${rows[1]}
};

// Kopplungswort: Ein neues N8 meldet sich damit beim ersten Verbinden an.
#define N8C_PAIR_WORD "${pair}"

// Server (feste IP, kein DNS nötig). Überschreibbar mit E:\\N8Cord\\server.txt ("host:port").
#define N8C_SERVER_HOST "${host}"
#define N8C_SERVER_PORT ${port}

#endif
`;
fs.writeFileSync(path.join(__dirname, '..', '..', 'src', 'serverkey.h'), h);
console.log('Schlüssel erzeugt. Server-Schlüssel (öffentlich): ' + pk.toString('hex'));
