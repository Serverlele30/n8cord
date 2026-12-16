#include "link.h"
#include <QTcpSocket>
#include <QDateTime>
#include <QStringList>
#include <string.h>

static const int BACKOFF_MS[] = { 1000, 3000, 6000, 15000, 30000, 60000 };
static const int BACKOFF_N = sizeof(BACKOFF_MS) / sizeof(BACKOFF_MS[0]);
static const unsigned short CLIENT_VERSION = 1;
static const int PING_MS = 60000;

static std::string ss(const QString &s) { QByteArray b = s.toUtf8(); return std::string(b.constData(), b.size()); }

Link::Link(const QString &host, quint16 port, const n8m::u8 serverPk[32], const n8m::KeyPair &kp,
           const QString &pairWord, QObject *parent)
    : QObject(parent), m_host(host), m_port(port), m_kp(kp), m_net(0), m_sock(0), m_hs(0),
      m_state(Idle), m_backoff(0), m_nextId(1), m_pingNo(0)
{
    memcpy(m_spk, serverPk, 32);
    n8m::pairToken(ss(pairWord), m_pair);
    m_retry.setSingleShot(true);
    m_connTimer.setSingleShot(true);
    m_pong.setSingleShot(true);
    connect(&m_retry, SIGNAL(timeout()), this, SLOT(openNetwork()));
    connect(&m_connTimer, SIGNAL(timeout()), this, SLOT(connectTimeout()));
    connect(&m_ping, SIGNAL(timeout()), this, SLOT(sendPing()));
    connect(&m_pong, SIGNAL(timeout()), this, SLOT(pongTimeout()));
}

Link::~Link()
{
    delete m_hs;
    m_sess.wipe();
    memset(&m_kp, 0, sizeof(m_kp));
}

void Link::start()
{
    qDebug("Verbindung: %s:%d", qPrintable(m_host), m_port);
    openNetwork();
}

QString Link::statusText() const
{
    switch (m_state) {
    case Online: return QString::fromUtf8("verbunden");
    case OpeningNetwork: return QString::fromUtf8("Netz wird geöffnet …");
    case Connecting: return QString::fromUtf8("verbinde …");
    case Handshake: return QString::fromUtf8("anmelden …");
    case Waiting: return m_lastError.isEmpty() ? QString::fromUtf8("warte …") : QString::fromUtf8("getrennt: ") + m_lastError;
    default: return QString::fromUtf8("aus");
    }
}

// ------------------------------------------------------------------ Netz

// Zugangspunkt wählen: am liebsten das Ziel „Internet“ (Symbian-Destination mit WLAN UND
// Mobilfunk). Dann nimmt das N8 WLAN, wenn eines da ist, sonst Mobilfunk, und wechselt unterwegs
// selbst (preferredConfigurationChanged -> migrate). Sonst irgendein Ziel mit WLAN und Paketdaten,
// zuletzt die Standardkonfiguration.
static int bearerMix(const QNetworkConfiguration &dest)
{
    int m = 0;
    QList<QNetworkConfiguration> kids = dest.children();
    for (int i = 0; i < kids.size(); ++i) {
#if QT_VERSION >= 0x050000
        QString b = kids.at(i).bearerTypeName().toLower();
#else
        QString b = kids.at(i).bearerName().toLower();   // Qt 4.7: "WLAN", "2G", "WCDMA" …
#endif
        if (b.contains("wlan") || b.contains("wifi")) m |= 1;
        else if (!b.isEmpty()) m |= 2;
    }
    return m;
}

QNetworkConfiguration Link::pickConfig()
{
    QList<QNetworkConfiguration> all = m_mgr.allConfigurations();
    QNetworkConfiguration best, mixed, def = m_mgr.defaultConfiguration();
    for (int i = 0; i < all.size(); ++i) {
        const QNetworkConfiguration &c = all.at(i);
        if (c.type() != QNetworkConfiguration::ServiceNetwork)
            continue;
        int mix = bearerMix(c);
        qDebug("Netz: Ziel '%s' (%s%s)", qPrintable(c.name()), (mix & 1) ? "WLAN " : "", (mix & 2) ? "Mobilfunk" : "");
        QString n = c.name().toLower();
        if ((n == "internet" || n == "internet-ziel") && !best.isValid())
            best = c;
        if (mix == 3 && !mixed.isValid())
            mixed = c;
    }
    QNetworkConfiguration pick = best.isValid() ? best : (mixed.isValid() ? mixed : def);
    if (def.isValid() && def.type() == QNetworkConfiguration::ServiceNetwork && bearerMix(def) == 3 && !best.isValid())
        pick = def;
    qDebug("Netz: nehme '%s' (Typ %d)", qPrintable(pick.name()), (int)pick.type());
    return pick;
}

void Link::openNetwork()
{
    if (m_sock)
        return;
    if (m_net && m_net->isOpen()) {
        connectSocket();
        return;
    }
    if (!m_net) {
        QNetworkConfiguration cfg = pickConfig();
        if (!cfg.isValid()) {
            m_lastError = QString::fromUtf8("kein Zugangspunkt");
            qWarning("Netz: keine gültige Standardkonfiguration");
            scheduleRetry(15000);
            return;
        }
        m_net = new QNetworkSession(cfg, this);
        connect(m_net, SIGNAL(opened()), this, SLOT(netOpened()));
        connect(m_net, SIGNAL(error(QNetworkSession::SessionError)), this, SLOT(netError(QNetworkSession::SessionError)));
        connect(m_net, SIGNAL(stateChanged(QNetworkSession::State)), this, SLOT(netStateChanged(QNetworkSession::State)));
        connect(m_net, SIGNAL(preferredConfigurationChanged(QNetworkConfiguration,bool)),
                this, SLOT(preferredChanged(QNetworkConfiguration,bool)));
        connect(m_net, SIGNAL(newConfigurationActivated()), this, SLOT(newConfigActivated()));
    }
    setState(OpeningNetwork);
    m_net->open();
}

void Link::netOpened()
{
    m_netName = m_net->configuration().name();
    qDebug("Netz offen: %s", qPrintable(m_netName));
    if (!m_sock)
        connectSocket();
}

void Link::netError(QNetworkSession::SessionError e)
{
    m_lastError = QString::fromUtf8("Netzfehler ") + QString::number(e);
    qWarning("Netzfehler %d: %s", (int)e, m_net ? qPrintable(m_net->errorString()) : "");
    if (e == QNetworkSession::InvalidConfigurationError || e == QNetworkSession::OperationNotSupportedError) {
        m_net->deleteLater();
        m_net = 0;
    }
    if (!m_sock || e == QNetworkSession::SessionAbortedError || e == QNetworkSession::RoamingError)
        dropSocket(m_lastError);
}

void Link::netStateChanged(QNetworkSession::State s)
{
    if ((s == QNetworkSession::Disconnected || s == QNetworkSession::NotAvailable) && m_state != Waiting)
        dropSocket(QString::fromUtf8("Netz getrennt"));
}

void Link::preferredChanged(const QNetworkConfiguration &cfg, bool)
{
    qDebug("Netz: Wechsel auf %s angeboten", qPrintable(cfg.name()));
    m_net->migrate();
}

void Link::newConfigActivated()
{
    m_net->accept();
    m_netName = m_net->configuration().name();
    qDebug("Netz gewechselt auf %s", qPrintable(m_netName));
    if (m_sock)
        dropSocket(QString::fromUtf8("Netzwechsel"), 300);
    else
        scheduleRetry(300);
}

// ------------------------------------------------------------------ TCP

void Link::connectSocket()
{
    delete m_hs;
    m_hs = 0;
    m_in.clear();
    m_sess.wipe();
    m_sock = new QTcpSocket(this);
    connect(m_sock, SIGNAL(connected()), this, SLOT(sockConnected()));
    connect(m_sock, SIGNAL(readyRead()), this, SLOT(sockReadyRead()));
    connect(m_sock, SIGNAL(disconnected()), this, SLOT(sockGone()));
    connect(m_sock, SIGNAL(error(QAbstractSocket::SocketError)), this, SLOT(sockGone()));
    setState(Connecting);
    m_connTimer.start(25000);
    m_sock->connectToHost(m_host, m_port);
}

void Link::sockConnected()
{
    m_sock->setSocketOption(QAbstractSocket::KeepAliveOption, 1);
    m_sock->setSocketOption(QAbstractSocket::LowDelayOption, 1);
    m_hs = new n8m::ClientHandshake(m_spk, m_kp, m_pair);
    std::string hello = m_hs->hello((n8m::u64)QDateTime::currentDateTime().toUTC().toTime_t(), CLIENT_VERSION);
    if (hello.empty()) {
        dropSocket(QString::fromUtf8("kein Zufall vom System"), 60000);
        return;
    }
    std::string f = n8m::frame(hello);
    m_sock->write(f.data(), (qint64)f.size());
    setState(Handshake);
}

void Link::sockReadyRead()
{
    if (!m_sock)
        return;
    QByteArray b = m_sock->readAll();
    m_in.append(b.constData(), b.size());
    std::string payload;
    bool tooBig = false;
    while (m_sock && n8m::takeFrame(m_in, payload, tooBig)) {
        if (m_state == Handshake) {
            std::string welcome;
            if (!m_hs->finish(payload, m_sess, welcome)) {
                emit rejected();
                dropSocket(QString::fromUtf8("Server-Schlüssel passt nicht"), 120000);
                return;
            }
            delete m_hs;
            m_hs = 0;
            m_connTimer.stop();
            m_backoff = 0;
            m_lastError.clear();
            setState(Online);
            m_ping.start(PING_MS);
            qDebug("Online (%s)", welcome.c_str());
        } else {
            std::string plain;
            if (!m_sess.open(payload, plain)) {
                dropSocket(QString::fromUtf8("Block nicht entschlüsselbar"));
                return;
            }
            handlePlain(plain);
        }
    }
    if (tooBig)
        dropSocket(QString::fromUtf8("Block zu groß"));
}

static int resId(const std::string &p)
{
    // Server schreibt immer {"t":"res","id":N,...}
    static const char pre[] = "J{\"t\":\"res\",\"id\":";
    if (p.compare(0, sizeof(pre) - 1, pre) != 0)
        return -1;
    int v = 0;
    for (size_t i = sizeof(pre) - 1; i < p.size() && p[i] >= '0' && p[i] <= '9'; ++i)
        v = v * 10 + (p[i] - '0');
    return v;
}

void Link::handlePlain(const std::string &p)
{
    if (p.empty())
        return;
    char kind = p[0];
    if (kind == 'A') {
        emit audio(QByteArray(p.data() + 1, (int)p.size() - 1));
    } else if (kind == 'B' && p.size() >= 5) {
        const unsigned char *u = (const unsigned char *)p.data();
        int id = (int)(((unsigned)u[1] << 24) | ((unsigned)u[2] << 16) | ((unsigned)u[3] << 8) | u[4]);
        m_internal.remove(id);
        emit binary(id, QByteArray(p.data() + 5, (int)p.size() - 5));
    } else if (kind == 'J') {
        if (p.compare(0, 11, "J{\"t\":\"pong") == 0) {
            m_pong.stop();
            return;
        }
        QString json = QString::fromUtf8(p.data() + 1, (int)p.size() - 1);
        int id = resId(p);
        if (id >= 0 && m_internal.contains(id)) {
            m_internal.remove(id);
            emit internalError(id, json);
            return;
        }
        emit message(json);
    }
}

void Link::sendRaw(const QByteArray &plain)
{
    if (!m_sock || m_state != Online)
        return;
    std::string f = n8m::frame(m_sess.seal(std::string(plain.constData(), plain.size())));
    m_sock->write(f.data(), (qint64)f.size());
}

int Link::request(const QString &method, const QString &argsJson)
{
    if (m_state != Online)
        return -1;
    int id = m_nextId++;
    QString a = argsJson.isEmpty() ? QString("{}") : argsJson;
    QByteArray j = "J{\"t\":\"req\",\"id\":" + QByteArray::number(id) + ",\"m\":\"" + method.toUtf8() + "\",\"a\":" + a.toUtf8() + "}";
    sendRaw(j);
    m_ping.start(PING_MS);
    return id;
}

int Link::requestInternal(const QString &method, const QString &argsJson)
{
    int id = request(method, argsJson);
    if (id >= 0)
        m_internal.insert(id);
    return id;
}

void Link::sendAudio(const QByteArray &pkt)
{
    if (m_state != Online)
        return;
    sendRaw(QByteArray("A") + pkt);
}

void Link::sendFrame(const QByteArray &plain)
{
    if (m_state != Online)
        return;
    sendRaw(plain);
}

qint64 Link::pendingBytes() const
{
    return m_sock ? m_sock->bytesToWrite() : 0;
}

void Link::sendPing()
{
    if (m_state != Online || m_pong.isActive())
        return;
    sendRaw("J{\"t\":\"ping\",\"n\":" + QByteArray::number(++m_pingNo) + "}");
    m_pong.start(25000);
}

void Link::pongTimeout() { dropSocket(QString::fromUtf8("keine Antwort"), 500); }

void Link::connectTimeout()
{
    dropSocket(m_state == Handshake ? QString::fromUtf8("Anmeldung dauert zu lange") : QString::fromUtf8("Server antwortet nicht"));
}

void Link::sockGone()
{
    if (!m_sock)
        return;
    QString why = m_sock->errorString();
    if (m_state == Handshake) {
        emit rejected();
        dropSocket(QString::fromUtf8("Server hat abgelehnt"), 30000);
        return;
    }
    dropSocket(why);
}

void Link::dropSocket(const QString &why, int retryDelayMs)
{
    m_connTimer.stop();
    m_ping.stop();
    m_pong.stop();
    if (m_sock) {
        QTcpSocket *s = m_sock;
        m_sock = 0;
        s->disconnect(this);
        s->abort();
        s->deleteLater();
        qDebug("Verbindung getrennt: %s", qPrintable(why));
        m_lastError = why;
    }
    delete m_hs;
    m_hs = 0;
    m_sess.wipe();
    m_in.clear();
    m_internal.clear();
    scheduleRetry(retryDelayMs);
}

void Link::scheduleRetry(int delayMs)
{
    if (delayMs < 0) {
        delayMs = BACKOFF_MS[m_backoff < BACKOFF_N ? m_backoff : BACKOFF_N - 1];
        if (m_backoff < BACKOFF_N - 1)
            ++m_backoff;
    }
    setState(Waiting);
    m_retry.start(delayMs);
}

void Link::reconnectNow()
{
    if (m_state == Online || m_state == Connecting || m_state == Handshake || m_state == OpeningNetwork)
        return;
    m_backoff = 0;
    m_retry.start(0);
}

void Link::setState(State s)
{
    bool was = (m_state == Online);
    m_state = s;
    emit statusChanged();
    if (was != (s == Online))
        emit onlineChanged();
}
