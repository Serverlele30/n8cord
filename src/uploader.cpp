#include "uploader.h"
#include "link.h"
#include <QFile>
#include <QFileInfo>
#include <QFileDialog>
#include <QImage>
#include <QImageReader>
#include <QBuffer>
#include <QDir>

static const int MAX_BYTES = 8 * 1024 * 1024;   // Discord ohne Nitro: 10 MB, etwas Luft lassen
static const int MAX_SIDE = 1600;

Uploader::Uploader(Link *link, QObject *parent)
    : QObject(parent), m_link(link), m_image(false)
{
}

QString Uploader::pick(bool images)
{
    QString start;
    QStringList tryDirs;
    tryDirs << "E:/Images" << "E:/" << "C:/Data/Images" << "C:/Data";
    for (int i = 0; i < tryDirs.size(); ++i)
        if (QDir(tryDirs.at(i)).exists()) { start = tryDirs.at(i); break; }
    if (!images && QDir("E:/").exists())
        start = "E:/";
    QString filter = images ? QString::fromUtf8("Bilder (*.jpg *.jpeg *.png *.gif *.bmp)") : QString::fromUtf8("Alle Dateien (*.*)");
    QString p = QFileDialog::getOpenFileName(0, images ? QString::fromUtf8("Foto wählen") : QString::fromUtf8("Datei wählen"), start, filter);
    qDebug("Datei gewählt: %s", qPrintable(p));
    return p;
}

int Uploader::prepare(const QString &path, bool shrink)
{
    m_data.clear();
    m_error.clear();
    m_image = false;
    QFileInfo fi(path);
    m_name = fi.fileName();
    QString ext = fi.suffix().toLower();
    bool img = (ext == "jpg" || ext == "jpeg" || ext == "png" || ext == "bmp");
    if (img && shrink) {
        QImageReader r(path);
        QSize s = r.size();
        if (s.isValid() && (s.width() > MAX_SIDE || s.height() > MAX_SIDE || fi.size() > 1500000 || ext == "bmp")) {
            QSize t = s;
            t.scale(MAX_SIDE, MAX_SIDE, Qt::KeepAspectRatio);
            r.setScaledSize(t);           // JPEG wird gleich verkleinert dekodiert (wenig Speicher)
            QImage im = r.read();
            if (!im.isNull()) {
                QBuffer b(&m_data);
                b.open(QIODevice::WriteOnly);
                im.save(&b, "JPEG", 85);
                m_name = fi.completeBaseName() + ".jpg";
                m_image = true;
                qDebug("Foto verkleinert: %dx%d -> %dx%d, %d Byte", s.width(), s.height(), im.width(), im.height(), m_data.size());
            }
        }
    }
    if (m_data.isEmpty()) {
        if (fi.size() > MAX_BYTES) {
            m_error = QString::fromUtf8("Datei ist zu groß (höchstens 8 MB)");
            emit changed();
            return -1;
        }
        QFile f(path);
        if (!f.open(QIODevice::ReadOnly)) {
            m_error = QString::fromUtf8("Datei lässt sich nicht lesen");
            emit changed();
            return -1;
        }
        m_data = f.readAll();
        m_image = img || ext == "gif";
    }
    emit changed();
    return m_data.size();
}

int Uploader::sendChunk(int uid, int offset, int maxLen)
{
    if (offset < 0 || offset >= m_data.size() || !m_link->isOnline())
        return -1;
    int n = qMin(maxLen, m_data.size() - offset);
    QByteArray h(9, 0);
    h[0] = 'U';
    h[1] = (char)((uid >> 24) & 0xff); h[2] = (char)((uid >> 16) & 0xff); h[3] = (char)((uid >> 8) & 0xff); h[4] = (char)(uid & 0xff);
    h[5] = (char)((offset >> 24) & 0xff); h[6] = (char)((offset >> 16) & 0xff); h[7] = (char)((offset >> 8) & 0xff); h[8] = (char)(offset & 0xff);
    m_link->sendFrame(h + m_data.mid(offset, n));
    return n;
}

int Uploader::pending() const
{
    return (int)m_link->pendingBytes();
}

void Uploader::clear()
{
    m_data.clear();
    m_name.clear();
    m_error.clear();
    m_image = false;
    emit changed();
}
