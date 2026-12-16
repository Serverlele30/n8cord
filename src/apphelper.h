#ifndef APPHELPER_H
#define APPHELPER_H

#include <QObject>
#include <QString>

// Alles, was QML vom System braucht: Vibration, Banner, App nach vorn, Zwischenablage, Links.
class AppHelper : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString version READ version CONSTANT)
    Q_PROPERTY(QString dataDir READ dataDir CONSTANT)
public:
    explicit AppHelper(const QString &version, const QString &dataDir, QObject *parent = 0);
    ~AppHelper();
    QString version() const { return m_version; }
    QString dataDir() const { return m_dataDir; }

    Q_INVOKABLE void vibrate(int ms);
    Q_INVOKABLE bool banner(const QString &title, const QString &text);
    Q_INVOKABLE void bringToFront();
    Q_INVOKABLE void sendToBackground();
    Q_INVOKABLE void copy(const QString &text);
    Q_INVOKABLE void openUrl(const QString &url);
    Q_INVOKABLE void wake();
    Q_INVOKABLE void log(const QString &text);
    Q_INVOKABLE bool flag(const QString &name);    // leere Datei <dataDir>/<name>.txt

private:
    QString m_version;
    QString m_dataDir;
    void *m_vibra;
};

#endif
