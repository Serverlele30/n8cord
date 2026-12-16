// N8Cord – Discord-Client fürs Nokia N8 (Symbian Belle / Reborn), Text + Sprachkanäle.
// Die Verbindung zu Discord macht der eigene Server (n8-discord, Ordner server/), das N8 spricht
// mit ihm über einen verschlüsselten Kanal (wie der Messenger).
#include <QtGui/QApplication>
#include <QtGui/QLabel>
#include <QtCore/QDir>
#include <QtCore/QFile>
#include <QtCore/QTextCodec>
#include <QtDeclarative/QDeclarativeContext>
#include <QtDeclarative/QDeclarativeEngine>
#include <QtDeclarative/QDeclarativeError>
#include <QtDeclarative/QDeclarativeView>
#include <QtGui/QDesktopServices>
#include "apphelper.h"
#include "imgserver.h"
#include "uploader.h"
#include "link.h"
#include "logger.h"
#include "n8proto.h"
#include "serverkey.h"
#include "voiceaudio.h"

#define N8CORD_VERSION "0.4.5"

static QString dataDir()
{
#ifdef Q_OS_SYMBIAN
    if (QDir("E:/").exists())
        return "E:/N8Cord";
    return "C:/Data/N8Cord";
#else
    return QDir::homePath() + "/N8Cord";
#endif
}

// Schlüssel dieses Geräts (einmal erzeugt, danach immer derselbe = Server erkennt das N8 wieder)
static bool loadClientKey(const QString &dir, n8m::KeyPair &kp)
{
    QFile f(dir + "/client.key");
    if (f.open(QIODevice::ReadOnly)) {
        QByteArray sk = f.readAll();
        if (sk.size() == 32) {
            kp.fromSecret((const n8m::u8 *)sk.constData());
            return true;
        }
        f.close();
    }
    if (!kp.generate())
        return false;
    if (f.open(QIODevice::WriteOnly)) {
        f.write((const char *)kp.sk, 32);
        f.close();
        qDebug("Neuer Geräteschlüssel erzeugt");
    }
    return true;
}

int main(int argc, char *argv[])
{
    QApplication app(argc, argv);
#ifdef Q_OS_SYMBIAN
    // Split-Tastatur: direkt ins Feld tippen (N8-Regel). NACH QApplication setzen, sonst wirkungslos.
    QApplication::setAttribute(Qt::AA_S60DisablePartialScreenInputMode, false);
#endif
#if QT_VERSION < 0x050000
    QTextCodec::setCodecForCStrings(QTextCodec::codecForName("UTF-8"));
    QTextCodec::setCodecForTr(QTextCodec::codecForName("UTF-8"));
#endif
    QString dir = dataDir();
    openLog(dir, N8CORD_VERSION);
#ifdef Q_OS_SYMBIAN
    qDebug("Qt-Laufzeit %s, Split-View-Eingabe %s", qVersion(),
           QApplication::testAttribute(Qt::AA_S60DisablePartialScreenInputMode) ? "AUS" : "an");
#endif
    app.setApplicationName("N8Cord");
    app.setOrganizationName("Aaron");

    // Server: fest eingebaut, überschreibbar mit <dir>/server.txt ("host:port")
    QString host = N8C_SERVER_HOST;
    quint16 port = N8C_SERVER_PORT;
    QFile sf(dir + "/server.txt");
    if (sf.open(QIODevice::ReadOnly)) {
        QStringList hp = QString::fromUtf8(sf.readAll()).trimmed().split(':');
        if (hp.size() == 2 && !hp[0].isEmpty() && hp[1].toUInt() > 0) { host = hp[0]; port = (quint16)hp[1].toUInt(); }
    }

    n8m::KeyPair kp;
    QString keyError;
    if (!loadClientKey(dir, kp))
        keyError = QString::fromUtf8("Kein Zufall vom System – Geräteschlüssel fehlt");

    Link link(host, port, N8C_SERVER_PK, kp, QString::fromLatin1(N8C_PAIR_WORD));
    ImgServer img(&link, dir + "/cache");
    VoiceAudio voice(&link);
    Uploader uploader(&link);
    AppHelper helper(N8CORD_VERSION, dir);

    QDeclarativeView view;
#ifdef Q_OS_SYMBIAN
    view.setAttribute(Qt::WA_LockPortraitOrientation, true);
#endif
    view.rootContext()->setContextProperty("link", &link);
    view.rootContext()->setContextProperty("img", &img);
    view.rootContext()->setContextProperty("voice", &voice);
    view.rootContext()->setContextProperty("uploader", &uploader);
    view.rootContext()->setContextProperty("appHelper", &helper);
    view.engine()->setOfflineStoragePath(dir + "/db");
    QObject::connect(view.engine(), SIGNAL(quit()), &app, SLOT(quit()));
    view.setResizeMode(QDeclarativeView::SizeRootObjectToView);
    qDebug("Lade QML ...");
    view.setSource(QUrl("qrc:/qml/main.qml"));

    QLabel *errorLabel = 0;
    if (view.status() == QDeclarativeView::Error || !view.rootObject() || !keyError.isEmpty()) {
        QString msg = QString::fromUtf8("N8Cord konnte nicht starten.\nBitte ") + QDir::toNativeSeparators(dir) + "\\log.txt schicken.\n\n" + keyError + "\n";
        foreach (const QDeclarativeError &e, view.errors()) {
            qWarning("QML-Fehler: %s", e.toString().toUtf8().constData());
            msg += e.toString() + "\n";
        }
        errorLabel = new QLabel(msg);
        errorLabel->setWordWrap(true);
        errorLabel->setAlignment(Qt::AlignTop | Qt::AlignLeft);
        errorLabel->showFullScreen();
    } else {
        qDebug("QML geladen");
        view.showFullScreen();
        if (keyError.isEmpty())
            link.start();
    }

    int rc = app.exec();
    voice.stop();
    qDebug("Beendet (%d)", rc);
    delete errorLabel;
    return rc;
}
