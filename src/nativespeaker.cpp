#include "nativespeaker.h"
#include <QIODevice>
#include <QString>

#ifdef Q_OS_SYMBIAN
#include <e32base.h>
#include <mdaaudiooutputstream.h>
#include <mda/common/audio.h>
#ifdef N8C_ROUTING
#include <AudioOutput.h>
#endif

static const int CHUNK = 16000 * 2 * 40 / 1000;   // 40 ms je Block
static const int NBUF = 3;                         // so viele Blöcke stehen an

class NativeSpeakerPrivate : public MMdaAudioOutputStreamCallback
{
public:
    NativeSpeakerPrivate() : stream(0), routing(0), src(0), loud(true), open(false), next(0), pending(0)
    {
        for (int i = 0; i < NBUF; ++i) bufs[i] = 0;
    }
    ~NativeSpeakerPrivate() { close(); }

    bool start(QIODevice *s, bool l)
    {
        close();
        src = s; loud = l;
        for (int i = 0; i < NBUF; ++i) {
            bufs[i] = HBufC8::New(CHUNK);
            if (!bufs[i]) { err = "kein Speicher"; close(); return false; }
        }
        TRAPD(e, stream = CMdaAudioOutputStream::NewL(*this, EMdaPriorityMax, EMdaPriorityPreferenceTimeAndQuality));
        if (e != KErrNone || !stream) { err = QString::fromUtf8("Ausgabe nicht verfügbar (%1)").arg(e); close(); return false; }
        settings.Query();
        settings.iSampleRate = TMdaAudioDataSettings::ESampleRate16000Hz;
        settings.iChannels = TMdaAudioDataSettings::EChannelsMono;
        settings.iFlags = TMdaAudioDataSettings::ENoNetworkRouting;
        settings.iVolume = 0;
        stream->Open(&settings);      // -> MaoscOpenComplete
        qDebug("Sprache: Symbian-Ausgabe wird geöffnet");
        return true;
    }

    void close()
    {
        open = false;
#ifdef N8C_ROUTING
        if (routing) { delete routing; routing = 0; }
#endif
        if (stream) { stream->Stop(); delete stream; stream = 0; }
        for (int i = 0; i < NBUF; ++i) { delete bufs[i]; bufs[i] = 0; }
        pending = 0; next = 0;
    }

    void applyRoute()
    {
#ifndef N8C_ROUTING
        qDebug("Sprache: SDK ohne AudioOutput.h – Ausgabe bleibt wie vom System gewählt");
        return;
#endif
#ifdef N8C_ROUTING
        if (!stream) return;
        if (!routing) {
            TRAPD(e, routing = CAudioOutput::NewL(*stream));
            if (e != KErrNone) { qWarning("Sprache: Ausgabe-Umschaltung fehlt (%d)", e); routing = 0; return; }
        }
        TRAPD(e2, routing->SetAudioOutputL(loud ? CAudioOutput::EPublic : CAudioOutput::EPrivate));
        if (e2 != KErrNone) qWarning("Sprache: Umschalten auf %s ging nicht (%d)", loud ? "Lautsprecher" : "Hörmuschel", e2);
        else qDebug("Sprache: Ausgabe %s", loud ? "Lautsprecher" : "Hörmuschel");
#endif
    }

    void feed()
    {
        while (open && pending < NBUF) {
            HBufC8 *b = bufs[next];
            next = (next + 1) % NBUF;
            TPtr8 p = b->Des();
            p.SetLength(CHUNK);
            src->read((char *)p.Ptr(), CHUNK);
            TRAPD(e, stream->WriteL(*b));
            if (e != KErrNone) { qWarning("Sprache: WriteL %d", e); return; }
            ++pending;
        }
    }

    // MMdaAudioOutputStreamCallback
    void MaoscOpenComplete(TInt aError)
    {
        if (aError != KErrNone) { qWarning("Sprache: Ausgabe öffnen %d", aError); err = QString("Ausgabe-Fehler %1").arg(aError); return; }
        TRAPD(e, stream->SetAudioPropertiesL(TMdaAudioDataSettings::ESampleRate16000Hz, TMdaAudioDataSettings::EChannelsMono));
        if (e != KErrNone) qWarning("Sprache: 16 kHz mono abgelehnt (%d)", e);
        stream->SetVolume(stream->MaxVolume());
        stream->SetPriority(EMdaPriorityMax, EMdaPriorityPreferenceTimeAndQuality);
        open = true;
        applyRoute();
        feed();
    }
    void MaoscBufferCopied(TInt aError, const TDesC8 &)
    {
        if (pending > 0) --pending;
        if (aError == KErrNone) feed();
    }
    void MaoscPlayComplete(TInt aError)
    {
        // Unterlauf o. Ä.: Strom ist zu – neu öffnen
        qWarning("Sprache: Ausgabe beendet (%d) – öffne neu", aError);
        open = false;
        pending = 0;
        if (aError != KErrCancel && stream) stream->Open(&settings);
    }

    CMdaAudioOutputStream *stream;
#ifdef N8C_ROUTING
    CAudioOutput *routing;
#else
    void *routing;
#endif
    TMdaAudioDataSettings settings;
    HBufC8 *bufs[NBUF];
    QIODevice *src;
    bool loud, open;
    int next, pending;
    QString err;
};

#else
class NativeSpeakerPrivate
{
public:
    QString err;
};
#endif

NativeSpeaker::NativeSpeaker(QObject *parent) : QObject(parent), d(new NativeSpeakerPrivate) {}
NativeSpeaker::~NativeSpeaker() { delete d; }

bool NativeSpeaker::start(QIODevice *source, bool loud)
{
#ifdef Q_OS_SYMBIAN
    return d->start(source, loud);
#else
    Q_UNUSED(source); Q_UNUSED(loud);
    return false;
#endif
}

void NativeSpeaker::stop()
{
#ifdef Q_OS_SYMBIAN
    d->close();
#endif
}

bool NativeSpeaker::running() const
{
#ifdef Q_OS_SYMBIAN
    return d->stream != 0;
#else
    return false;
#endif
}

void NativeSpeaker::setLoud(bool loud)
{
#ifdef Q_OS_SYMBIAN
    d->loud = loud;
    if (d->open) d->applyRoute();
#else
    Q_UNUSED(loud);
#endif
}

QString NativeSpeaker::lastError() const { return d->err; }
