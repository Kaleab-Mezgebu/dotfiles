// Peek: press Space on a file for a look inside, without opening it. Arrow keys go to the next file.
// Loaded by look.cpp the first time you press Space, so the file explorer starts as fast as before.
#include "unpack.h"
#include <KFileItem>
#include <KIO/Global>
#include <KIO/PreviewJob>
#include <KSyntaxHighlighting/Definition>
#include <KSyntaxHighlighting/Repository>
#include <KSyntaxHighlighting/SyntaxHighlighter>
#include <KSyntaxHighlighting/Theme>
#include <QAudioOutput>
#include <QDirIterator>
#include <QElapsedTimer>
#include <QFontDatabase>
#include <QHeaderView>
#include <QGuiApplication>
#include <QIcon>
#include <QImageReader>
#include <QJsonDocument>
#include <QJsonObject>
#include <QKeyEvent>
#include <QLocale>
#include <QLineEdit>
#include <QMediaMetaData>
#include <QMediaPlayer>
#include <QMimeDatabase>
#include <QMovie>
#include <QPainter>
#include <QPainterPath>
#include <QPlainTextEdit>
#include <QPointer>
#include <QRegularExpression>
#include <QProcess>
#include <QScrollBar>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTextBrowser>
#include <QTextBlock>
#include <QTextList>
#include <QTextTable>
#include <QThreadPool>
#include <QTimer>
#include <QTreeWidget>
#include <QVariantAnimation>
#include <QVideoFrame>
#include <QVideoSink>
#include <QWidget>
#include <atomic>
#include <functional>
#include <memory>

static QFont face(double size, int weight = QFont::Normal)
{
    QFont f(QStringLiteral("Outfit"));
    f.setPixelSize(qRound(size));
    f.setWeight(QFont::Weight(weight));
    return f;
}
static QColor alpha(QColor c, double a)
{
    c.setAlphaF(a);
    return c;
}
static QString bytes(qint64 n)       // as in the list of files
{
    return KIO::convertSize(n);
}
static QString clock(qint64 ms)
{
    const qint64 s = ms / 1000;
    return s >= 3600 ? QStringLiteral("%1:%2:%3").arg(s / 3600).arg(s / 60 % 60, 2, 10, QLatin1Char('0')).arg(s % 60, 2, 10, QLatin1Char('0'))
                     : QStringLiteral("%1:%2").arg(s / 60).arg(s % 60, 2, 10, QLatin1Char('0'));
}
static QColor themed(const QString &name)
{
    static QJsonObject all;
    static QDateTime when;
    const QFileInfo file(QDir::homePath() + QStringLiteral("/.config/theme/current.json"));
    if (file.lastModified() != when) {
        QFile f(file.filePath());
        if (f.open(QFile::ReadOnly))
            all = QJsonDocument::fromJson(f.readAll()).object().value(QStringLiteral("colors")).toObject();
        when = file.lastModified();
    }
    return QColor(all.value(name).toString(QStringLiteral("#8f93b3")));
}

// ---- What fills a folder ----
enum Kind { Photos, Films, Music, Documents, Code, Archives, Other, Kinds };
static const char *const kindName[Kinds] = {"Photos", "Films", "Music", "Documents", "Code", "Archives", "Everything else"};
static const char *const kindColour[Kinds] = {"accent", "magenta", "yellow", "blue", "green", "red", "muted"};
// Its colour; a theme whose accent is close to one of the others gets the spare one, so no two look alike
static QColor colourOf(int kind)
{
    const QColor own = themed(QLatin1String(kindColour[kind])), accent = themed(QStringLiteral("accent"));
    if (kind == Photos || kind == Other || accent.hslSaturationF() < 0.12)
        return own;
    auto close = [&accent](const QColor &c) { const int gap = qAbs(c.hslHue() - accent.hslHue()); return qMin(gap, 360 - gap) < 24; };
    const QColor spare = themed(QStringLiteral("cyan"));
    return !close(own) ? own : !close(spare) ? spare : themed(QStringLiteral("text"));
}
struct Inside {
    qint64 size[Kinds] = {}, total = 0;
    int files = 0, folders = 0;
    bool done = false;
    QList<QPair<qint64, QString>> largest;
    QStringList photos;
};
Q_DECLARE_METATYPE(Inside)

static Kind kindOf(const QString &suffix)
{
    static const QHash<QString, Kind> known = [] {
        QHash<QString, Kind> h;
        auto add = [&h](Kind k, const char *all) { for (const QString &s : QString::fromLatin1(all).split(QLatin1Char(' '))) h[s] = k; };
        add(Photos, "jpg jpeg png gif webp avif heic svg bmp tif tiff raw cr2 nef arw dng xcf kra psd ico jxl");
        add(Films, "mp4 mkv webm mov avi m4v wmv flv ts mpg mpeg ogv 3gp srt");
        add(Music, "mp3 flac ogg opus m4a wav aac wma mid aiff");
        add(Documents, "pdf doc docx odt rtf txt md xls xlsx ods csv ppt pptx odp epub mobi tex");
        add(Code, "c cc cpp h hpp rs py js ts tsx jsx java kt go rb php lua sh bash fish css scss html htm xml json yaml yml toml qml sql vue dart swift cs");
        add(Archives, "zip gz xz zst bz2 7z rar tar tgz iso img deb rpm jar apk qcow2");
        return h;
    }();
    return known.value(suffix, Other);
}

// ---- Unpacking: next to the archive, in a folder of its own unless it holds only one thing. And packing, into one zip ----
// It is put together in a hidden folder first, so nothing half finished is ever left and nothing is overwritten.
class Job : public QObject
{
    Q_OBJECT
public:
    enum State { Working, Locked, Failed };     // Locked: it needs a password from you
    const bool packs;
    State state = Working;
    bool wrong = false;         // the password you gave
    QString now, why;
    QStringList all, out;
    inline static QPointer<Job> job;     // one at a time

    explicit Job(const QStringList &files, bool pack = false, bool secret = false)
        : QObject(QCoreApplication::instance()), packs(pack), all(files), m_left(pack ? files.first(1) : files)
    {
        job = this;
        connect(QCoreApplication::instance(), &QCoreApplication::aboutToQuit, this, [this] { stop(); });
        m_tick.setInterval(200);
        connect(&m_tick, &QTimer::timeout, this, [this] { measure(); });
        m_since.start();
        if (secret) {       // first the password for the new zip
            now = m_left.takeFirst();
            state = Locked;
            QMetaObject::invokeMethod(this, &Job::changed, Qt::QueuedConnection);
        } else
            next();
    }
    ~Job() override { stop(); }
    qint64 age() const { return m_since.elapsed(); }
    int percent() const { return m_percent; }
    void password(const QString &word)
    {
        m_word = word;
        begin();
    }

Q_SIGNALS:
    void changed();
    void finished();

private:
    void stop()
    {
        m_tick.stop();
        if (m_run) {
            m_run->disconnect(this);
            m_run->kill();
            if (m_run->state() != QProcess::NotRunning)
                m_run->waitForFinished(1000);
            m_run->deleteLater();
            m_run = nullptr;
        }
        if (auto old = std::move(m_stage))       // a lot of files take a while to go
            QThreadPool::globalInstance()->start([old] { old->remove(); });
        m_stage.reset();
    }
    void next()
    {
        m_word.clear();
        if (m_left.isEmpty() && !m_bad.isEmpty()) {      // the others are done
            why = QStringLiteral("Not possible: ") + m_bad.join(QStringLiteral(", "));
            state = Failed;
            Q_EMIT changed();
            return;
        }
        if (m_left.isEmpty()) {
            job.clear();
            deleteLater();
            Q_EMIT finished();
            return;
        }
        now = m_left.takeFirst();
        begin();
    }
    void begin()
    {
        stop();
        state = Working;
        wrong = false;
        m_percent = 0;
        const QFileInfo f(now);
        sweep(f.path());
        m_stage = std::make_shared<QTemporaryDir>(f.path() + QStringLiteral("/.unpack-%1-XXXXXX").arg(QCoreApplication::applicationPid()));
        if (!m_stage->isValid())
            return fail(QStringLiteral("Can't write in this folder"));
        const QString ends = packed().match(f.fileName()).captured(1).toLower();
        static const QHash<QString, QString> alone = {{QStringLiteral("gz"), QStringLiteral("gzip")}, {QStringLiteral("bz2"), QStringLiteral("bzip2")}, {QStringLiteral("xz"), QStringLiteral("xz")}, {QStringLiteral("zst"), QStringLiteral("zstd")}};
        m_run = new QProcess(this);
        auto env = QProcessEnvironment::systemEnvironment();
        env.insert(QStringLiteral("LC_ALL"), QStringLiteral("C.UTF-8"));
        m_run->setProcessEnvironment(env);
        m_run->setUnixProcessParameters(QProcess::UnixProcessFlag::CreateNewSession);       // so it asks us for a password, not a terminal
        connect(m_run, &QProcess::finished, this, [this](int code, QProcess::ExitStatus how) { done(how == QProcess::NormalExit && code == 0); });
        connect(m_run, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) fail(QStringLiteral("The program for this kind is missing")); });
        m_said.clear();
        connect(m_run, &QProcess::readyReadStandardError, this, [this] { m_said = (m_said + m_run->readAllStandardError()).right(4000); });
        if (packs) {
            QFile list(m_stage->filePath(QStringLiteral("list")));      // names can start with anything, and be many
            if (!list.open(QFile::WriteOnly))
                return fail(QStringLiteral("Can't write in this folder"));
            for (const QString &file : std::as_const(all))
                list.write(QFile::encodeName(QFileInfo(file).fileName()) + '\0');
            list.close();
            weigh();
            QStringList how{QStringLiteral("--format"), QStringLiteral("zip")};
            if (!m_word.isEmpty())
                how << QStringLiteral("--options") << QStringLiteral("zip:encryption=aes256");
            m_run->start(QStringLiteral("bsdtar"), how + QStringList{QStringLiteral("-C"), f.path(), QStringLiteral("-cf"), m_stage->filePath(QStringLiteral("zip")), QStringLiteral("--null"), QStringLiteral("-T"), list.fileName()});
        } else if (alone.contains(ends)) {     // one file, only made smaller
            m_run->setStandardOutputFile(m_stage->filePath(name()));
            m_run->start(alone[ends], {QStringLiteral("-dc"), QStringLiteral("--"), now});
        } else
            m_run->start(QStringLiteral("bsdtar"), {QStringLiteral("--exclude"), QStringLiteral("__MACOSX"), QStringLiteral("-xf"), now, QStringLiteral("-C"), m_stage->path()});
        if (!m_run)
            return;
        m_run->write(m_word.toUtf8() + '\n');
        m_run->closeWriteChannel();
        m_tick.start();
        Q_EMIT changed();
    }
    static void sweep(const QString &dir)       // what a power cut left here
    {
        static const QRegularExpression ours(QStringLiteral("^\\.unpack-(\\d+)-\\w{6}$"));
        for (const QString &old : QDir(dir).entryList({QStringLiteral(".unpack-*")}, QDir::Dirs | QDir::Hidden | QDir::NoSymLinks))
            if (const auto m = ours.match(old); m.hasMatch() && !QFileInfo::exists(QStringLiteral("/proc/") + m.captured(1)))
                QThreadPool::globalInstance()->start([path = dir + QLatin1Char('/') + old] { QDir(path).removeRecursively(); });
    }
    QString name() const { return QFileInfo(now).fileName().remove(packed()); }
    QString zipName() const     // after the only thing in it, or the folder they are in
    {
        const QFileInfo f(now);
        const QString only = f.isDir() || f.completeBaseName().isEmpty() ? f.fileName() : f.completeBaseName();
        const QString folder = f.path() == QDir::homePath() ? QString() : QFileInfo(f.path()).fileName();
        return (all.size() == 1 ? only : folder.isEmpty() ? QStringLiteral("Files") : folder) + QStringLiteral(".zip");
    }
    void weigh()        // how much there is to pack, counted meanwhile
    {
        m_total = std::make_shared<std::atomic<qint64>>(0);
        QThreadPool::globalInstance()->start([total = m_total, files = all] {
            qint64 sum = 0;
            for (const QString &file : files) {
                const QFileInfo f(file);
                if (f.isSymLink() || !f.isDir()) {
                    sum += f.isSymLink() ? 0 : f.size();
                    continue;
                }
                for (QDirIterator in(file, QDir::Files | QDir::Hidden | QDir::NoSymLinks, QDirIterator::Subdirectories); in.hasNext() && total.use_count() > 1;)
                    sum += in.nextFileInfo().size();
            }
            *total = sum;
        });
    }
    static QString unused(const QString &path)
    {
        QString p = path;
        const QFileInfo f(path);
        const bool dir = f.isDir();
        for (int n = 2; QFileInfo::exists(p) || QFileInfo(p).isSymLink(); ++n)
            p = f.path() + QLatin1Char('/') + (dir || f.suffix().isEmpty() ? f.fileName() + QStringLiteral(" %1").arg(n) : f.completeBaseName() + QStringLiteral(" %1.").arg(n) + f.suffix());
        return p;
    }
    void done(bool fine)
    {
        m_tick.stop();
        m_run->deleteLater();
        m_run = nullptr;
        if (packs) {
            const QString to = unused(QFileInfo(now).path() + QLatin1Char('/') + zipName());
            if (!fine)
                return fail(m_said.toLower().contains("no space") ? QStringLiteral("Not enough room on this drive") : m_said.contains("Permission denied") ? QStringLiteral("You're not allowed to read some of it") : QStringLiteral("Not everything in it can be packed"));
            if (!QFile::rename(m_stage->filePath(QStringLiteral("zip")), to))
                return fail(QStringLiteral("Can't write in this folder"));
            stop();
            out << to;
            return next();
        }
        if (!fine) {
            if (m_said.contains("assphrase") || !m_word.isEmpty()) {
                wrong = !m_word.isEmpty();
                stop();
                state = Locked;
                Q_EMIT changed();
                return;
            }
            const QByteArray said = m_said.toLower();
            return fail(said.contains("no space") ? QStringLiteral("Not enough room on this drive") : said.contains("ncrypt") ? QStringLiteral("Locked in a way only Ark can open")
                        : said.contains("contains '..'") ? QStringLiteral("Not safe: it wants to write outside its folder") : QStringLiteral("It is damaged, or not complete"));
        }
        const QString dir = QFileInfo(now).path();
        const QStringList in = QDir(m_stage->path()).entryList(QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot);
        if (in.isEmpty())
            return fail(QStringLiteral("There is nothing in it"));
        QString to = unused(dir + QLatin1Char('/') + (in.size() == 1 ? in.first() : name()));
        if (in.size() == 1 && QFile::rename(m_stage->filePath(in.first()), to)) {
            m_stage.reset();
        } else {
            to = unused(dir + QLatin1Char('/') + name());
            QFile::setPermissions(m_stage->path(), QFile::permissions(dir));
            if (!QFile::rename(m_stage->path(), to))
                return fail(QStringLiteral("Can't write in this folder"));
            m_stage->setAutoRemove(false);
            m_stage.reset();
        }
        out << to;
        next();
    }
    void fail(const QString &text)
    {
        stop();
        if (all.size() > 1 && !packs) {
            m_bad << QFileInfo(now).fileName();
            QTimer::singleShot(0, this, [this] { next(); });
            return;
        }
        why = text;
        state = Failed;
        QMetaObject::invokeMethod(this, &Job::changed, Qt::QueuedConnection);
    }
    void measure()      // how far it has read
    {
        if (!m_run)
            return;
        const QString proc = QStringLiteral("/proc/%1/").arg(m_run->processId());
        if (packs) {
            QFile io(proc + QStringLiteral("io"));
            const qint64 total = *m_total;
            if (total > 0 && io.open(QFile::ReadOnly))      // rchar: 123
                m_percent = qBound(m_percent, int(io.readLine().mid(7).trimmed().toLongLong() * 100 / total), 99);
            Q_EMIT changed();
            return;
        }
        const qint64 size = QFileInfo(now).size();
        const QString self = QFileInfo(now).canonicalFilePath();
        for (const QString &fd : QDir(proc + QStringLiteral("fd")).entryList(QDir::Files | QDir::System))
            if (size > 0 && QFile::symLinkTarget(proc + QStringLiteral("fd/") + fd) == self) {
                QFile info(proc + QStringLiteral("fdinfo/") + fd);
                if (info.open(QFile::ReadOnly))
                    m_percent = qBound(m_percent, int(info.readLine().mid(4).trimmed().toLongLong() * 100 / size), 99);
            }
        Q_EMIT changed();
    }

    QStringList m_left, m_bad;
    QString m_word;
    QByteArray m_said;
    QPointer<QProcess> m_run;
    std::shared_ptr<QTemporaryDir> m_stage;
    std::shared_ptr<std::atomic<qint64>> m_total;
    QTimer m_tick;
    QElapsedTimer m_since;
    int m_percent = 0;
};

class Peek;
extern "C" void peekOpen(QWidget *window, QWidget *view, const KFileItemList *items);

class Peek : public QWidget
{
    Q_OBJECT
public:
    Peek(QWidget *window, QWidget *view)
        : QWidget(window), m_view(view)
    {
        setObjectName(QStringLiteral("peek"));
        setFocusPolicy(Qt::StrongFocus);
        setMouseTracking(true);
        setGeometry(window->rect());
        window->installEventFilter(this);
        backdrop();
        m_show.setDuration(190);
        m_show.setEasingCurve(QEasingCurve::OutCubic);
        connect(&m_show, &QVariantAnimation::valueChanged, this, [this](const QVariant &v) { m_t = v.toDouble(); update(); });
        connect(&m_show, &QVariantAnimation::finished, this, [this] {
            if (m_closing)
                deleteLater();
            else if (m_page)
                m_page->show();
        });
        m_swap.setDuration(170);
        m_swap.setStartValue(0.0);
        m_swap.setEndValue(1.0);
        m_swap.setEasingCurve(QEasingCurve::OutCubic);
        connect(&m_swap, &QVariantAnimation::valueChanged, this, [this](const QVariant &v) { m_new = v.toDouble(); update(); });
        show();
        raise();
        setFocus();
        run(0, 1);
    }
    ~Peek() override
    {
        // What is still running must not report back to a preview that is half gone
        *m_stop = true;
        ++m_turn;
        silence();
        for (QProcess *p : findChildren<QProcess *>())
            p->disconnect(this);
    }

    void leave()
    {
        if (m_closing)
            return;
        if (m_word)
            m_word->hide();
        m_gone = grab();        // what you saw is what fades away
        m_closing = true;
        if (auto *job = Job::job.data(); job && job->state != Job::Working)       // no longer asked for; one at work goes on
            delete job;
        clear();
        if (m_view)
            m_view->setFocus();
        run(m_t, 0);
    }
    bool closing() const { return m_closing; }

    void follow()       // the job, as it goes
    {
        const auto *job = Job::job.data();
        const bool ask = job && job->state == Job::Locked && !m_closing && about(job);
        if (ask && !m_word) {
            m_word = new QLineEdit(this);
            m_word->setFont(face(13.5));
            m_word->installEventFilter(this);
        }
        if (ask) {
            const QColor ink = QGuiApplication::palette().color(QPalette::WindowText), edge = job->wrong ? themed(QStringLiteral("red")) : themed(QStringLiteral("accent"));
            m_word->setStyleSheet(QStringLiteral("QLineEdit { background: %1; color: %2; border: 1px solid %3; border-radius: 16px; padding: 0 14px; }")
                .arg(alpha(ink, 0.08).name(QColor::HexArgb), ink.name(), edge.name()));
            m_word->setEchoMode(job->packs ? QLineEdit::Normal : QLineEdit::Password);     // a new one you want to see, to be sure of it
            m_word->setPlaceholderText(job->packs ? QStringLiteral("Choose a password, then Enter") : job->wrong ? QStringLiteral("Not this one, try again") : job->all.size() > 1 ? QStringLiteral("Password for ") + QFileInfo(job->now).fileName() : QStringLiteral("Password"));
            m_word->setGeometry(wordAt(card()));
            m_word->show();
            m_word->setFocus();
        } else if (m_word) {
            const bool had = m_word->hasFocus();
            m_word->hide();
            if (had)
                setFocus();
        }
        update();
    }
    double under() const { return m_isFolder && m_extra.isEmpty() ? 36 : 50; }        // the button: below the name, and what is said about it
    QRect wordAt(const QRectF &card) const { return QRectF((width() - 280) / 2, card.bottom() + 16 + under(), 280, 32).toRect(); }
    bool about(const Job *job) const { return !m_items.isEmpty() && job->all.contains(m_items.first().localPath()); }
    static QStringList paths(const KFileItemList &items)
    {
        QStringList files;
        for (const KFileItem &i : items)
            files << i.localPath();
        return files;
    }
    void zip()          // pack, unpack, or stop it
    {
        auto *job = Job::job.data();
        if (job && about(job) && job->state == Job::Working) {
            delete job;         // enough
            update();
            return;
        }
        if (!(m_canUnpack || m_canPack) || (job && job->state == Job::Working))
            return;
        delete job;
        watch(new Job(paths(m_items), !m_canUnpack), parentWidget(), m_view, {});
    }
    static void watch(Job *job, QWidget *window, QWidget *view, const KFileItemList &open);

    void look(const KFileItemList &items)
    {
        if (m_closing || items.isEmpty())
            return;
        QList<QUrl> now;
        for (const KFileItem &i : items)
            now << i.url();
        if (now == m_urls)
            return;
        m_urls = now;
        m_old = m_shownCard.isEmpty() ? QPixmap() : m_last;
        m_oldCard = m_shownCard;
        clear();
        m_items = items;
        m_swap.stop();
        m_new = 1;
        begin();
        m_canUnpack = std::all_of(items.cbegin(), items.cend(), [](const KFileItem &i) { return canUnpack(i.localPath()); });
        m_canPack = m_isFolder && !m_canUnpack && canPack(paths(items));
        if (auto *job = Job::job.data(); job && job->state != Job::Working && !about(job))        // you went on to something else
            delete job;
        follow();
        if (!m_oldCard.isEmpty() && !m_old.isNull())
            m_swap.start();
        update();
    }

protected:
    bool eventFilter(QObject *o, QEvent *e) override
    {
        if (o == parentWidget() && e->type() == QEvent::Resize) {
            setGeometry(parentWidget()->rect());
            hide();
            backdrop();
            show();
            setFocus();
            place();
            follow();
        }
        if (o == m_word && e->type() == QEvent::KeyPress) {
            const int key = static_cast<QKeyEvent *>(e)->key();
            if (key == Qt::Key_Escape) {
                leave();
                return true;
            }
            if (key == Qt::Key_Return || key == Qt::Key_Enter) {
                const QString word = m_word->text();
                m_word->clear();
                if (!word.isEmpty() && Job::job)
                    Job::job->password(word);
                return true;
            }
            if (key == Qt::Key_Up || key == Qt::Key_Down)
                return true;
        }
        if (o == m_page && e->type() == QEvent::KeyPress && keys(static_cast<QKeyEvent *>(e)))
            return true;
        return QWidget::eventFilter(o, e);
    }

    void keyPressEvent(QKeyEvent *e) override
    {
        if (!keys(e))
            e->accept();        // nothing behind may react
    }

    bool keys(QKeyEvent *e)
    {
        switch (e->key()) {
        case Qt::Key_Space:
            if (e->isAutoRepeat())
                return true;
            [[fallthrough]];
        case Qt::Key_Escape:
        case Qt::Key_Q:
            leave();
            return true;
        case Qt::Key_Left:
        case Qt::Key_Right:
        case Qt::Key_Up:
        case Qt::Key_Down:
        case Qt::Key_Home:
        case Qt::Key_End:
            forward(e->key());
            return true;
        case Qt::Key_Return:
        case Qt::Key_Enter:
            leave();
            forward(Qt::Key_Return);
            return true;
        case Qt::Key_T:
            theme();
            return true;
        case Qt::Key_U:
        case Qt::Key_Z:
            if (m_canUnpack == (e->key() == Qt::Key_U))
                zip();
            return true;
        case Qt::Key_K:
        case Qt::Key_P:
            if (m_player)
                toggle();
            return true;
        case Qt::Key_PageDown:
        case Qt::Key_PageUp:
            turn(e->key() == Qt::Key_PageDown ? 1 : -1);
            return m_page == nullptr;
        }
        return false;
    }

    void mousePressEvent(QMouseEvent *e) override
    {
        for (const Pill &p : std::as_const(m_pills))
            if (p.rect.contains(e->position())) {
                const auto act = p.act;
                act();
                return;
            }
        if (!m_shownCard.contains(e->position())) {
            leave();
            return;
        }
        if (m_player) {
            if (e->position().y() > m_shownCard.bottom() - 26) {
                m_seeking = true;
                seek(e->position().x());
            } else
                toggle();
        }
    }
    void mouseReleaseEvent(QMouseEvent *) override { m_seeking = false; }
    void mouseDoubleClickEvent(QMouseEvent *e) override
    {
        if (m_shownCard.contains(e->position())) {
            leave();
            forward(Qt::Key_Return);
        }
    }
    void mouseMoveEvent(QMouseEvent *e) override
    {
        if (m_seeking)
            seek(e->position().x());
        m_mouse = e->position();
        bool hand = false;
        for (const Pill &p : std::as_const(m_pills))
            hand |= p.rect.contains(m_mouse);
        setCursor(hand ? Qt::PointingHandCursor : Qt::ArrowCursor);
        update();
    }
    void wheelEvent(QWheelEvent *e) override
    {
        m_wheel += e->angleDelta().y();
        if (qAbs(m_wheel) >= 120) {
            turn(m_wheel < 0 ? 1 : -1);
            m_wheel = 0;
        }
    }

    void develop()      // only the frames that are really shown become a picture
    {
        if (m_film.isValid())
            m_picture = m_film.toImage();
        m_film = QVideoFrame();
    }

    void paintEvent(QPaintEvent *) override
    {
        if (m_closing) {
            QPainter p(this);
            p.setOpacity(m_t);
            p.drawPixmap(0, 0, m_gone);
            return;
        }
        develop();
        const QPalette pal = QGuiApplication::palette();
        const QColor bg = pal.color(QPalette::Window), ink = pal.color(QPalette::WindowText);
        QPainter p(this);
        p.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
        p.setOpacity(m_t);
        p.drawPixmap(rect(), m_blur);
        p.fillRect(rect(), alpha(bg, 0.72));
        const double s = 0.955 + 0.045 * m_t;
        p.translate(rect().center());
        p.scale(s, s);
        p.translate(-rect().center());

        const QRectF to = card();
        QRectF now = to;
        if (m_swap.state() == QAbstractAnimation::Running && !m_oldCard.isEmpty()) {        // the card grows into its new shape
            auto mix = [this](double a, double b) { return a + (b - a) * m_new; };
            now = QRectF(QPointF(mix(m_oldCard.left(), to.left()), mix(m_oldCard.top(), to.top())), QPointF(mix(m_oldCard.right(), to.right()), mix(m_oldCard.bottom(), to.bottom())));
            m_frame = now;
        }
        m_shownCard = to;
        for (int i = 4; i > 0; --i) {       // a soft shadow
            p.setPen(Qt::NoPen);
            p.setBrush(QColor(0, 0, 0, 13));
            p.drawRoundedRect(now.adjusted(-i * 3, -i * 3 + 5, i * 3, i * 3 + 5), 14 + i * 3, 14 + i * 3);
        }
        QPainterPath round;
        round.addRoundedRect(now, 14, 14);
        p.save();
        p.setClipPath(round);
        p.fillRect(now, themed(QStringLiteral("raised")));
        if (now != to && !m_old.isNull())
            p.drawPixmap(now, m_old, m_old.rect());
        p.setOpacity(m_t * (m_old.isNull() || m_oldCard.isEmpty() ? 1.0 : m_new));
        inside(p, now, ink);
        p.restore();
        p.setPen(alpha(ink, 0.1));
        p.setBrush(Qt::NoBrush);
        p.drawRoundedRect(now.adjusted(0.5, 0.5, -0.5, -0.5), 14, 14);
        caption(p, to, ink, bg);
    }

private:
    struct Pill { QRectF rect; std::function<void()> act; };

    void run(double from, double to)
    {
        m_show.stop();
        m_show.setStartValue(from);
        m_show.setEndValue(to);
        m_show.start();
    }

    // The window behind, out of focus
    void backdrop()
    {
        const QImage small = parentWidget()->grab().toImage().scaled(qMax(8, width() / 14), qMax(8, height() / 14), Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        const QImage half = small.scaled(qMax(4, small.width() / 2), qMax(4, small.height() / 2), Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        m_blur = QPixmap::fromImage(half.scaled(small.size() * 4, Qt::IgnoreAspectRatio, Qt::SmoothTransformation));
    }

    void clear()
    {
        if (!m_closing && !m_shownCard.isEmpty()) {
            const double r = devicePixelRatioF();       // remembered, to fade over from
            QPixmap pm((m_shownCard.size() * r).toSize());
            pm.setDevicePixelRatio(r);
            pm.fill(themed(QStringLiteral("raised")));
            QPainter p(&pm);
            p.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
            if (m_page)
                p.drawPixmap(0, 0, m_page->grab());
            else
                inside(p, QRectF(QPointF(0, 0), m_shownCard.size()), QGuiApplication::palette().color(QPalette::WindowText));
            p.end();
            m_last = pm;
            m_old = pm;
        }
        ++m_turn;
        *m_stop = true;
        m_stop = std::make_shared<std::atomic_bool>(false);
        delete m_page;
        m_page = nullptr;
        silence();
        delete m_movie;
        m_movie = nullptr;
        m_picture = QImage();
        m_film = QVideoFrame();
        m_size = QSizeF();
        m_wanted = QSizeF();
        m_extra.clear();
        m_colours.clear();
        m_isPicture = m_isPdf = m_isFolder = m_isFont = m_isSound = false;
        m_family.clear();
        m_inside = Inside();
        m_thumbs.clear();
        m_pageNow = m_pages = 1;
        m_canTheme = m_canUnpack = m_canPack = false;
    }

    QSizeF most() const { return QSizeF(qMax(200, width() - 80), qMax(140, height() - 170)); }

    QRectF card() const
    {
        QSizeF s = m_wanted;
        if (m_size.isValid() && !m_size.isEmpty()) {
            s = m_size;
            const QSizeF room = most();
            if (s.width() > room.width() || s.height() > room.height() || m_player)
                s.scale(room, Qt::KeepAspectRatio);
        }
        if (s.isEmpty())
            s = QSizeF(300, 260);
        s = s.boundedTo(most());
        return QRectF(QPointF(qRound((width() - s.width()) / 2), qRound((height() - 96 - s.height()) / 2) + 6), s);
    }

    template<typename Work, typename Then> void away(Work work, Then then)      // off the main thread, and only if still wanted
    {
        const int turn = m_turn;
        const QPointer<Peek> me(this);
        QThreadPool::globalInstance()->start([=] {
            auto result = work();
            QMetaObject::invokeMethod(qApp, [=] { if (me && me->m_turn == turn) then(result); });
        });
    }

    void begin()
    {
        const KFileItem item = m_items.first();
        const QString path = item.localPath(), mime = item.mimetype();
        if (m_items.size() > 1 || (item.isDir() && !path.isEmpty())) {
            m_isFolder = true;
            m_wanted = QSizeF(600, 372);
            QStringList all;
            for (const KFileItem &i : std::as_const(m_items))
                if (!i.localPath().isEmpty())
                    all << i.localPath();
            count(all);
            return;
        }
        m_icon = QIcon::fromTheme(item.iconName(), QIcon::fromTheme(QStringLiteral("unknown")));
        if (path.isEmpty() || !item.isFile())
            return;
        if (mime.startsWith(QLatin1String("image/")))
            picture(path);
        else if (mime.startsWith(QLatin1String("video/")) || mime.startsWith(QLatin1String("audio/")))
            play(path, mime.startsWith(QLatin1String("audio/")));
        else if (mime == QLatin1String("application/pdf"))
            pdf(path);
        else if (mime.startsWith(QLatin1String("font/")) || mime.contains(QLatin1String("x-font")))
            letters(path);
        else if (item.currentMimeType().inherits(QStringLiteral("text/plain")) || mime == QLatin1String("application/x-zerosize"))
            text(path, mime);
        else if (kindOf(QFileInfo(path).suffix().toLower()) == Archives)
            archive(path);
        else
            other();
    }

    // ---- Pictures ----
    void picture(const QString &path)
    {
        m_isPicture = true;
        QImageReader probe(path);
        probe.setAutoTransform(true);
        QSize size = probe.size();
        if (probe.transformation() & QImageIOHandler::TransformationRotate90)
            size.transpose();
        if (probe.supportsAnimation() && probe.imageCount() > 1) {
            m_movie = new QMovie(path, {}, this);
            connect(m_movie, &QMovie::frameChanged, this, [this] { update(); });
            m_size = size;
            m_movie->start();
        } else if (size.isValid()) {
            const double r = devicePixelRatioF();
            const bool drawn = path.endsWith(QLatin1String("svg"), Qt::CaseInsensitive);
            m_size = drawn ? QSizeF(size).scaled(most(), Qt::KeepAspectRatio) : QSizeF(size) / r;
            const QSize fit = card().size().toSize() * r;
            away([=] {
                QImageReader reader(path);
                reader.setAutoTransform(true);
                QSize want = fit;
                if (reader.transformation() & QImageIOHandler::TransformationRotate90)
                    want.transpose();
                if (drawn || reader.size().width() > want.width())
                    reader.setScaledSize(reader.size().scaled(want, Qt::KeepAspectRatio));
                return reader.read();
            }, [this](const QImage &image) {
                if (image.isNull())
                    return other();
                m_picture = image;
                update();
            });
        } else
            other();
        if (size.isValid())
            m_extra = QStringLiteral("%1 × %2").arg(size.width()).arg(size.height());
        // The colours your desktop would get
        static const QStringList fits = {QStringLiteral("png"), QStringLiteral("jpg"), QStringLiteral("jpeg"), QStringLiteral("webp"), QStringLiteral("gif")};
        const QString maker = QDir::homePath() + QStringLiteral("/.config/theme/files-look/make-theme.py");
        if (!fits.contains(QFileInfo(path).suffix().toLower()) || !QFile::exists(maker))
            return;
        m_canTheme = true;
        m_worn = path == m_made && !m_before.isEmpty() && worn(path);
        const int turn = m_turn;
        QTimer::singleShot(220, this, [=, this] {       // not for every picture you only pass
            if (turn != m_turn)
                return;
            auto *ask = new QProcess(this);
            connect(ask, &QProcess::finished, this, [=, this] {
                ask->deleteLater();
                if (turn != m_turn)
                    return;
                const QJsonObject c = QJsonDocument::fromJson(ask->readAllStandardOutput()).object();
                for (const char *name : {"bg", "text", "accent", "accent2", "magenta", "yellow"})
                    if (c.contains(QLatin1String(name)))
                        m_colours << QColor(c.value(QLatin1String(name)).toString());
                update();
            });
            ask->start(maker, {QStringLiteral("colours"), path});
        });
    }

    static QString wallpaper()
    {
        QFile f(QDir::homePath() + QStringLiteral("/.config/theme/current.json"));
        return f.open(QFile::ReadOnly) ? QJsonDocument::fromJson(f.readAll()).object().value(QStringLiteral("path")).toString() : QString();
    }
    // Is this photo, or the copy that was made of it, the wallpaper now?
    static bool worn(const QString &photo)
    {
        return !photo.isEmpty() && QFileInfo(wallpaper()).completeBaseName().startsWith(QFileInfo(photo).completeBaseName());
    }

    void theme()
    {
        if (!m_isPicture || !m_canTheme || m_making)
            return;
        const QString path = m_items.first().localPath();
        const QString maker = QDir::homePath() + QStringLiteral("/.config/theme/files-look/make-theme.py");
        QString to = path;
        const bool trying = worn(m_made);
        if (trying && m_made == path && !m_before.isEmpty()) {      // again: back to how it was
            to = m_before;
            m_made.clear();
        } else {
            if (!trying)        // the theme you had before the first photo you tried
                m_before = wallpaper();
            m_made = path;
        }
        m_making = true;
        auto *make = new QProcess(qApp);         // it finishes its work, also when the preview is closed meanwhile
        connect(make, &QProcess::finished, make, [make] { m_making = false; make->deleteLater(); });
        connect(make, &QProcess::errorOccurred, make, [make](QProcess::ProcessError e) {
            if (e == QProcess::FailedToStart) {
                m_making = false;
                make->deleteLater();
            }
        });
        connect(make, &QProcess::finished, this, [this] {
            m_worn = m_items.first().localPath() == m_made && worn(m_made);
            QTimer::singleShot(120, this, [this] { update(); });
        });
        make->start(maker, {to});
        update();
    }

    // ---- Films and music ----
    void play(const QString &path, bool sound)
    {
        m_isSound = sound;
        m_wanted = sound ? QSizeF(340, 340) : QSizeF(640, 360);
        m_player = new QMediaPlayer(this);
        auto *out = new QAudioOutput(m_player);
        out->setVolume(0.8);
        m_player->setAudioOutput(out);
        if (!sound) {
            auto *sink = new QVideoSink(m_player);
            m_player->setVideoSink(sink);
            // One more picture can still be on its way after the film was left: it must not land on the next file
            connect(sink, &QVideoSink::videoFrameChanged, this, [this, turn = m_turn](const QVideoFrame &frame) {
                if (turn != m_turn || !m_player || !frame.isValid())
                    return;
                m_film = frame;
                if (m_size.isEmpty()) {
                    m_size = frame.size();
                    update();
                }
                update(m_shownCard.toAlignedRect());
            });
        }
        connect(m_player, &QMediaPlayer::metaDataChanged, this, [this, turn = m_turn] {
            if (turn != m_turn || !m_player)
                return;
            const QMediaMetaData d = m_player->metaData();
            if (m_isSound) {
                m_picture = d.value(QMediaMetaData::CoverArtImage).value<QImage>();
                QStringList who;
                for (auto key : {QMediaMetaData::Title, QMediaMetaData::ContributingArtist, QMediaMetaData::AlbumTitle})
                    if (const QString v = d.stringValue(key); !v.isEmpty())
                        who << v;
                m_extra = who.join(QStringLiteral("  ·  "));
            } else if (const QSize s = d.value(QMediaMetaData::Resolution).toSize(); s.isValid()) {
                m_extra = QStringLiteral("%1 × %2").arg(s.width()).arg(s.height());
            }
            update();
        });
        connect(m_player, &QMediaPlayer::positionChanged, this, [this] { update(m_shownCard.toAlignedRect()); });
        connect(m_player, &QMediaPlayer::errorOccurred, this, [this] { QTimer::singleShot(0, this, [this, turn = m_turn] { if (turn == m_turn && m_player) other(); }); });
        m_player->setSource(QUrl::fromLocalFile(path));
        m_player->play();
    }
    void silence()
    {
        QMediaPlayer *old = std::exchange(m_player, nullptr);
        if (!old)
            return;
        old->disconnect(this);      // it may still have things to say, but not to us
        if (QVideoSink *sink = old->videoSink())
            sink->disconnect(this);
        old->stop();
        old->deleteLater();
    }
    void toggle()
    {
        if (m_player->playbackState() == QMediaPlayer::PlayingState)
            m_player->pause();
        else
            m_player->play();
        update();
    }
    void seek(double x)
    {
        if (m_player && m_player->duration() > 0)
            m_player->setPosition(qBound(0.0, (x - m_shownCard.left() - 14) / (m_shownCard.width() - 28), 1.0) * m_player->duration());
    }

    // ---- Text and code, in the theme's colours ----
    void text(const QString &path, const QString &mime)
    {
        QFile f(path);
        if (!f.open(QFile::ReadOnly))
            return;
        const QByteArray raw = f.read(300'000);
        if (raw.left(8000).contains('\0'))       // not text at all, whatever its name says
            return other();
        const QString all = QString::fromUtf8(raw);
        m_wanted = QSizeF(780, 4000);
        QAbstractScrollArea *page;
        if (mime == QLatin1String("text/markdown")) {
            auto *view = new QTextBrowser(this);
            view->setOpenLinks(false);
            view->document()->setBaseUrl(QUrl::fromLocalFile(QFileInfo(path).path() + QLatin1Char('/')));
            view->setFont(face(14.5));
            view->setMarkdown(all);
            view->setHorizontalScrollBarPolicy(Qt::ScrollBarAlwaysOff);
            typeset(view->document());
            page = view;
        } else {
            auto *view = new QPlainTextEdit(this);
            view->setReadOnly(true);
            view->setLineWrapMode(mime == QLatin1String("text/plain") ? QPlainTextEdit::WidgetWidth : QPlainTextEdit::NoWrap);
            QFont mono(QStringLiteral("JetBrains Mono"));
            mono.setPixelSize(13);
            view->setFont(mono);
            view->setPlainText(all);
            static KSyntaxHighlighting::Repository known;
            const auto def = known.definitionForFileName(path);
            if (def.isValid()) {
                auto *colours = new KSyntaxHighlighting::SyntaxHighlighter(view->document());
                const auto ours = known.theme(QStringLiteral("Wallpaper"));
                colours->setTheme(ours.isValid() ? ours : known.defaultTheme(KSyntaxHighlighting::Repository::DarkTheme));
                colours->setDefinition(def);
            }
            const int lines = qMax(1, view->blockCount() - (all.endsWith(QLatin1Char('\n')) ? 1 : 0));
            if (all.isEmpty())
                m_extra = QStringLiteral("Empty");
            else
                m_extra = f.size() > 300'000 ? QStringLiteral("The beginning") : lines == 1 ? QStringLiteral("1 line") : QLocale().toString(lines) + QStringLiteral(" lines");
            m_wanted = QSizeF(780, qMax(200, lines * view->fontMetrics().lineSpacing() + 60));
            page = view;
        }
        page->setFrameShape(QFrame::NoFrame);
        page->setStyleSheet(QStringLiteral("QAbstractScrollArea { background: transparent; border: none; padding: 20px 14px 20px 24px; }"));
        page->installEventFilter(this);
        page->setFocusProxy(this);
        m_page = page;
        place();
        if (m_t >= 1)
            page->show();
        else
            page->hide();
    }

    // Room to breathe, real semi-bold instead of a smeared bold, and quiet table lines
    static void typeset(QTextDocument *doc)
    {
        const QColor ink = QGuiApplication::palette().color(QPalette::WindowText);
        QTextCursor c(doc);
        for (QTextBlock b = doc->begin(); b.isValid(); b = b.next()) {
            const int head = b.blockFormat().headingLevel();
            QTextBlockFormat space;
            space.setLineHeight(135, QTextBlockFormat::ProportionalHeight);
            const bool cell = QTextCursor(b).currentTable();
            space.setTopMargin(cell ? 2 : head ? (head < 3 ? 18 : 12) : b.textList() ? 3 : 7);
            space.setBottomMargin(cell ? 2 : head ? 6 : b.textList() ? 3 : 7);
            c.setPosition(b.position());
            c.mergeBlockFormat(space);
            QList<QPair<int, int>> bold;
            for (auto i = b.begin(); !i.atEnd(); ++i)
                if (i.fragment().charFormat().fontWeight() > QFont::DemiBold)
                    bold << qMakePair(i.fragment().position(), i.fragment().length());
            for (const auto &part : std::as_const(bold)) {
                c.setPosition(part.first);
                c.setPosition(part.first + part.second, QTextCursor::KeepAnchor);
                QTextCharFormat f;
                f.setFontWeight(QFont::DemiBold);
                c.mergeCharFormat(f);
            }
        }
        // Pictures fit the page, or their part of a table; ones that are missing leave no mark
        QList<QTextFragment> pictures;
        for (QTextBlock b = doc->begin(); b.isValid(); b = b.next())
            for (auto i = b.begin(); !i.atEnd(); ++i)
                if (i.fragment().charFormat().isImageFormat())
                    pictures.prepend(i.fragment());     // the last one first, so places stay right
        for (const QTextFragment &part : std::as_const(pictures)) {
            QTextImageFormat f = part.charFormat().toImageFormat();
            c.setPosition(part.position());
            const int columns = c.currentTable() ? c.currentTable()->columns() : 1;
            c.setPosition(part.position() + part.length(), QTextCursor::KeepAnchor);
            const QUrl url = doc->baseUrl().resolved(QUrl(f.name()));
            const QSize size = url.isLocalFile() ? QImageReader(url.toLocalFile()).size() : QSize();
            if (!size.isValid()) {
                c.removeSelectedText();
                continue;
            }
            const double wide = qMin<double>(f.hasProperty(QTextFormat::ImageWidth) ? f.width() : size.width(), 700.0 / columns - (columns > 1 ? 20 : 0));
            f.setWidth(wide);
            f.setHeight(wide * size.height() / size.width());
            c.setCharFormat(f);
        }
        const auto frames = doc->rootFrame()->childFrames();
        for (QTextFrame *frame : frames)
            if (auto *table = qobject_cast<QTextTable *>(frame)) {
                QTextTableFormat f = table->format();
                f.setBorderBrush(alpha(ink, 0.14));
                f.setBorderCollapse(true);
                f.setCellPadding(6);
                f.setTopMargin(10);
                f.setBottomMargin(10);
                table->setFormat(f);
            }
    }

    // ---- A PDF, page by page ----
    void pdf(const QString &path)
    {
        m_isPdf = true;
        m_wanted = QSizeF(440, 620);
        const QString info = QStandardPaths::findExecutable(QStringLiteral("pdfinfo"));
        if (info.isEmpty())
            return other();
        away([=] {
            QProcess ask;
            ask.start(info, {path});
            ask.waitForFinished(4000);
            const QString out = QString::fromUtf8(ask.readAllStandardOutput());
            const int at = out.indexOf(QLatin1String("Pages:"));
            return at < 0 ? 0 : out.mid(at + 6, 20).trimmed().section(QLatin1Char('\n'), 0, 0).toInt();
        }, [this](int n) {
            if (!n)
                return other();
            m_pages = n;
            sheet();
        });
    }
    void sheet()
    {
        const QString path = m_items.first().localPath();
        const int n = m_pageNow, tall = most().height() * devicePixelRatioF();
        m_extra = m_pages == 1 ? QStringLiteral("1 page") : QStringLiteral("Page %1 of %2").arg(n).arg(m_pages);
        away([=] {
            QTemporaryDir dir;
            QProcess draw;
            draw.start(QStringLiteral("pdftoppm"), {QStringLiteral("-png"), QStringLiteral("-singlefile"), QStringLiteral("-f"), QString::number(n), QStringLiteral("-l"), QString::number(n),
                                                    QStringLiteral("-scale-to"), QString::number(tall), path, dir.filePath(QStringLiteral("page"))});
            draw.waitForFinished(8000);
            return QImage(dir.filePath(QStringLiteral("page.png")));
        }, [this, n](const QImage &image) {
            if (n != m_pageNow)
                return;
            if (image.isNull())
                return other();
            m_picture = image;
            m_size = QSizeF(image.size()) / devicePixelRatioF();
            update();
        });
    }
    void turn(int by)
    {
        if (!m_isPdf || m_pageNow + by < 1 || m_pageNow + by > m_pages)
            return;
        m_pageNow += by;
        sheet();
    }

    // ---- A font, shown in itself ----
    void letters(const QString &path)
    {
        const int id = QFontDatabase::addApplicationFont(path);
        const QStringList names = QFontDatabase::applicationFontFamilies(id);
        if (names.isEmpty())
            return other();
        m_isFont = true;
        m_family = names.first();
        m_extra = m_family;
        m_wanted = QSizeF(640, 360);
    }

    // ---- What is in an archive ----
    void archive(const QString &path)
    {
        away([=] {
            QProcess ask;
            ask.start(QStringLiteral("bsdtar"), {QStringLiteral("-tvf"), path});
            ask.waitForFinished(5000);
            const bool fine = ask.state() == QProcess::NotRunning && ask.exitCode() == 0;
            ask.kill();
            return fine ? QString::fromUtf8(ask.readAllStandardOutput()) : QString();
        }, [this](const QString &told) {
            // Kind, links, owner, group, size, three words for the date, name
            static const QRegularExpression line(QStringLiteral("^(.)\\S*\\s+\\d+\\s+\\S+\\s+\\S+\\s+(\\d+)\\s+\\S+\\s+\\S+\\s+\\S+\\s(.+)$"));
            struct Thing { QString name; qint64 size; bool folder; };
            QList<Thing> all;
            qint64 sum = 0;
            int files = 0;
            for (const QString &l : told.split(QLatin1Char('\n'), Qt::SkipEmptyParts)) {
                const auto m = line.match(l);
                if (!m.hasMatch())
                    continue;
                Thing t{m.captured(3), m.captured(2).toLongLong(), m.captured(1) == QLatin1String("d")};
                if (m.captured(1) == QLatin1String("l"))
                    t.name = t.name.section(QStringLiteral(" -> "), 0, 0);
                while (t.name.startsWith(QLatin1String("./")))
                    t.name.remove(0, 2);
                if (t.name.endsWith(QLatin1Char('/'))) {
                    t.folder = true;
                    t.name.chop(1);
                }
                if (t.name.isEmpty() || t.name.startsWith(QLatin1String("__MACOSX")))
                    continue;
                if (!t.folder) {
                    sum += t.size;
                    ++files;
                }
                all << t;
            }
            if (all.isEmpty())
                return other();
            auto *view = new QTreeWidget(this);
            view->setColumnCount(2);
            view->setHeaderHidden(true);
            view->setRootIsDecorated(false);
            view->setIndentation(26);
            view->setIconSize(QSize(22, 22));
            view->setUniformRowHeights(true);
            view->setSelectionMode(QAbstractItemView::NoSelection);
            view->setEditTriggers(QAbstractItemView::NoEditTriggers);
            view->setHorizontalScrollBarPolicy(Qt::ScrollBarAlwaysOff);
            view->setFont(face(14));
            view->setFrameShape(QFrame::NoFrame);
            view->setStyleSheet(QStringLiteral("QTreeView { background: transparent; border: none; outline: none; padding: 14px 16px 14px 18px; } QTreeView::item { height: 32px; border: none; background: transparent; } QTreeView::branch { background: transparent; image: none; }"));
            // Folders first, each with what is in it; a click opens one
            static const QMimeDatabase kinds;
            const QIcon folder = QIcon::fromTheme(QStringLiteral("folder"));
            const QColor quiet = alpha(palette().color(QPalette::WindowText), 0.6);
            QHash<QString, QTreeWidgetItem *> folders;
            QHash<QTreeWidgetItem *, qint64> weight;
            std::function<QTreeWidgetItem *(const QString &)> at = [&](const QString &name) -> QTreeWidgetItem * {
                if (name.isEmpty())
                    return view->invisibleRootItem();
                if (auto *known = folders.value(name))
                    return known;
                const int cut = name.lastIndexOf(QLatin1Char('/'));
                auto *item = new QTreeWidgetItem(at(cut < 0 ? QString() : name.left(cut)), {name.mid(cut + 1)}, 1);
                item->setIcon(0, folder);
                return folders[name] = item;
            };
            const int most = 3000;
            int shown = 0;
            for (const Thing &t : all) {
                const int cut = t.name.lastIndexOf(QLatin1Char('/'));
                if (t.folder) {
                    if (folders.size() < most)
                        at(t.name);
                    continue;
                }
                if (++shown > most)
                    continue;
                auto *up = at(cut < 0 ? QString() : t.name.left(cut));
                const QString name = t.name.mid(cut + 1);
                auto *item = new QTreeWidgetItem(up, {name, bytes(t.size)});
                const QMimeType kind = kinds.mimeTypeForFile(name, QMimeDatabase::MatchExtension);
                item->setIcon(0, QIcon::fromTheme(kind.iconName(), QIcon::fromTheme(kind.genericIconName(), QIcon::fromTheme(QStringLiteral("text-x-generic")))));
                for (auto *f = up; f && f != view->invisibleRootItem(); f = f->parent())
                    weight[f] += t.size;
            }
            for (auto *f : std::as_const(folders))
                f->setText(1, bytes(weight.value(f)));
            QList<QTreeWidgetItem *> open{view->invisibleRootItem()};
            while (!open.isEmpty()) {
                auto *f = open.takeLast();
                QList<QTreeWidgetItem *> in = f->takeChildren();
                std::stable_sort(in.begin(), in.end(), [](auto *a, auto *b) { return a->type() != b->type() ? a->type() == 1 : a->text(0).localeAwareCompare(b->text(0)) < 0; });
                f->addChildren(in);
                for (auto *i : in) {
                    i->setTextAlignment(1, int(Qt::AlignRight | Qt::AlignVCenter));
                    i->setForeground(1, quiet);
                    if (i->type() == 1)
                        open << i;
                }
            }
            if (shown > most)
                (new QTreeWidgetItem(view, {QStringLiteral("and %1 more").arg(QLocale().toString(shown - most))}))->setForeground(0, quiet);
            // Few files, or one folder around everything: you see what is in it at once
            if (all.size() <= 40)
                view->expandAll();
            else if (view->topLevelItemCount() == 1)
                view->topLevelItem(0)->setExpanded(true);
            view->header()->setStretchLastSection(false);
            view->header()->setSectionResizeMode(0, QHeaderView::Stretch);
            view->header()->setSectionResizeMode(1, QHeaderView::ResizeToContents);
            auto fit = [this, view] {
                int rows = 0;
                for (auto *i = view->topLevelItem(0); i && rows < 60; i = view->itemBelow(i))
                    ++rows;
                m_wanted = QSizeF(520, rows * 32 + 30);
            };
            connect(view, &QTreeWidget::itemClicked, this, [this, fit](QTreeWidgetItem *i) {
                i->setExpanded(!i->isExpanded());
                fit();
                place();
                update();
            });
            view->installEventFilter(this);
            view->setFocusProxy(this);
            m_extra = (files == 1 ? QStringLiteral("1 file") : QLocale().toString(files) + QStringLiteral(" files")) + QStringLiteral(" inside, ") + bytes(sum);
            m_page = view;
            fit();
            place();
            view->setVisible(m_t >= 1);
            update();
        });
    }

    // ---- Anything else: what KDE can draw of it, or its symbol ----
    void other()
    {
        silence();
        m_wanted = QSizeF(300, 260);
        m_size = QSizeF();
        const int turn = m_turn;
        static const QStringList plugins = KIO::PreviewJob::availablePlugins();
        auto *job = KIO::filePreview(m_items, QSize(1024, 1024), &plugins);
        job->setScaleType(KIO::PreviewJob::Scaled);
        connect(job, &KIO::PreviewJob::gotPreview, this, [=, this](const KFileItem &, const QPixmap &pm) {
            if (turn != m_turn || pm.width() < 200)
                return;
            m_picture = pm.toImage();
            m_size = QSizeF(m_picture.size()) / m_picture.devicePixelRatio();
            update();
        });
        update();
    }

    // ---- Folders: counted while you look ----
    void count(const QStringList &all)
    {
        const int turn = m_turn;
        const QPointer<Peek> me(this);
        const auto stop = m_stop;
        QThreadPool::globalInstance()->start([=] {
            Inside in;
            QElapsedTimer since;
            since.start();
            auto tell = [&] { QMetaObject::invokeMethod(qApp, [=] { if (me && me->m_turn == turn) me->counted(in); }); };
            auto take = [&](const QFileInfo &f, const QString &shown) {
                const qint64 size = f.size();
                const Kind kind = kindOf(f.suffix().toLower());
                in.size[kind] += size;
                in.total += size;
                ++in.files;
                if (kind == Photos && in.photos.size() < 5 && size > 20'000)
                    in.photos << f.filePath();
                if (in.largest.size() < 3 || size > in.largest.last().first) {
                    in.largest << qMakePair(size, shown);
                    std::sort(in.largest.begin(), in.largest.end(), [](auto &a, auto &b) { return a.first > b.first; });
                    if (in.largest.size() > 3)
                        in.largest.removeLast();
                }
            };
            for (const QString &top : all) {
                const QFileInfo f(QFileInfo(top).canonicalFilePath());      // a link you chose yourself is followed
                if (!f.isDir()) {
                    take(f, f.fileName());
                    continue;
                }
                QDirIterator each(f.filePath(), QDir::AllEntries | QDir::Hidden | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
                while (each.hasNext() && !*stop) {
                    const QFileInfo i = each.nextFileInfo();
                    if (i.isSymLink())
                        continue;
                    if (i.isDir())
                        ++in.folders;
                    else
                        take(i, i.fileName());
                    if (since.elapsed() > 90) {
                        tell();
                        since.restart();
                    }
                }
            }
            in.done = true;
            tell();
        });
    }
    void counted(const Inside &in)
    {
        const bool more = in.photos.size() != m_inside.photos.size();
        m_inside = in;
        update();
        if (!more)
            return;
        const double r = devicePixelRatioF();
        for (const QString &path : in.photos) {
            if (m_thumbs.contains(path))
                continue;
            m_thumbs.insert(path, QImage());
            away([=] {
                QImageReader reader(path);
                reader.setAutoTransform(true);
                const QSize box(int(130 * r), int(86 * r));
                if (reader.size().isValid())
                    reader.setScaledSize(reader.size().scaled(box, Qt::KeepAspectRatioByExpanding));
                return reader.read();
            }, [this, path](const QImage &image) {
                m_thumbs[path] = image;
                update();
            });
        }
    }

    void place()
    {
        if (m_page)
            m_page->setGeometry(card().toRect());
    }

    // ---- Drawing ----
    void inside(QPainter &p, const QRectF &r, const QColor &ink)
    {
        if (m_isFolder)
            return fills(p, r, ink);
        if (m_isFont) {
            QFont big(m_family), line(m_family);
            big.setPixelSize(110);
            line.setPixelSize(24);
            p.setPen(ink);
            p.setFont(big);
            p.drawText(r.adjusted(36, 24, -36, -170), Qt::AlignLeft | Qt::AlignVCenter, QStringLiteral("Aa Gg"));
            p.setFont(line);
            p.setPen(alpha(ink, 0.75));
            p.drawText(r.adjusted(38, 190, -36, -20), Qt::AlignLeft | Qt::AlignTop | Qt::TextWordWrap, QStringLiteral("ABCDEFGHIJKLMNOPQRSTUVWXYZ\nabcdefghijklmnopqrstuvwxyz\n0123456789  & ? ! @ % #"));
            return;
        }
        if (m_movie)
            p.drawPixmap(r, m_movie->currentPixmap(), m_movie->currentPixmap().rect());
        else if (!m_picture.isNull()) {
            if (m_isPicture && m_picture.hasAlphaChannel()) {       // see-through pictures get a quiet floor
                p.fillRect(r, alpha(ink, 0.05));
            }
            QSizeF s = QSizeF(m_picture.size()).scaled(r.size(), m_isSound ? Qt::KeepAspectRatioByExpanding : Qt::KeepAspectRatio);
            p.drawImage(QRectF(r.center() - QPointF(s.width() / 2, s.height() / 2), s), m_picture);
        } else if (!m_page && !(m_player && !m_isSound) && !m_isPicture && !m_isPdf) {
            const int size = qMin(112.0, r.height() * 0.5);
            const QIcon icon = m_isSound ? QIcon::fromTheme(QStringLiteral("audio-x-generic")) : m_icon;
            icon.paint(&p, QRect(r.center().x() - size / 2, r.center().y() - size / 2, size, size));
        }
        if (m_player && m_player->duration() > 0) {
            const bool near = QRectF(r).contains(m_mouse) || m_player->playbackState() != QMediaPlayer::PlayingState || m_isSound;
            if (near) {
                QLinearGradient shade(r.bottomLeft() - QPointF(0, 70), r.bottomLeft());
                shade.setColorAt(0, Qt::transparent);
                shade.setColorAt(1, QColor(0, 0, 0, 150));
                p.fillRect(QRectF(r.left(), r.bottom() - 70, r.width(), 70), shade);
                p.setFont(face(12, QFont::Medium));
                p.setPen(QColor(255, 255, 255, 225));
                p.drawText(QRectF(r.left() + 14, r.bottom() - 42, r.width() - 28, 20), Qt::AlignLeft, clock(m_player->position()));
                p.drawText(QRectF(r.left() + 14, r.bottom() - 42, r.width() - 28, 20), Qt::AlignRight, clock(m_player->duration()));
            }
            const double part = double(m_player->position()) / m_player->duration();
            const QRectF track(r.left() + 14, r.bottom() - 16, r.width() - 28, 4);
            p.setPen(Qt::NoPen);
            p.setBrush(QColor(255, 255, 255, near ? 70 : 0));
            p.drawRoundedRect(track, 2, 2);
            p.setBrush(alpha(themed(QStringLiteral("accent")), near ? 1 : 0));
            p.drawRoundedRect(QRectF(track.topLeft(), QSizeF(track.width() * part, 4)), 2, 2);
            if (m_player->playbackState() == QMediaPlayer::PausedState) {
                p.setBrush(QColor(0, 0, 0, 130));
                p.drawEllipse(r.center(), 32, 32);
                QPainterPath tri;
                tri.moveTo(r.center() + QPointF(-8, -13));
                tri.lineTo(r.center() + QPointF(14, 0));
                tri.lineTo(r.center() + QPointF(-8, 13));
                tri.closeSubpath();
                p.fillPath(tri, Qt::white);
            }
        }
    }

    void fills(QPainter &p, const QRectF &r, const QColor &ink)
    {
        const Inside &in = m_inside;
        double y = r.top() + 26;
        const double x = r.left() + 28, wide = r.width() - 56;
        p.setPen(ink);
        p.setFont(face(34, QFont::DemiBold));
        p.drawText(QRectF(x, y, wide, 42), Qt::AlignLeft | Qt::AlignVCenter, in.done && !in.files ? QStringLiteral("Empty") : bytes(in.total));
        p.setFont(face(13.5));
        p.setPen(alpha(ink, 0.6));
        const QString files = in.files == 1 ? QStringLiteral("1 file") : QLocale().toString(in.files) + QStringLiteral(" files");
        const QString folders = !in.folders ? QString() : in.folders == 1 ? QStringLiteral(" in 1 folder") : QStringLiteral(" in ") + QLocale().toString(in.folders) + QStringLiteral(" folders");
        if (in.files || in.folders)
            p.drawText(QRectF(x, y + 46, wide, 20), Qt::AlignLeft | Qt::AlignVCenter, files + folders);
        // A few of the photos, at the right
        double px = r.right() - 28;
        for (int n = 0, shown = 0; n < in.photos.size() && shown < 3; ++n) {
            const QImage image = m_thumbs.value(in.photos[n]);
            if (image.isNull())
                continue;
            ++shown;
            const QRectF box(px - 92, y + 2, 92, 62);
            px -= 100;
            QPainterPath round;
            round.addRoundedRect(box, 9, 9);
            p.save();
            p.setClipPath(round, Qt::IntersectClip);
            const QSizeF s = QSizeF(image.size()).scaled(box.size(), Qt::KeepAspectRatioByExpanding);
            p.drawImage(QRectF(box.center() - QPointF(s.width() / 2, s.height() / 2), s), image);
            p.restore();
        }
        y += 88;
        // One bar, a piece for every kind
        QList<int> order;
        for (int k = 0; k < Kinds; ++k)
            if (in.size[k] > 0)
                order << k;
        std::sort(order.begin(), order.end(), [&in](int a, int b) { return in.size[a] > in.size[b]; });
        if (in.done && order.isEmpty())        // an empty bar would look as if it were still counting
            return;
        p.setPen(Qt::NoPen);
        const QRectF bar(x, y, wide, 14);
        QPainterPath round;
        round.addRoundedRect(bar, 7, 7);
        p.save();
        p.setClipPath(round, Qt::IntersectClip);
        p.fillRect(bar, alpha(ink, 0.07));
        double bx = x;
        for (int k : std::as_const(order)) {
            const double w = wide * in.size[k] / qMax<qint64>(1, in.total);
            p.fillRect(QRectF(bx, y, qMax(1.0, w - (w > 6 ? 2 : 0)), 14), colourOf(k));
            bx += w;
        }
        p.restore();
        y += 32;
        const int columns = 2, each = 28;
        for (int n = 0; n < order.size() && n < 6; ++n) {
            const double cx = x + (n % columns) * (wide / columns + 10), cw = wide / columns - 10, cy = y + (n / columns) * each;
            p.setPen(Qt::NoPen);
            p.setBrush(colourOf(order[n]));
            p.drawEllipse(QPointF(cx + 5, cy + each / 2.0), 4.5, 4.5);
            p.setFont(face(13.5));
            p.setPen(ink);
            p.drawText(QRectF(cx + 20, cy, cw, each), Qt::AlignLeft | Qt::AlignVCenter, QLatin1String(kindName[order[n]]));
            p.setPen(alpha(ink, 0.55));
            p.drawText(QRectF(cx, cy, cw, each), Qt::AlignRight | Qt::AlignVCenter, bytes(in.size[order[n]]));
        }
        y += (qMin(6, int(order.size())) + 1) / 2 * each + 12;
        if (in.files < 2)
            return;
        p.fillRect(QRectF(x, y, wide, 1), alpha(ink, 0.08));
        y += 10;
        p.setFont(face(11.5, QFont::Medium));
        p.setPen(alpha(ink, 0.45));
        p.drawText(QRectF(x, y, wide, 20), Qt::AlignLeft | Qt::AlignVCenter, QStringLiteral("Largest"));
        y += 22;
        for (const auto &big : in.largest) {
            if (y + 24 > r.bottom() - 6)
                break;
            p.setFont(face(13));
            p.setPen(alpha(ink, 0.85));
            p.drawText(QRectF(x, y, wide - 90, 24), Qt::AlignLeft | Qt::AlignVCenter, p.fontMetrics().elidedText(big.second, Qt::ElideMiddle, int(wide - 90)));
            p.setPen(alpha(ink, 0.55));
            p.drawText(QRectF(x, y, wide, 24), Qt::AlignRight | Qt::AlignVCenter, bytes(big.first));
            y += 24;
        }
    }

    void caption(QPainter &p, const QRectF &r, const QColor &ink, const QColor &bg)
    {
        m_pills.clear();
        const double top = r.bottom() + 16;
        const KFileItem item = m_items.isEmpty() ? KFileItem() : m_items.first();
        const QString name = m_items.size() > 1 ? QStringLiteral("%1 selected").arg(m_items.size()) : item.text();
        p.setPen(ink);
        p.setFont(face(16, QFont::DemiBold));
        p.drawText(QRectF(40, top, width() - 80, 22), Qt::AlignCenter, p.fontMetrics().elidedText(name, Qt::ElideMiddle, width() - 120));
        QStringList about;
        if (!m_extra.isEmpty())
            about << m_extra;
        if (!m_isFolder && !item.isNull()) {
            about << item.mimeComment() << bytes(item.size());
            if (const QDateTime d = item.time(KFileItem::ModificationTime); d.isValid())
                about << QLocale().toString(d.date(), d.date().year() == QDate::currentDate().year() ? QStringLiteral("d MMMM") : QStringLiteral("d MMMM yyyy"));
        }
        p.setFont(face(12.5));
        p.setPen(alpha(ink, 0.6));
        p.drawText(QRectF(40, top + 24, width() - 80, 18), Qt::AlignCenter, p.fontMetrics().elidedText(about.join(QStringLiteral("  ·  ")), Qt::ElideRight, width() - 80));
        const auto *job = Job::job && this->about(Job::job.data()) ? Job::job.data() : nullptr;
        const bool zips = job || m_canUnpack || m_canPack;
        if (!zips && (!m_canTheme || m_colours.isEmpty()))
            return;
        // The colours your desktop would get, and the button for it; or the one to pack or unpack
        if (job && job->state == Job::Locked) {      // the password stands there
            if (m_word && m_word->geometry() != wordAt(r))
                m_word->setGeometry(wordAt(r));
            return;
        }
        const bool busy = job && job->state == Job::Working;
        const QString key = !zips ? QStringLiteral("T") : busy ? QStringLiteral("Stop") : m_canUnpack ? QStringLiteral("U") : m_canPack ? QStringLiteral("Z") : QString();
        const bool made = m_worn;
        const QString say = zips ? (busy ? (job->packs ? QStringLiteral("Packing  %1 %") : QStringLiteral("Unpacking  %1 %")).arg(job->percent()) : job ? job->why : m_canUnpack ? QStringLiteral("Unpack") : QStringLiteral("Pack")) : m_making ? QStringLiteral("One moment") : made ? QStringLiteral("Put the old one back") : QStringLiteral("Make this my theme");
        p.setFont(face(13, QFont::Medium));
        const double words = p.fontMetrics().horizontalAdvance(say), dots = zips || m_colours.isEmpty() ? 0 : m_colours.size() * 13 + 8, w = 16 + dots + words + (busy ? 54 : key.isEmpty() ? 16 : 34);
        const QRectF pill((width() - w) / 2, top + under(), w, 32);
        const bool over = pill.contains(m_mouse);
        p.setPen(alpha(ink, 0.1));
        p.setBrush(alpha(ink, over ? 0.15 : 0.08));
        p.drawRoundedRect(pill, 16, 16);
        double cx = pill.left() + 20;
        for (const QColor &c : zips ? QList<QColor>() : m_colours) {
            p.setPen(QPen(bg, 1.5));
            p.setBrush(c);
            p.drawEllipse(QPointF(cx, pill.center().y()), 7.5, 7.5);
            cx += 13;
        }
        p.setPen(ink);
        p.drawText(QRectF(pill.left() + 16 + dots, pill.top(), words + 4, pill.height()), Qt::AlignLeft | Qt::AlignVCenter, say);
        p.setPen(alpha(ink, 0.4));
        p.setFont(face(12));
        p.drawText(pill.adjusted(0, 0, -14, 0), Qt::AlignRight | Qt::AlignVCenter, key);
        m_pills << Pill{pill, [this, zips] { zips ? zip() : theme(); }};
    }

    void forward(int key)
    {
        if (!m_view)
            return;
        QKeyEvent down(QEvent::KeyPress, key, Qt::NoModifier), up(QEvent::KeyRelease, key, Qt::NoModifier);
        QCoreApplication::sendEvent(m_view, &down);
        QCoreApplication::sendEvent(m_view, &up);
    }

    QPointer<QWidget> m_view;
    KFileItemList m_items;
    QList<QUrl> m_urls;
    QVariantAnimation m_show, m_swap;
    double m_t = 0, m_new = 1;
    bool m_closing = false, m_seeking = false, m_canTheme = false, m_canUnpack = false, m_canPack = false;
    bool m_isPicture = false, m_isPdf = false, m_isFolder = false, m_isFont = false, m_isSound = false;
    int m_turn = 0, m_pageNow = 1, m_pages = 1, m_wheel = 0;
    std::shared_ptr<std::atomic_bool> m_stop = std::make_shared<std::atomic_bool>(false);
    QPixmap m_blur, m_old, m_last, m_gone;
    QRectF m_shownCard, m_oldCard, m_frame;
    QSizeF m_size, m_wanted;
    QImage m_picture;
    QVideoFrame m_film;
    QMovie *m_movie = nullptr;
    QMediaPlayer *m_player = nullptr;
    QAbstractScrollArea *m_page = nullptr;
    QIcon m_icon;
    QString m_extra, m_family;
    inline static QString m_made, m_before;      // kept while the window is open
    inline static bool m_making = false;         // one theme at a time, whichever preview asked for it
    bool m_worn = false;
    QPointer<QLineEdit> m_word;
    QList<QColor> m_colours;
    Inside m_inside;
    QHash<QString, QImage> m_thumbs;
    QList<Pill> m_pills;
    QPointF m_mouse;
};

static QPointer<Peek> current;
static KFileItemList lately;        // what is chosen now

// Shows how it goes, and chooses what came out. open: asked for in the menu, so only looked at when it takes longer or needs you
void Peek::watch(Job *job, QWidget *window, QWidget *view, const KFileItemList &open)
{
    const QPointer<QWidget> w(window), v(view);
    const auto mine = std::make_shared<QPointer<Peek>>();
    const QUrl dir = QUrl::fromLocalFile(QFileInfo(job->all.first()).path());
    QObject::connect(job, &Job::changed, job, [=] {
        if (!open.isEmpty() && w && v && !current && !*mine && (job->state != Job::Working || job->age() > 700)) {
            peekOpen(w, v, &open);
            *mine = current;
        }
        if (current)
            current->follow();
    });
    QObject::connect(job, &Job::finished, job, [=] {
        QStringList out;
        for (const QString &path : std::as_const(job->out))
            out << QUrl::fromLocalFile(path).toString(QUrl::FullyEncoded);
        const bool still = !lately.isEmpty() && job->all.contains(lately.first().localPath());      // or you are busy with something else
        if (*mine)
            (*mine)->leave();
        else if (current)
            current->follow();
        bool here = false;
        if (w && still && QMetaObject::invokeMethod(w, "isUrlOpen", Q_RETURN_ARG(bool, here), Q_ARG(QString, dir.toString(QUrl::FullyEncoded))) && here)
            QMetaObject::invokeMethod(w, "openFiles", Q_ARG(QStringList, out), Q_ARG(bool, false));
        if (current && !current->closing())
            current->setFocus();
    });
}

extern "C" Q_DECL_EXPORT void peekOpen(QWidget *window, QWidget *view, const KFileItemList *items)
{
    if (current && !current->closing())
        return;
    lately = *items;
    current = new Peek(window, view);
    current->look(*items);
}
static void fromMenu(QWidget *window, QWidget *view, const KFileItemList *items, bool pack, bool secret)
{
    if (Job::job)
        return;
    lately = *items;
    Peek::watch(new Job(Peek::paths(*items), pack, secret), window, view, *items);
}
extern "C" Q_DECL_EXPORT void peekUnpack(QWidget *window, QWidget *view, const KFileItemList *items) { fromMenu(window, view, items, false, false); }
extern "C" Q_DECL_EXPORT void peekPack(QWidget *window, QWidget *view, const KFileItemList *items) { fromMenu(window, view, items, true, false); }
extern "C" Q_DECL_EXPORT void peekPackLocked(QWidget *window, QWidget *view, const KFileItemList *items) { fromMenu(window, view, items, true, true); }
extern "C" Q_DECL_EXPORT void peekLook(const KFileItemList *items)
{
    lately = *items;
    if (current && !items->isEmpty())
        current->look(*items);
}

#include "peek.moc"
