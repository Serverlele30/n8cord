#include "imgserver.h"
#include "link.h"
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QTcpSocket>
#include <QUrl>
#if QT_VERSION >= 0x050000
#include <QUrlQuery>
static QString qv(const QUrl &u, const QString &k) { return QUrlQuery(u).queryItemValue(k, QUrl::FullyDecoded); }
#else
static QString qv(const QUrl &u, const QString &k) { return u.queryItemValue(k); }
#endif

ImgServer::ImgServer(Link *link, const QString &cacheDir, QObject *parent)
    : QObject(parent), m_link(link), m_dir(cacheDir)
{
    QDir().mkpath(m_dir);
    trimCache();
    connect(&m_srv, SIGNAL(newConnection()), this, SLOT(newConn()));
    if (!m_srv.listen(QHostAddress::LocalHost, 0))
        qWarning("Bild-Server: kein Port frei");
    m_base = QString("http://127.0.0.1:%1").arg(m_srv.serverPort());
    connect(m_link, SIGNAL(binary(int,QByteArray)), this, SLOT(gotBinary(int,QByteArray)));
    connect(m_link, SIGNAL(internalError(int,QString)), this, SLOT(gotError(int,QString)));
    connect(m_link, SIGNAL(onlineChanged()), this, SLOT(onlineChanged()));
    qDebug("Bild-Server: %s", qPrintable(m_base));
}

void ImgServer::putBase64(const QString &name, const QString &b64)
{
    m_mem.insert(name, QByteArray::fromBase64(b64.toLatin1()));
}

void ImgServer::clearCache()
{
    QDir d(m_dir);
    foreach (const QString &f, d.entryList(QDir::Files))
        d.remove(f);
}

void ImgServer::trimCache()
{
    // höchstens ~40 MB: älteste Dateien zuerst weg
    QDir d(m_dir);
    QFileInfoList l = d.entryInfoList(QDir::Files, QDir::Time);   // neueste zuerst
    qint64 sum = 0;
    for (int i = 0; i < l.size(); ++i) {
        sum += l[i].size();
        if (sum > 40 * 1024 * 1024)
            QFile::remove(l[i].absoluteFilePath());
    }
}

void ImgServer::newConn()
{
    while (m_srv.hasPendingConnections()) {
        QTcpSocket *s = m_srv.nextPendingConnection();
        connect(s, SIGNAL(readyRead()), this, SLOT(readReq()));
        connect(s, SIGNAL(disconnected()), s, SLOT(deleteLater()));
    }
}

void ImgServer::readReq()
{
    QTcpSocket *s = qobject_cast<QTcpSocket *>(sender());
    if (!s || !s->canReadLine())
        return;
    QByteArray line = s->readLine();
    s->disconnect(this);
    QList<QByteArray> parts = line.split(' ');
    if (parts.size() < 2) { reply(s, 400, QByteArray()); return; }
    handle(s, parts[1]);
}

void ImgServer::handle(QTcpSocket *s, const QByteArray &target)
{
    QUrl url = QUrl::fromEncoded("http://x" + target);
    QString path = url.path();
    if (path.startsWith("/m/")) {
        QString name = path.mid(3);
        if (m_mem.contains(name)) reply(s, 200, m_mem.value(name));
        else reply(s, 404, QByteArray());
        return;
    }
    if (path != "/i") { reply(s, 404, QByteArray()); return; }
    QString k = qv(url, "k");
    QString w = qv(url, "w"), h = qv(url, "h"), r = qv(url, "r");
    if (k.isEmpty()) { reply(s, 404, QByteArray()); return; }
    QByteArray hash = QCryptographicHash::hash((k + "|" + w + "|" + h + "|" + r).toUtf8(), QCryptographicHash::Sha1).toHex();
    QString file = m_dir + "/" + QString::fromLatin1(hash);
    QFile f(file);
    if (f.open(QIODevice::ReadOnly)) {
        reply(s, 200, f.readAll());
        return;
    }
    if (m_byFile.contains(file)) {          // wird schon geholt
        m_pending[m_byFile.value(file)].waiters.append(QPointer<QTcpSocket>(s));
        return;
    }
    QString args = QString("{\"k\":\"%1\",\"w\":%2,\"h\":%3,\"round\":%4}")
            .arg(QString(k).replace("\\", "\\\\").replace("\"", "\\\""))
            .arg(w.toInt() > 0 ? w.toInt() : 64).arg(h.toInt() > 0 ? h.toInt() : (w.toInt() > 0 ? w.toInt() : 64))
            .arg(r == "1" ? "true" : "false");
    int id = m_link->requestInternal("img", args);
    if (id < 0) {
        // offline: warten, bis die Verbindung steht (höchstens 40 Bilder)
        if (m_offline.size() < 40) m_offline.append(qMakePair(target, QPointer<QTcpSocket>(s)));
        else reply(s, 503, QByteArray());
        return;
    }
    Pending p;
    p.file = file;
    p.waiters.append(QPointer<QTcpSocket>(s));
    m_pending.insert(id, p);
    m_byFile.insert(file, id);
}

void ImgServer::onlineChanged()
{
    if (!m_link->isOnline()) {
        // offene Anfragen sind verloren
        foreach (const Pending &p, m_pending)
            foreach (QPointer<QTcpSocket> s, p.waiters)
                if (s) reply(s, 503, QByteArray());
        m_pending.clear();
        m_byFile.clear();
        return;
    }
    QList<QPair<QByteArray, QPointer<QTcpSocket> > > l = m_offline;
    m_offline.clear();
    for (int i = 0; i < l.size(); ++i) {
        QTcpSocket *s = l[i].second;
        if (s) handle(s, l[i].first);
    }
}

void ImgServer::gotBinary(int id, const QByteArray &data)
{
    if (!m_pending.contains(id))
        return;
    Pending p = m_pending.take(id);
    m_byFile.remove(p.file);
    QFile f(p.file);
    if (f.open(QIODevice::WriteOnly))
        f.write(data);
    foreach (QPointer<QTcpSocket> s, p.waiters)
        if (s) reply(s, 200, data);
}

void ImgServer::gotError(int id, const QString &)
{
    if (!m_pending.contains(id))
        return;
    Pending p = m_pending.take(id);
    m_byFile.remove(p.file);
    foreach (QPointer<QTcpSocket> s, p.waiters)
        if (s) reply(s, 404, QByteArray());
}

void ImgServer::reply(QTcpSocket *s, int code, const QByteArray &body)
{
    QByteArray type = "application/octet-stream";
    if (body.startsWith("\x89PNG")) type = "image/png";
    else if (body.startsWith("\xff\xd8")) type = "image/jpeg";
    else if (body.startsWith("GIF")) type = "image/gif";
    QByteArray head = "HTTP/1.0 " + QByteArray::number(code) + (code == 200 ? " OK" : " Fehler") + "\r\n"
            "Content-Type: " + type + "\r\nContent-Length: " + QByteArray::number(body.size()) +
            "\r\nCache-Control: max-age=86400\r\nConnection: close\r\n\r\n";
    s->write(head);
    s->write(body);
    s->disconnectFromHost();
}
