// Lets running KDE apps (Dolphin, Kate, ...) follow the theme switcher.
// Loaded through QT_QPA_GENERIC_PLUGINS. When Wallpaper.colors is rewritten, it
// asks the app's own KColorSchemeManager to load that scheme again.
// Uses only public Qt and KConfig API, so updates within Qt 6 / KF6 don't need a rebuild.
#include <KSharedConfig>
#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QGenericPlugin>
#include <QGuiApplication>
#include <QLibrary>
#include <QPalette>
#include <QStandardPaths>
#include <QTimer>
#include <sys/resource.h>

class Follower : public QObject
{
public:
    Follower()
        : m_file(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
                 + QStringLiteral("/color-schemes/Wallpaper.colors"))
        , m_seen(QFileInfo(m_file).lastModified())
    {
        // The file is replaced, not edited, so watch its folder.
        m_watcher.addPath(QFileInfo(m_file).path());
        m_settle.setSingleShot(true);
        m_settle.setInterval(30);
        connect(&m_watcher, &QFileSystemWatcher::directoryChanged, &m_settle, qOverload<>(&QTimer::start));
        connect(&m_settle, &QTimer::timeout, this, &Follower::reload);

        const QString app = QFileInfo(QCoreApplication::applicationFilePath()).fileName();
        if (app == QLatin1String("dolphin")) {
            m_repaint.setSingleShot(true);
            m_repaint.setInterval(0);
            connect(&m_repaint, &QTimer::timeout, this, &Follower::resendPalette);
            qApp->installEventFilter(this);
        }
        // Telegram often crashes while closing (its own bug, seen since October 2026, harmless). Without
        // this, each crash writes a 400 MB report that slows down the next app you open.
        if (app == QLatin1String("Telegram")) {
            rlimit size;
            getrlimit(RLIMIT_CORE, &size);
            size.rlim_cur = 0;
            setrlimit(RLIMIT_CORE, &size);
        }
        // The premium look, only in apps it was made for: see files-look/
        static const QStringList looks = {QStringLiteral("dolphin"), QStringLiteral("kate"), QStringLiteral("kwrite")};
        if (looks.contains(app)) {
            if (auto start = QLibrary::resolve(QDir::homePath() + QStringLiteral("/.local/lib/qt6/files-look.so"), "startLook"))
                start();
        }
    }

    // A new folder view in Dolphin misses the palette and draws black file names.
    bool eventFilter(QObject *o, QEvent *e) override
    {
        if (e->type() == QEvent::Show && o->inherits("KItemListContainer"))
            m_repaint.start();
        return false;
    }

private:
    void resendPalette()
    {
        // Setting the same palette again is ignored, so change one shade for a moment.
        const QPalette real = QGuiApplication::palette();
        QPalette other = real;
        QColor c = real.color(QPalette::Text);
        c.setRed(c.red() ^ 1);
        other.setColor(QPalette::Text, c);
        QGuiApplication::setPalette(other);
        QGuiApplication::setPalette(real);
    }

    void reload()
    {
        const QDateTime now = QFileInfo(m_file).lastModified();
        if (!now.isValid() || now == m_seen)
            return;
        m_seen = now;
        const auto children = qApp->findChildren<QObject *>();
        for (QObject *o : children) {
            if (o->inherits("KColorSchemeManager")) {
                // KDE caches the file for as long as anything uses it
                KSharedConfig::openConfig(m_file)->reparseConfiguration();
                QMetaObject::invokeMethod(o, "activateSchemeId", Q_ARG(QString, QStringLiteral("Wallpaper")));
                return;
            }
        }
    }

    QString m_file;
    QDateTime m_seen;
    QFileSystemWatcher m_watcher;
    QTimer m_settle;
    QTimer m_repaint;
};

class WallpaperPlugin : public QGenericPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QGenericPluginFactoryInterface_iid FILE "wallpaper.json")
public:
    QObject *create(const QString &, const QString &) override { return new Follower; }
};

#include "wallpaper.moc"
