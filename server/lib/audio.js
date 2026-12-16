'use strict';
// Sprach-Pakete zwischen N8 und Server: IMA-ADPCM mono (4 bit/Abtastwert).
//
// Paket (nach dem Art-Byte 'A'):
//   flags(1)  bit0 = Anfang (Puffer zurücksetzen), bit1 = Ende (Sprechen vorbei)
//   rate(1)   Abtastrate / 1000 (8 oder 16)
//   seq(2, BE)
//   pred(2, LE, signed) | index(1) | n(2, BE) = Anzahl Abtastwerte
//   n/2 Bytes: je Byte zwei Werte, niedriges Nibble zuerst
// Das N8 nutzt denselben Code (src/adpcm.cpp).

const STEPS = [
  7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118,
  130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060,
  1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484,
  7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767];
const IDX = [-1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8];

class AdpcmState {
  constructor() { this.pred = 0; this.index = 0; }
}

function encodeSample(st, s) {
  const step = STEPS[st.index];
  let diff = s - st.pred;
  let code = 0;
  if (diff < 0) { code = 8; diff = -diff; }
  let delta = step >> 3;
  if (diff >= step) { code |= 4; diff -= step; delta += step; }
  if (diff >= step >> 1) { code |= 2; diff -= step >> 1; delta += step >> 1; }
  if (diff >= step >> 2) { code |= 1; delta += step >> 2; }
  st.pred += (code & 8) ? -delta : delta;
  if (st.pred > 32767) st.pred = 32767; else if (st.pred < -32768) st.pred = -32768;
  st.index += IDX[code];
  if (st.index < 0) st.index = 0; else if (st.index > 88) st.index = 88;
  return code;
}

function decodeSample(st, code) {
  const step = STEPS[st.index];
  let delta = step >> 3;
  if (code & 4) delta += step;
  if (code & 2) delta += step >> 1;
  if (code & 1) delta += step >> 2;
  st.pred += (code & 8) ? -delta : delta;
  if (st.pred > 32767) st.pred = 32767; else if (st.pred < -32768) st.pred = -32768;
  st.index += IDX[code];
  if (st.index < 0) st.index = 0; else if (st.index > 88) st.index = 88;
  return st.pred;
}

// pcm: Int16Array (mono). Gibt das Paket ohne Art-Byte zurück.
function encodePacket(st, pcm, rate, seq, flags) {
  const n = pcm.length & ~1;
  const out = Buffer.alloc(9 + (n >> 1));
  out[0] = flags & 0xff;
  out[1] = Math.round(rate / 1000);
  out.writeUInt16BE(seq & 0xffff, 2);
  out.writeInt16LE(st.pred, 4);
  out[6] = st.index;
  out.writeUInt16BE(n, 7);
  for (let i = 0; i < n; i += 2) {
    const a = encodeSample(st, pcm[i]);
    const b = encodeSample(st, pcm[i + 1]);
    out[9 + (i >> 1)] = a | (b << 4);
  }
  return out;
}

// Gibt {flags, rate, seq, pcm: Int16Array} zurück oder null
function decodePacket(buf) {
  if (buf.length < 9) return null;
  const flags = buf[0];
  const rate = buf[1] * 1000;
  const seq = buf.readUInt16BE(2);
  const st = new AdpcmState();
  st.pred = buf.readInt16LE(4);
  st.index = Math.min(88, buf[6]);
  let n = buf.readUInt16BE(7);
  n = Math.min(n, (buf.length - 9) * 2);
  const pcm = new Int16Array(n);
  for (let i = 0; i < n; i += 2) {
    const b = buf[9 + (i >> 1)];
    pcm[i] = decodeSample(st, b & 15);
    if (i + 1 < n) pcm[i + 1] = decodeSample(st, b >> 4);
  }
  return { flags, rate, seq, pcm };
}

// 48 kHz Stereo (Int16 verschränkt) -> mono mit Rate 'rate' (16000 oder 8000).
// Tiefpass durch Mittelwert über das Dezimationsfenster (reicht für Sprache).
function downmix48(stereo, rate) {
  const f = Math.round(48000 / rate);
  const frames = stereo.length >> 1;
  const out = new Int16Array(Math.floor(frames / f));
  for (let o = 0, i = 0; o < out.length; o++) {
    let sum = 0;
    for (let k = 0; k < f; k++, i++) sum += stereo[2 * i] + stereo[2 * i + 1];
    out[o] = Math.max(-32768, Math.min(32767, Math.round(sum / (2 * f))));
  }
  return out;
}

// Mono mit beliebiger Rate -> 48 kHz Stereo, linear interpoliert. Hält den Zustand zwischen Aufrufen.
class Upsampler {
  constructor(rate) { this.rate = rate; this.pos = 0; this.last = 0; }
  // gibt Int16Array (Stereo verschränkt) zurück
  push(mono) {
    const step = this.rate / 48000;
    const res = [];
    // pos läuft über [-1 .. n-1], -1 = letzter Wert des vorigen Blocks
    let pos = this.pos;
    const n = mono.length;
    while (pos < n - 1 + 1e-9 && n > 0) {
      const i = Math.floor(pos);
      const fr = pos - i;
      const a = i < 0 ? this.last : mono[i];
      const b = i + 1 < n ? mono[i + 1] : mono[n - 1];
      const v = Math.round(a + (b - a) * fr);
      res.push(v, v);
      pos += step;
    }
    if (n > 0) { this.last = mono[n - 1]; this.pos = pos - n; }
    return Int16Array.from(res);
  }
}

module.exports = { AdpcmState, encodePacket, decodePacket, downmix48, Upsampler, encodeSample, decodeSample };
