#include "adpcm.h"

static const short STEPS[89] = {
    7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118,
    130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060,
    1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484,
    7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767 };
static const signed char IDX[16] = { -1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8 };

static inline void clamp(AdpcmState &st)
{
    if (st.pred > 32767) st.pred = 32767; else if (st.pred < -32768) st.pred = -32768;
    if (st.index < 0) st.index = 0; else if (st.index > 88) st.index = 88;
}

static inline int encodeSample(AdpcmState &st, int s)
{
    int step = STEPS[st.index];
    int diff = s - st.pred;
    int code = 0;
    if (diff < 0) { code = 8; diff = -diff; }
    int delta = step >> 3;
    if (diff >= step) { code |= 4; diff -= step; delta += step; }
    if (diff >= (step >> 1)) { code |= 2; diff -= step >> 1; delta += step >> 1; }
    if (diff >= (step >> 2)) { code |= 1; delta += step >> 2; }
    st.pred += (code & 8) ? -delta : delta;
    st.index += IDX[code];
    clamp(st);
    return code;
}

static inline int decodeSample(AdpcmState &st, int code)
{
    int step = STEPS[st.index];
    int delta = step >> 3;
    if (code & 4) delta += step;
    if (code & 2) delta += step >> 1;
    if (code & 1) delta += step >> 2;
    st.pred += (code & 8) ? -delta : delta;
    st.index += IDX[code];
    clamp(st);
    return st.pred;
}

QByteArray Adpcm::encode(AdpcmState &st, const short *pcm, int n, int rate, int seq, int flags)
{
    n &= ~1;
    QByteArray out(9 + n / 2, 0);
    unsigned char *o = (unsigned char *)out.data();
    o[0] = (unsigned char)flags;
    o[1] = (unsigned char)(rate / 1000);
    o[2] = (unsigned char)((seq >> 8) & 0xff);
    o[3] = (unsigned char)(seq & 0xff);
    unsigned short p = (unsigned short)(short)st.pred;
    o[4] = (unsigned char)(p & 0xff);
    o[5] = (unsigned char)(p >> 8);
    o[6] = (unsigned char)st.index;
    o[7] = (unsigned char)((n >> 8) & 0xff);
    o[8] = (unsigned char)(n & 0xff);
    for (int i = 0; i < n; i += 2) {
        int a = encodeSample(st, pcm[i]);
        int b = encodeSample(st, pcm[i + 1]);
        o[9 + i / 2] = (unsigned char)(a | (b << 4));
    }
    return out;
}

QByteArray Adpcm::decode(const QByteArray &pkt, int *flags, int *rate, int *seq)
{
    if (pkt.size() < 9)
        return QByteArray();
    const unsigned char *b = (const unsigned char *)pkt.constData();
    if (flags) *flags = b[0];
    if (rate) *rate = b[1] * 1000;
    if (seq) *seq = (b[2] << 8) | b[3];
    AdpcmState st;
    st.pred = (short)(unsigned short)(b[4] | (b[5] << 8));
    st.index = b[6] > 88 ? 88 : b[6];
    int n = (b[7] << 8) | b[8];
    int maxN = (pkt.size() - 9) * 2;
    if (n > maxN) n = maxN;
    QByteArray out(n * 2, 0);
    short *o = (short *)out.data();
    for (int i = 0; i < n; i += 2) {
        int v = b[9 + i / 2];
        o[i] = (short)decodeSample(st, v & 15);
        if (i + 1 < n) o[i + 1] = (short)decodeSample(st, v >> 4);
    }
    return out;
}
