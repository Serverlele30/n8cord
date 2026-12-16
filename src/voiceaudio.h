#ifndef VOICEAUDIO_H
#define VOICEAUDIO_H

#include <QObject>
#include <QIODevice>
#include <QByteArray>
#include <QTime>
#include <QTimer>
#include "adpcm.h"
#include "nativespeaker.h"

class Link;
// Audio-Klassen direkt einbinden (im Symbian-SDK 4.7.4 liegen sie im globalen Namensraum)
#include <QAudioInput>
#include <QAudioOutput>

// Puffer zwischen Netz und Lautsprecher (Pull-Modus: der Lautsprecher holt sich die Daten).
// Liefert immer volle Blöcke, bei Lücken Stille – so bleibt die Ausgabe stabil offen.
class JitterBuffer : public QIODevice
{
    Q_OBJECT
public:
    explicit JitterBuffer(QObject *parent = 0);
    void setRate(int rate) { m_rate = rate; }
    void push(const QByteArray &pcm, bool start);
    void endOfTalk() { m_ending = true; }
    void clearAll();
    int bufferedMs() const { return m_rate ? m_buf.size() * 1000 / (m_rate * 2) : 0; }
    bool isSequential() const { return true; }
    qint64 bytesAvailable() const { return 1 << 20; }
    int level() const { return m_level; }
    void setGain(int percent) { m_gain = percent; }
    QTime lastSound;            // wann zuletzt echter Ton kam (für Halbduplex)
protected:
    qint64 readData(char *data, qint64 maxlen);
    qint64 writeData(const char *, qint64) { return -1; }
private:
    QByteArray m_buf;
    int m_rate;
    bool m_playing;
    bool m_ending;
    int m_level;
    int m_gain;
};

// Ton für Sprachkanäle: Mikrofon -> ADPCM -> Server, Server -> ADPCM -> Lautsprecher.
class VoiceAudio : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool running READ running NOTIFY changed)
    Q_PROPERTY(bool transmitting READ transmitting NOTIFY txChanged)
    Q_PROPERTY(int micLevel READ micLevel NOTIFY levels)
    Q_PROPERTY(int outLevel READ outLevel NOTIFY levels)
    Q_PROPERTY(int rate READ rate CONSTANT)
    Q_PROPERTY(bool micMuted READ micMuted WRITE setMicMuted NOTIFY changed)
    Q_PROPERTY(bool pushToTalk READ pushToTalk WRITE setPushToTalk NOTIFY changed)
    Q_PROPERTY(bool halfDuplex READ halfDuplex WRITE setHalfDuplex NOTIFY changed)
    Q_PROPERTY(int sensitivity READ sensitivity WRITE setSensitivity NOTIFY changed)
    Q_PROPERTY(int volume READ volume WRITE setVolume NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
    Q_PROPERTY(int micGain READ micGain WRITE setMicGain NOTIFY changed)
    Q_PROPERTY(bool loudspeaker READ loudspeaker WRITE setLoudspeaker NOTIFY changed)
public:
    VoiceAudio(Link *link, QObject *parent = 0);
    ~VoiceAudio();

    bool running() const { return m_out != 0 || m_native.running(); }
    bool transmitting() const { return m_tx; }
    int micLevel() const { return m_micLevel; }
    int outLevel() const { return m_jb.level(); }
    int rate() const { return 16000; }
    bool micMuted() const { return m_muted; }
    void setMicMuted(bool m);
    bool pushToTalk() const { return m_ptt; }
    void setPushToTalk(bool p) { m_ptt = p; emit changed(); }
    bool halfDuplex() const { return m_half; }
    void setHalfDuplex(bool h) { m_half = h; emit changed(); }
    int sensitivity() const { return m_sens; }
    void setSensitivity(int s) { m_sens = qBound(1, s, 10); emit changed(); }
    int volume() const { return m_volume; }
    void setVolume(int v) { m_volume = qBound(20, v, 300); m_jb.setGain(m_volume); emit changed(); }
    QString error() const { return m_error; }
    int micGain() const { return m_micGain; }
    void setMicGain(int g) { m_micGain = qBound(100, g, 800); emit changed(); }
    bool loudspeaker() const { return m_loud; }
    void setLoudspeaker(bool l) { m_loud = l; m_native.setLoud(l); emit changed(); }

    Q_INVOKABLE bool start();       // Lautsprecher + Mikrofon an
    Q_INVOKABLE void stop();
    Q_INVOKABLE void talk(bool pressed);   // Drücken-zum-Sprechen

signals:
    void changed();
    void txChanged();
    void levels();

private slots:
    void gotAudio(const QByteArray &pkt);
    void micData();
    void tick();

private:
    bool startMic();
    void processFrame(const short *s, int n);
    void sendBatch(int flags);
    void setTx(bool on);

    Link *m_link;
    JitterBuffer m_jb;
    QAudioOutput *m_out;
    NativeSpeaker m_native;
    int m_micGain;
    bool m_loud;
    int m_agc;                  // automatische Verstärkung in Prozent (zusätzlich)
    QAudioInput *m_in;
    QIODevice *m_inDev;
    QByteArray m_inBuf;
    QByteArray m_batch;         // PCM, das als nächstes Paket rausgeht
    AdpcmState m_enc;
    int m_inRate;
    int m_seq;
    bool m_tx;
    bool m_muted, m_ptt, m_pttDown, m_half;
    int m_sens;
    int m_volume;
    int m_micLevel;
    int m_hang;                 // restliche Nachlauf-Blöcke nach Sprechpause
    QByteArray m_pre;           // ein Block Vorlauf (Wortanfang nicht abschneiden)
    QTimer m_levelTimer;
    QString m_error;
};

#endif
