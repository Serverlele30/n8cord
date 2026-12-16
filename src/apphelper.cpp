#include "apphelper.h"
#include <QApplication>
#include <QClipboard>
#include <QDesktopServices>
#include <QFile>
#include <QUrl>

#ifdef Q_OS_SYMBIAN
#include <e32std.h>
#include <apgtask.h>        // apgrfx.lib
#include <w32std.h>         // ws32.lib
#include <hwrmvibra.h>      // hwrmvibraclient.lib
#ifdef N8C_BANNER
#include <akndiscreetpopup.h>   // avkon.lib (wie N8MSG)
#include <avkon.hrh>
#include <eikcmobs.h>
#endif
static const TUid KAppUid = { 0xE6F81AC0 };
static TPtrC16 des(const QString &s) { return TPtrC16(reinterpret_cast<const TUint16 *>(s.utf16()), s.length()); }
#endif

AppHelper::AppHelper(const QString &version, const QString &dataDir, QObject *parent)
    : QObject(parent), m_version(version), m_dataDir(dataDir), m_vibra(0)
{
}

AppHelper::~AppHelper()
{
#ifdef Q_OS_SYMBIAN
    delete (CHWRMVibra *)m_vibra;
#endif
}

void AppHelper::vibrate(int ms)
{
#ifdef Q_OS_SYMBIAN
    if (!m_vibra) {
        CHWRMVibra *v = 0;
        TRAPD(err, v = CHWRMVibra::NewL());
        if (err != KErrNone) { qWarning("Vibration nicht verfügbar (%d)", err); return; }
        m_vibra = v;
    }
    TRAPD(err2, ((CHWRMVibra *)m_vibra)->StartVibraL(ms));
    if (err2 != KErrNone) qWarning("Vibration-Fehler %d", err2);
#else
    Q_UNUSED(ms);
#endif
}

bool AppHelper::banner(const QString &title, const QString &text)
{
#if defined(Q_OS_SYMBIAN) && defined(N8C_BANNER)
    TPtrC16 t = des(title.left(60));
    TPtrC16 x = des(text.left(120));
    TRAPD(err, CAknDiscreetPopup::ShowGlobalPopupL(t, x, KAknsIIDNone, KNullDesC, 0, 0,
                                                    KAknDiscreetPopupDurationLong, 0, NULL, KNullUid));
    if (err != KErrNone) { qWarning("Banner-Fehler %d", err); return false; }
    return true;
#else
    Q_UNUSED(title); Q_UNUSED(text);
    return false;
#endif
}

void AppHelper::bringToFront()
{
#ifdef Q_OS_SYMBIAN
    RWsSession ws;
    if (ws.Connect() != KErrNone) return;
    TApaTaskList tl(ws);
    TApaTask task = tl.FindApp(KAppUid);
    if (task.Exists()) task.BringToForeground();
    ws.Close();
#endif
}

void AppHelper::sendToBackground()
{
#ifdef Q_OS_SYMBIAN
    RWsSession ws;
    if (ws.Connect() != KErrNone) return;
    TApaTaskList tl(ws);
    TApaTask task = tl.FindApp(KAppUid);
    if (task.Exists()) task.SendToBackground();
    ws.Close();
#endif
}

void AppHelper::copy(const QString &text) { QApplication::clipboard()->setText(text); }
void AppHelper::openUrl(const QString &url) { QDesktopServices::openUrl(QUrl(url)); }

void AppHelper::wake()
{
#ifdef Q_OS_SYMBIAN
    User::ResetInactivityTime();
#endif
}

void AppHelper::log(const QString &text) { qDebug("%s", text.toUtf8().constData()); }

bool AppHelper::flag(const QString &name) { return QFile::exists(m_dataDir + "/" + name + ".txt"); }
