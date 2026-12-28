// A small note in the corner of songs, so one with a cover doesn't look like a photo.
#include <KOverlayIconPlugin>
#include <QUrl>

class Songs : public KOverlayIconPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID "org.kde.overlayicon.songs" FILE "songs.json")
public:
    QStringList getOverlays(const QUrl &item) override
    {
        static const QStringList songs{QStringLiteral("mp3"), QStringLiteral("flac"), QStringLiteral("m4a"), QStringLiteral("ogg"), QStringLiteral("oga"),
                                       QStringLiteral("opus"), QStringLiteral("wav"), QStringLiteral("aac"), QStringLiteral("wma"), QStringLiteral("aiff")};
        const QString name = item.fileName();
        const auto dot = name.lastIndexOf(QLatin1Char('.'));
        return dot > 0 && songs.contains(name.mid(dot + 1).toLower()) ? QStringList{QStringLiteral("emblem-song")} : QStringList{};
    }
};

#include "songs.moc"
