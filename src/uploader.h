#ifndef UPLOADER_H
#define UPLOADER_H

#include <QObject>
#include <QByteArray>
#include <QString>

class Link;

// Datei/Foto vom N8 zum Server schicken. Ablauf aus QML:
//   pick() -> prepare(pfad) -> Api "up.start" -> sendChunk(...) bis fertig -> Api "up.end"
// Große Fotos werden beim Einlesen verkleinert (JPEG, längste Seite 1600 px), damit es über
// Mobilfunk nicht ewig dauert und der Speicher des N8 reicht.
class Uploader : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString name READ name NOTIFY changed)
    Q_PROPERTY(int size READ size NOTIFY changed)
    Q_PROPERTY(bool isImage READ isImage NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
public:
    explicit Uploader(Link *link, QObject *parent = 0);

    QString name() const { return m_name; }
    int size() const { return m_data.size(); }
    bool isImage() const { return m_image; }
    QString error() const { return m_error; }

    Q_INVOKABLE QString pick(bool images);
    Q_INVOKABLE int prepare(const QString &path, bool shrink);
    Q_INVOKABLE int sendChunk(int uid, int offset, int maxLen);   // gesendete Bytes, -1 = Fehler
    Q_INVOKABLE int pending() const;                               // noch nicht abgeschickte Bytes im Socket
    Q_INVOKABLE void clear();

signals:
    void changed();

private:
    Link *m_link;
    QByteArray m_data;
    QString m_name;
    QString m_error;
    bool m_image;
};

#endif
