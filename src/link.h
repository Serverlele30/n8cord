#ifndef LINK_H
#define LINK_H

#include <QObject>
#include <QTimer>
#include <QSet>
#include <QNetworkConfigurationManager>
#include <QNetworkSession>
#include <string>
#include "n8proto.h"

class QTcpSocket;

// Verschlüsselte Dauerverbindung zu n8-discord auf dem VPS (Aufbau wie MsgClient in N8MSG):
// Netz (WLAN/Mobil) -> TCP -> Handshake -> JSON-Anfragen/Ereignisse, Binärblöcke (Bilder), Ton.
class Link : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool online READ isOnline NOTIFY onlineChanged)
    Q_PROPERTY(QString status READ statusText NOTIFY statusChanged)
public:
    Link(const QString &host, quint16 port, const n8m::u8 serverPk[32], const n8m::KeyPair &kp,
         const QString &pairWord, QObject *parent = 0);
    ~Link();

    void start();
    bool isOnline() const { return m_state == Online; }
    QString statusText() const;

    // Anfrage aus QML: args = JSON-Text. Gibt die Anfrage-Nummer zurück, -1 = nicht verbunden.
    Q_INVOKABLE int request(const QString &method, const QString &argsJson);
    // Anfrage aus C++ (Bilder): Antwort kommt als binary() oder internalError()
    int requestInternal(const QString &method, const QString &argsJson);
    void sendAudio(const QByteArray &pkt);
    void sendFrame(const QByteArray &plain);   // Rohblock (z. B. 'U' Datei-Teil)
    qint64 pendingBytes() const;

public slots:
    void reconnectNow();

signals:
    void onlineChanged();
    void statusChanged();
    void message(const QString &json);      // Antworten + Ereignisse für QML
    void binary(int id, const QByteArray &data);
    void internalError(int id, const QString &json);
    void audio(const QByteArray &pkt);
    void rejected();

private slots:
    void openNetwork();
    void netOpened();
    void netError(QNetworkSession::SessionError e);
    void netStateChanged(QNetworkSession::State s);
    void preferredChanged(const QNetworkConfiguration &cfg, bool seamless);
    void newConfigActivated();
    void sockConnected();
    void sockReadyRead();
    void sockGone();
    void sendPing();
    void pongTimeout();
    void connectTimeout();

private:
    enum State { Idle, OpeningNetwork, Connecting, Handshake, Online, Waiting };
    void connectSocket();
    void dropSocket(const QString &why, int retryDelayMs = -1);
    void scheduleRetry(int delayMs);
    void setState(State s);
    void sendRaw(const QByteArray &plain);
    void handlePlain(const std::string &p);

    QString m_host;
    quint16 m_port;
    n8m::u8 m_spk[32];
    n8m::u8 m_pair[32];
    n8m::KeyPair m_kp;
    QNetworkConfiguration pickConfig();
    QNetworkConfigurationManager m_mgr;
    QNetworkSession *m_net;
    QTcpSocket *m_sock;
    n8m::ClientHandshake *m_hs;
    n8m::Session m_sess;
    std::string m_in;
    State m_state;
    int m_backoff;
    int m_nextId;
    int m_pingNo;
    QSet<int> m_internal;
    QTimer m_retry, m_ping, m_pong, m_connTimer;
    QString m_lastError;
    QString m_netName;
};

#endif
