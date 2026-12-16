#ifndef IMGSERVER_H
#define IMGSERVER_H

#include <QObject>
#include <QHash>
#include <QList>
#include <QPointer>
#include <QTcpServer>

class Link;
class QTcpSocket;

// Kleiner HTTP-Server auf 127.0.0.1 für die Bilder in QML (Avatare, Emoji, Anhänge, QR-Code).
// QML lädt http://127.0.0.1:<port>/i?k=<schlüssel>&w=..&h=..&r=1, der Server holt das Bild
// über die verschlüsselte Verbindung vom VPS und legt es auf der Speicherkarte ab.
class ImgServer : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString base READ base CONSTANT)
public:
    ImgServer(Link *link, const QString &cacheDir, QObject *parent = 0);
    QString base() const { return m_base; }
    // Bild im Speicher ablegen (z. B. QR-Code als Base64) -> erreichbar unter /m/<name>
    Q_INVOKABLE void putBase64(const QString &name, const QString &b64);
    Q_INVOKABLE void clearCache();

private slots:
    void newConn();
    void readReq();
    void gotBinary(int id, const QByteArray &data);
    void gotError(int id, const QString &json);
    void onlineChanged();

private:
    struct Pending { QString file; QList<QPointer<QTcpSocket> > waiters; };
    void handle(QTcpSocket *s, const QByteArray &target);
    void reply(QTcpSocket *s, int code, const QByteArray &body);
    void trimCache();

    Link *m_link;
    QTcpServer m_srv;
    QString m_base;
    QString m_dir;
    QHash<QString, QByteArray> m_mem;
    QHash<int, Pending> m_pending;          // Anfrage-Nr. -> wartende Verbindungen
    QHash<QString, int> m_byFile;           // Cache-Datei -> Anfrage-Nr.
    QList<QPair<QByteArray, QPointer<QTcpSocket> > > m_offline;   // warten aufs Netz
};

#endif
