#include "logger.h"
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QMutex>
#include <cstdlib>

static QFile *g_log = 0;
static QMutex g_logLock;

static void logHandler(QtMsgType type, const char *msg)
{
    if (!g_log) return;
    QMutexLocker l(&g_logLock);
    const char *lvl = type == QtDebugMsg ? "D" : type == QtWarningMsg ? "W" : type == QtCriticalMsg ? "C" : "F";
    QByteArray line = QTime::currentTime().toString("HH:mm:ss.zzz").toLatin1() + " " + lvl + " " + msg + "\n";
    g_log->write(line);
    g_log->flush();
    if (g_log->size() > 512 * 1024) {
        g_log->resize(0);
        g_log->seek(0);
        g_log->write("--- Protokoll gekuerzt ---\n");
    }
    if (type == QtFatalMsg) {
        g_log->close();
        abort();
    }
}

void openLog(const QString &dir, const char *version)
{
    QDir().mkpath(dir);
    QFile::remove(dir + "/log_vorher.txt");
    QFile::rename(dir + "/log.txt", dir + "/log_vorher.txt");
    g_log = new QFile(dir + "/log.txt");
    if (!g_log->open(QIODevice::WriteOnly | QIODevice::Text)) { delete g_log; g_log = 0; return; }
#if QT_VERSION < 0x050000
    qInstallMsgHandler(logHandler);
#endif
    qDebug("N8Cord %s gestartet %s", version, QDateTime::currentDateTime().toString(Qt::ISODate).toLatin1().constData());
}
