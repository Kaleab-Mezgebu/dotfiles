// What can be packed and unpacked, for the menu (look.cpp) and for Peek, which does it
#pragma once
#include <QFileInfo>
#include <QRegularExpression>

inline const QRegularExpression &packed()
{
    static const QRegularExpression ends(QStringLiteral("\\.(zip|7z|rar|(tar\\.)?(gz|bz2|xz|zst)|tar|tgz|tbz2?|txz|tzst)$"), QRegularExpression::CaseInsensitiveOption);
    return ends;
}
inline bool canUnpack(const QString &path)
{
    const QFileInfo f(path);
    return packed().match(f.fileName()).hasMatch() && f.isFile() && QFileInfo(f.path()).isWritable();
}
inline bool canPack(const QStringList &files)      // side by side, in a folder where the zip can stand next to them
{
    for (const QString &file : files)
        if (file.isEmpty() || QFileInfo(file).path() != QFileInfo(files.first()).path())
            return false;
    return !files.isEmpty() && QFileInfo(QFileInfo(files.first()).path()).isWritable();
}
