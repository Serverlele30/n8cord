#ifndef NATIVESPEAKER_H
#define NATIVESPEAKER_H

#include <QObject>
class QIODevice;

// Wiedergabe direkt über Symbian (CMdaAudioOutputStream). Grund: QAudioOutput landet auf dem
// N8 bei offenem Mikrofon in der Hörmuschel und ist leise. Hier: volle Lautstärke und
// Ausgabe wählbar (Lautsprecher/Hörmuschel) über CAudioOutput.
// Auf anderen Systemen gibt start() false zurück -> VoiceAudio nimmt QAudioOutput.
class NativeSpeakerPrivate;
class NativeSpeaker : public QObject
{
    Q_OBJECT
public:
    explicit NativeSpeaker(QObject *parent = 0);
    ~NativeSpeaker();
    bool start(QIODevice *source, bool loud);   // source liefert immer volle Blöcke (JitterBuffer)
    void stop();
    bool running() const;
    void setLoud(bool loud);
    QString lastError() const;
private:
    NativeSpeakerPrivate *d;
};

#endif
