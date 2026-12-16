#ifndef LOGGER_H
#define LOGGER_H
#include <QString>
// Protokoll nach <dir>/log.txt, letzter Lauf in log_vorher.txt (wie LiveNavi)
void openLog(const QString &dir, const char *version);
#endif
