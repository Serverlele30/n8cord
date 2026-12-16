#include "voiceaudio.h"
#include "link.h"
#include <QAudioDeviceInfo>
#include <QAudioFormat>
#include <QAudioInput>
#include <QAudioOutput>
#include <QVarLengthArray>
#include <string.h>
#include <math.h>

static const int JB_MAX_MS = 400;     // mehr Rückstand wird verworfen
static const int JB_START_MS = 80;    // so viel puffern, bevor die Wiedergabe beginnt

// ------------------------------------------------------------------ JitterBuffer

JitterBuffer::JitterBuffer(QObject *parent)
    : QIODevice(parent), m_rate(16000), m_playing(false), m_ending(false), m_level(0), m_gain(100)
{
}

void JitterBuffer::clearAll()
{
    m_buf.clear();
    m_playing = false;
    m_ending = false;
}

void JitterBuffer::push(const QByteArray &pcm, bool start)
{
    if (start) m_ending = false;
    if (m_gain != 100) {
        QByteArray g(pcm);
        short *s = (short *)g.data();
        int n = g.size() / 2;
        for (int i = 0; i < n; ++i) {
            int v = s[i] * m_gain / 100;
            s[i] = (short)(v > 32767 ? 32767 : v < -32768 ? -32768 : v);
        }
        m_buf.append(g);
    } else {
        m_buf.append(pcm);
    }
    int maxBytes = m_rate * 2 * JB_MAX_MS / 1000;
    if (m_buf.size() > maxBytes)
        m_buf.remove(0, m_buf.size() - maxBytes / 2);   // auf halben Puffer kürzen, Verzögerung abbauen
    lastSound.start();
}

qint64 JitterBuffer::readData(char *data, qint64 maxlen)
{
    maxlen &= ~1;
    int startBytes = m_rate * 2 * JB_START_MS / 1000;
    if (!m_playing && (m_buf.size() >= startBytes || (m_ending && !m_buf.isEmpty())))
        m_playing = true;
    qint64 n = 0;
    if (m_playing) {
        n = qMin<qint64>(maxlen, m_buf.size());
        memcpy(data, m_buf.constData(), (size_t)n);
        m_buf.remove(0, (int)n);
        if (m_buf.isEmpty()) m_playing = false;     // Lücke -> neu puffern
    }
    if (n < maxlen)
        memset(data + n, 0, (size_t)(maxlen - n));
    // Pegel für die Anzeige
    const short *s = (const short *)data;
    int peak = 0;
    for (qint64 i = 0; i < n / 2; i += 4) { int v = s[i] < 0 ? -s[i] : s[i]; if (v > peak) peak = v; }
    m_level = peak * 100 / 32768;
    return maxlen;
}

// ------------------------------------------------------------------ VoiceAudio

VoiceAudio::VoiceAudio(Link *link, QObject *parent)
    : QObject(parent), m_link(link), m_jb(this), m_out(0), m_native(this), m_micGain(300), m_loud(true), m_agc(100), m_in(0), m_inDev(0), m_inRate(16000), m_seq(0),
      m_tx(false), m_muted(false), m_ptt(false), m_pttDown(false), m_half(true), m_sens(5), m_volume(100),
      m_micLevel(0), m_hang(0)
{
    connect(m_link, SIGNAL(audio(QByteArray)), this, SLOT(gotAudio(QByteArray)));
    m_levelTimer.setInterval(150);
    connect(&m_levelTimer, SIGNAL(timeout()), this, SLOT(tick()));
}

VoiceAudio::~VoiceAudio()
{
    stop();
}

static QAudioFormat pcmFormat(int rate)
{
    QAudioFormat fmt;
#if QT_VERSION >= 0x050000
    fmt.setSampleRate(rate);
    fmt.setChannelCount(1);
#else
    fmt.setFrequency(rate);
    fmt.setChannels(1);
#endif
    fmt.setSampleSize(16);
    fmt.setCodec("audio/pcm");
    fmt.setByteOrder(QAudioFormat::LittleEndian);
    fmt.setSampleType(QAudioFormat::SignedInt);
    return fmt;
}

static int fmtRate(const QAudioFormat &f)
{
#if QT_VERSION >= 0x050000
    return f.sampleRate();
#else
    return f.frequency();
#endif
}

static int fmtChannels(const QAudioFormat &f)
{
#if QT_VERSION >= 0x050000
    return f.channelCount();
#else
    return f.channels();
#endif
}

bool VoiceAudio::start()
{
    if (m_out || m_native.running())
        return true;
    m_error.clear();
    m_jb.setRate(16000);
    m_jb.setGain(m_volume);
    m_jb.clearAll();
    if (!m_jb.isOpen())
        m_jb.open(QIODevice::ReadOnly);
    if (m_native.start(&m_jb, m_loud)) {
        qDebug("Sprache: Ausgabe über Symbian (%s)", m_loud ? "Lautsprecher" : "Hörmuschel");
        if (!m_muted)
            startMic();
        m_levelTimer.start();
        emit changed();
        return true;
    }
    QAudioDeviceInfo outDev = QAudioDeviceInfo::defaultOutputDevice();
    QAudioFormat fmt = pcmFormat(16000);
    if (!outDev.isFormatSupported(fmt)) {
        qWarning("Lautsprecher: 16 kHz nicht unterstützt – nehme es trotzdem");
    }
    m_jb.setRate(16000);
    m_jb.setGain(m_volume);
    m_jb.clearAll();
    if (!m_jb.isOpen())
        m_jb.open(QIODevice::ReadOnly);
    m_out = new QAudioOutput(outDev, fmt, this);
    m_out->setBufferSize(16000 * 2 * 120 / 1000);      // 120 ms
    m_out->start(&m_jb);
    if (m_out->error() != QAudio::NoError) {
        m_error = QString::fromUtf8("Lautsprecher lässt sich nicht öffnen");
        qWarning("Lautsprecher-Fehler %d", (int)m_out->error());
    }
    qDebug("Sprache: Lautsprecher an (Puffer %d Bytes)", m_out->bufferSize());
    if (!m_muted)
        startMic();
    m_levelTimer.start();
    emit changed();
    return true;
}

bool VoiceAudio::startMic()
{
    if (m_in)
        return true;
    QAudioDeviceInfo dev = QAudioDeviceInfo::defaultInputDevice();
    if (dev.isNull()) {
        m_error = QString::fromUtf8("Kein Mikrofon gefunden");
        return false;
    }
    QAudioFormat fmt = pcmFormat(16000);
    if (!dev.isFormatSupported(fmt)) {
        fmt = pcmFormat(8000);
        if (!dev.isFormatSupported(fmt))
            fmt = dev.nearestFormat(pcmFormat(16000));
    }
    m_inRate = fmtRate(fmt);
    if (fmt.sampleSize() != 16 || fmtChannels(fmt) != 1 || (m_inRate != 8000 && m_inRate != 16000)) {
        m_error = QString::fromUtf8("Mikrofon-Format nicht möglich");
        qWarning("Mikrofon: kein 8/16-kHz-Mono-PCM (%d Hz, %d Kanäle)", m_inRate, fmtChannels(fmt));
        return false;
    }
    m_in = new QAudioInput(dev, fmt, this);
    m_in->setBufferSize(m_inRate * 2 * 60 / 1000);
    m_inDev = m_in->start();
    if (!m_inDev) {
        m_error = QString::fromUtf8("Mikrofon lässt sich nicht öffnen");
        delete m_in;
        m_in = 0;
        return false;
    }
    connect(m_inDev, SIGNAL(readyRead()), this, SLOT(micData()));
    m_enc = AdpcmState();
    m_inBuf.clear();
    m_batch.clear();
    qDebug("Sprache: Mikrofon an (%d Hz)", m_inRate);
    return true;
}

void VoiceAudio::stop()
{
    m_levelTimer.stop();
    setTx(false);
    if (m_in) {
        m_in->stop();
        delete m_in;
        m_in = 0;
        m_inDev = 0;
    }
    if (m_out) {
        m_out->stop();
        delete m_out;
        m_out = 0;
    }
    m_native.stop();
    m_jb.clearAll();
    m_micLevel = 0;
    emit changed();
}

void VoiceAudio::setMicMuted(bool m)
{
    if (m_muted == m)
        return;
    m_muted = m;
    if (m) {
        setTx(false);
        if (m_in) { m_in->stop(); delete m_in; m_in = 0; m_inDev = 0; }   // Mikrofon wirklich aus
        m_micLevel = 0;
    } else if (running()) {
        startMic();
    }
    emit changed();
}

void VoiceAudio::talk(bool pressed)
{
    m_pttDown = pressed;
    if (!pressed && m_ptt)
        setTx(false);
}

void VoiceAudio::gotAudio(const QByteArray &pkt)
{
    if (!running())
        return;
    int flags = 0, rate = 0, seq = 0;
    QByteArray pcm = Adpcm::decode(pkt, &flags, &rate, &seq);
    if (rate != 16000 && rate != 8000)
        return;
    if (rate == 8000) {
        // auf 16 kHz verdoppeln (Lautsprecher läuft fest mit 16 kHz)
        QByteArray up(pcm.size() * 2, 0);
        const short *s = (const short *)pcm.constData();
        short *o = (short *)up.data();
        int n = pcm.size() / 2;
        for (int i = 0; i < n; ++i) {
            int next = i + 1 < n ? s[i + 1] : s[i];
            o[2 * i] = s[i];
            o[2 * i + 1] = (short)((s[i] + next) / 2);
        }
        pcm = up;
    }
    if (!pcm.isEmpty())
        m_jb.push(pcm, flags & Adpcm::FlagStart);
    if (flags & Adpcm::FlagEnd)
        m_jb.endOfTalk();
}

void VoiceAudio::micData()
{
    if (!m_inDev)
        return;
    m_inBuf.append(m_inDev->readAll());
    int frameBytes = m_inRate / 50 * 2;     // 20 ms
    int off = 0;
    while (m_inBuf.size() - off >= frameBytes) {
        processFrame((const short *)(m_inBuf.constData() + off), frameBytes / 2);
        off += frameBytes;
    }
    if (off) m_inBuf.remove(0, off);
}

void VoiceAudio::processFrame(const short *raw, int n)
{
    // Verstärkung: eingestellter Wert × automatische Anpassung, weicher Begrenzer gegen Übersteuern.
    // Das N8-Mikro liefert sehr leise (RMS beim Sprechen oft nur 300–1500).
    double rsum = 0;
    for (int i = 0; i < n; ++i) rsum += (double)raw[i] * raw[i];
    int rawRms = (int)sqrt(rsum / (n ? n : 1));
    int g = m_micGain * m_agc / 100;           // Prozent
    QVarLengthArray<short, 640> buf(n);
    short *s = buf.data();
    for (int i = 0; i < n; ++i) {
        int v = raw[i] * g / 100;
        if (v > 24000) v = 24000 + (v - 24000) / 4;       // weich begrenzen
        else if (v < -24000) v = -24000 + (v + 24000) / 4;
        s[i] = (short)(v > 32767 ? 32767 : v < -32768 ? -32768 : v);
    }
    double sum = 0;
    for (int i = 0; i < n; ++i) sum += (double)s[i] * s[i];
    int rms = (int)sqrt(sum / (n ? n : 1));
    m_micLevel = qMin(100, rms * 100 / 6000);
    // Automatik: beim Sprechen auf etwa RMS 4000 ziehen (zwischen 50 % und 200 %), langsam anpassen
    if (rms > 600) {
        int want = qBound(50, 4000 * m_agc / qMax(rms, 1), 200);
        m_agc += (want - m_agc) / 8;
    }

    bool want;
    if (m_muted) {
        want = false;
    } else if (m_ptt) {
        want = m_pttDown;
    } else {
        // Schwelle: Empfindlichkeit 10 = sehr leise reicht, 1 = laut sprechen
        int threshold = 150 + (10 - m_sens) * 120;
        bool voice = rawRms * m_micGain / 100 > threshold;
        // Halbduplex: solange andere sprechen, Mikrofon zu (gegen Echo über den Lautsprecher)
        bool othersTalking = m_half && m_jb.lastSound.isValid() && m_jb.lastSound.elapsed() < 250;
        if (voice && !othersTalking) m_hang = 20;          // 400 ms Nachlauf
        want = m_hang > 0 && !othersTalking;
        if (m_hang > 0) --m_hang;
    }

    QByteArray frame((const char *)s, n * 2);
    if (!want) {
        if (m_tx) {
            sendBatch(Adpcm::FlagEnd);
            setTx(false);
        }
        m_pre = frame;
        return;
    }
    if (!m_tx) {
        setTx(true);
        m_enc = AdpcmState();
        m_batch = m_pre;            // Wortanfang mitnehmen
        m_pre.clear();
        m_batch.append(frame);
        sendBatch(Adpcm::FlagStart);
        return;
    }
    m_batch.append(frame);
    if (m_batch.size() >= m_inRate / 25 * 2)     // 40 ms pro Paket
        sendBatch(0);
}

void VoiceAudio::sendBatch(int flags)
{
    // Netz staut sich -> lieber Ton verwerfen als Verzögerung aufbauen
    if (m_link->pendingBytes() > 6000 && !(flags & Adpcm::FlagEnd)) {
        m_batch.clear();
        return;
    }
    QByteArray pkt = Adpcm::encode(m_enc, (const short *)m_batch.constData(), m_batch.size() / 2, m_inRate, m_seq++, flags);
    m_batch.clear();
    m_link->sendAudio(pkt);
}

void VoiceAudio::setTx(bool on)
{
    if (m_tx == on)
        return;
    m_tx = on;
    emit txChanged();
}

void VoiceAudio::tick()
{
    emit levels();
}
