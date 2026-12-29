// The look of the file explorer and Kate. Loaded only in the apps listed in qt-plugin/wallpaper.cpp.
// All colours come from the palette, so it follows the theme switcher.
#include "unpack.h"
#include <QApplication>
#include <QDateTime>
#include <QDir>
#include <QDockWidget>
#include <QEvent>
#include <QFont>
#include <QHash>
#include <QPointer>
#include <QListView>
#include <QMainWindow>
#include <QMenu>
#include <QPainter>
#include <QPainterPath>
#include <QProxyStyle>
#include <QRegularExpression>
#include <QStatusBar>
#include <QStorageInfo>
#include <QStyleFactory>
#include <QStyleOption>
#include <QStyledItemDelegate>
#include <QTimer>
#include <QToolBar>
#include <QUrl>
#include <KConfig>
#include <KConfigGroup>
#include <KDirNotify>
#include <KFileItem>
#include <KSharedConfig>
#include <KSqueezedTextLabel>
#include <QElapsedTimer>
#include <QKeyEvent>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLayout>
#include <QLibrary>
#include <QProcess>
#include <QTranslator>
#include <QWidgetAction>
#include <kfileplacesmodel.h>       // only for the names of its roles

static QString css(QColor c, double a = 1)
{
    return QStringLiteral("rgba(%1,%2,%3,%4)").arg(c.red()).arg(c.green()).arg(c.blue()).arg(qRound(a * 255));
}

static QColor alpha(QColor c, double a)
{
    c.setAlphaF(a);
    return c;
}
static QFont font(double size, int weight = QFont::Normal)
{
    QFont f(QStringLiteral("Outfit"));
    f.setPixelSize(qRound(size));
    f.setWeight(QFont::Weight(weight));
    return f;
}
static void pill(QPainter *p, QRectF r, QColor fill, double radius = 10)
{
    p->save();
    p->setRenderHint(QPainter::Antialiasing);
    p->setPen(Qt::NoPen);
    p->setBrush(fill);
    p->drawRoundedRect(r, radius, radius);
    p->restore();
}
// The icon theme draws in the text colour; this gives a symbol any other colour
static QPixmap tinted(const QIcon &icon, int size, QColor c, double ratio)
{
    QPixmap pm = icon.pixmap(QSize(size, size), ratio);
    QPainter p(&pm);
    p.setCompositionMode(QPainter::CompositionMode_SourceIn);
    p.fillRect(pm.rect(), c);
    return pm;
}

class Style : public QProxyStyle
{
public:
    Style() : QProxyStyle(QStyleFactory::create(QStringLiteral("Fusion"))) {}

    void drawPrimitive(PrimitiveElement e, const QStyleOption *o, QPainter *p, const QWidget *w) const override
    {
        switch (e) {
        case PE_PanelItemViewRow:
        case PE_FrameFocusRect:
            return;
        case PE_IndicatorHeaderArrow:
            if (const auto *head = qstyleoption_cast<const QStyleOptionHeader *>(o)) {
                const bool up = head->sortIndicator == QStyleOptionHeader::SortUp;
                const QPointF c = QRectF(o->rect).center();
                p->save();
                p->setRenderHint(QPainter::Antialiasing);
                p->setPen(QPen(alpha(QGuiApplication::palette().color(QPalette::WindowText), 0.6), 1.4, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
                const double d = up ? -1.8 : 1.8;
                p->drawPolyline(QPolygonF({c + QPointF(-3.6, -d), c + QPointF(0, d), c + QPointF(3.6, -d)}));
                p->restore();
            }
            return;
        case PE_PanelItemViewItem: {        // files and sidebar entries
            const bool on = o->state & State_Selected, over = o->state & State_MouseOver;
            if (!on && !over)
                return;
            const QColor fill = on ? alpha(o->palette.color(QPalette::Highlight), over ? 0.26 : 0.2) : alpha(o->palette.color(QPalette::WindowText), 0.06);
            pill(p, QRectF(o->rect).adjusted(1, 1, -1, -1), fill);
            return;
        }
        case PE_FrameLineEdit:
        case PE_PanelLineEdit:
            if (!w || !w->inherits("KUrlNavigator"))
                break;
            if (e == PE_FrameLineEdit) {        // address bar
                QColor fill = o->palette.color(QPalette::WindowText), edge = fill;
                fill.setAlphaF(0.05);
                edge.setAlphaF(0.08);
                p->save();
                p->setRenderHint(QPainter::Antialiasing);
                p->setPen(edge);
                p->setBrush(fill);
                p->drawRoundedRect(QRectF(w->rect()).adjusted(0.5, 0.5, -0.5, -0.5), 10, 10);
                p->restore();
            }
            return;
        default:
            break;
        }
        QProxyStyle::drawPrimitive(e, o, p, w);
    }

    void drawControl(ControlElement e, const QStyleOption *o, QPainter *p, const QWidget *w) const override
    {
        if (e == CE_HeaderSection || e == CE_HeaderEmptyArea) {     // above the columns of the list view: words and one thin line
            const QPalette pal = QGuiApplication::palette();
            p->fillRect(o->rect, pal.color(QPalette::Window));
            if (e == CE_HeaderSection && (o->state & State_MouseOver))
                pill(p, QRectF(o->rect).adjusted(2, 2, -2, -4), alpha(pal.color(QPalette::WindowText), 0.06), 7);
            p->fillRect(QRect(o->rect.left(), o->rect.bottom(), o->rect.width(), 1), alpha(pal.color(QPalette::WindowText), 0.08));
            return;
        }
        if (e == CE_HeaderLabel)
            if (const auto *head = qstyleoption_cast<const QStyleOptionHeader *>(o)) {
                p->save();
                p->setFont(font(12, QFont::Medium));
                p->setPen(alpha(QGuiApplication::palette().color(QPalette::WindowText), head->sortIndicator != QStyleOptionHeader::None ? 0.85 : 0.5));
                p->drawText(o->rect.adjusted(4, 0, -4, -2), int(head->textAlignment | Qt::AlignVCenter), p->fontMetrics().elidedText(head->text, Qt::ElideRight, o->rect.width() - 8));
                p->restore();
                return;
            }
        if (e == CE_RubberBand) {       // selecting with the mouse
            const QColor c = QGuiApplication::palette().color(QPalette::Highlight);
            p->save();
            p->setRenderHint(QPainter::Antialiasing);
            p->setPen(alpha(c, 0.55));
            p->setBrush(alpha(c, 0.12));
            p->drawRoundedRect(QRectF(o->rect).adjusted(0.5, 0.5, -0.5, -0.5), 8, 8);
            p->restore();
            return;
        }
        QProxyStyle::drawControl(e, o, p, w);
    }

    int styleHint(StyleHint h, const QStyleOption *o, const QWidget *w, QStyleHintReturn *r) const override
    {
        if (h == SH_EtchDisabledText || h == SH_DitherDisabledText || h == SH_UnderlineShortcut || h == SH_DialogButtonBox_ButtonsHaveIcons)
            return 0;
        return QProxyStyle::styleHint(h, o, w, r);
    }

    using QProxyStyle::polish;
    void polish(QWidget *w) override
    {
        QProxyStyle::polish(w);
        if (qobject_cast<QMenu *>(w) && !w->testAttribute(Qt::WA_TranslucentBackground)) {
            w->setWindowFlag(Qt::FramelessWindowHint);
            w->setAttribute(Qt::WA_TranslucentBackground);      // for the rounded corners
        }
    }
};

// One place in the sidebar, drawn like the pages in the Settings app.
class Place : public QStyledItemDelegate
{
public:
    using QStyledItemDelegate::QStyledItemDelegate;
    static constexpr int Tall = 35, Head = 32;

    QSize sizeHint(const QStyleOptionViewItem &, const QModelIndex &i) const override { return {80, Tall + (heading(i).isEmpty() ? 0 : Head)}; }

    void paint(QPainter *p, const QStyleOptionViewItem &o, const QModelIndex &i) const override
    {
        const QPalette pal = QGuiApplication::palette();
        const QColor text = pal.color(QPalette::WindowText), accent = pal.color(QPalette::Highlight), muted = alpha(text, 0.62);
        QRect r = o.rect;
        const QString head = heading(i);
        p->setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
        if (!head.isEmpty()) {
            p->setPen(alpha(text, 0.45));
            p->setFont(font(11.5, QFont::Medium));
            p->drawText(r.adjusted(11, 0, -11, 0).intersected(QRect(r.x(), r.y() + 9, r.width(), Head - 11)).translated(11, 0), Qt::AlignLeft | Qt::AlignVCenter, head);
            r.setTop(r.top() + Head);
        }
        r.setHeight(Tall - 2);
        const bool on = o.state & QStyle::State_Selected, over = o.state & QStyle::State_MouseOver, asleep = i.data(KFilePlacesModel::SetupNeededRole).toBool();
        if (on)
            pill(p, r, alpha(accent, 0.16));
        else if (over)
            pill(p, r, alpha(text, 0.06));
        const int size = 20;
        const double ratio = p->device()->devicePixelRatioF();
        if (asleep && !on)
            p->setOpacity(0.55);
        p->drawPixmap(QPoint(r.x() + 11, r.y() + (r.height() - size) / 2), tinted(i.data(Qt::DecorationRole).value<QIcon>(), size, on ? accent : muted, ratio));

        // On the right: how much room is left, or the button to take a stick out
        int right = 12;
        const bool out = i.data(KFilePlacesModel::TeardownOverlayRecommendedRole).toBool() && (i.data(KFilePlacesModel::TeardownAllowedRole).toBool() || i.data(KFilePlacesModel::EjectAllowedRole).toBool());
        if (out) {
            p->drawPixmap(QPoint(r.right() - 24, r.y() + (r.height() - 16) / 2), tinted(QIcon::fromTheme(QStringLiteral("media-eject")), 16, over ? text : muted, ratio));
            right = 32;
        } else if (const QString room = free(i); !room.isEmpty()) {
            p->setFont(font(11.5));
            p->setPen(m_full ? pal.color(QPalette::LinkVisited) : alpha(text, 0.45));
            p->drawText(r.adjusted(0, 0, -12, 0), Qt::AlignRight | Qt::AlignVCenter, room);
            right += p->fontMetrics().horizontalAdvance(room) + 8;
        }
        p->setFont(font(13.5, on ? QFont::DemiBold : QFont::Normal));
        p->setPen(text);
        const int wide = r.width() - 41 - right;
        p->drawText(QRect(r.x() + 41, r.y(), wide, r.height()), Qt::AlignLeft | Qt::AlignVCenter, p->fontMetrics().elidedText(name(i), Qt::ElideRight, wide));
        p->setOpacity(1);
    }

private:
    // Only above the first of a group, and not above the first group of all
    static QString heading(const QModelIndex &i)
    {
        const QListView *view = qobject_cast<const QListView *>(static_cast<const QObject *>(i.model())->property("placesView").value<QObject *>());
        const QString mine = i.data(KFilePlacesModel::GroupRole).toString();
        for (int n = i.row() - 1; n >= 0; --n) {
            if (view && view->isRowHidden(n))
                continue;
            return i.sibling(n, 0).data(KFilePlacesModel::GroupRole).toString() == mine ? QString() : mine;
        }
        return {};
    }

    static QString path(const QModelIndex &i) { return i.data(KFilePlacesModel::UrlRole).toUrl().toLocalFile(); }

    // "46,0 GiB Internal Drive (nvme0n1p2)" says little: name the usual ones by what is on them
    static QString name(const QModelIndex &i)
    {
        const QString given = i.data(Qt::DisplayRole).toString();
        if (!i.data(KFilePlacesModel::FixedDeviceRole).toBool())
            return given;
        const QString at = path(i);
        static const QHash<QString, QString> known = {{QStringLiteral("/"), QStringLiteral("System")}, {QStringLiteral("/home"), QStringLiteral("Your files")}, {QStringLiteral("/usr"), QStringLiteral("Programs")}};
        if (known.contains(at))
            return known[at];
        if (given == QLatin1String("Basic data partition"))
            return QStringLiteral("Windows");
        static const QRegularExpression size(QStringLiteral("^(\\d+)(?:[.,]\\d+)? ?([KMGT])iB\\b"));
        if (const auto m = size.match(given); m.hasMatch())
            return m.captured(1) + QLatin1Char(' ') + m.captured(2) + QStringLiteral("B drive");
        return given;
    }

    QString free(const QModelIndex &i) const
    {
        m_full = false;
        if (!i.data(KFilePlacesModel::CapacityBarRecommendedRole).toBool())
            return {};
        const QString at = path(i);
        if (at.isEmpty())
            return {};
        struct Room { QString text; bool full; qint64 when; };
        static QHash<QString, Room> seen;       // asked again after a few seconds, not for every repaint
        const qint64 now = QDateTime::currentSecsSinceEpoch();
        if (!seen.contains(at) || now - seen[at].when > 5) {
            const QStorageInfo disk(at);
            const double left = disk.bytesAvailable() / 1073741824.0;
            const QString text = !disk.isValid() || disk.bytesTotal() <= 0 ? QString()
                : left >= 1000 ? QString::number(left / 1024, 'f', 1) + QStringLiteral(" TB free") : QString::number(left, 'f', left < 10 ? 1 : 0) + QStringLiteral(" GB free");
            seen[at] = {text, disk.bytesTotal() > 0 && disk.bytesAvailable() < disk.bytesTotal() * 0.05, now};
        }
        m_full = seen[at].full;
        return seen[at].text;
    }
    mutable bool m_full = false;
};

// A row of dots in the menu of a folder: the colour it can have. They are the theme's, so they change with it.
class Dots : public QWidget
{
public:
    Dots(const QStringList &folders, QMenu *menu)
        : QWidget(menu), m_folders(folders), m_menu(menu)
    {
        setMouseTracking(true);
        setFixedHeight(34);
        setMinimumWidth(Step * int(names().size()) + 20);
        QFile f(QDir::homePath() + QStringLiteral("/.config/theme/current.json"));
        if (f.open(QFile::ReadOnly))
            m_colours = QJsonDocument::fromJson(f.readAll()).object().value(QStringLiteral("colors")).toObject();
        const QString icon = KConfig(folders.first() + QStringLiteral("/.directory"), KConfig::SimpleConfig).group(QStringLiteral("Desktop Entry")).readEntry("Icon");
        m_now = qMax(0, int(names().indexOf(icon.mid(7))));
    }

protected:
    void paintEvent(QPaintEvent *) override
    {
        const QColor ink = QGuiApplication::palette().color(QPalette::WindowText);
        QPainter p(this);
        p.setRenderHint(QPainter::Antialiasing);
        for (int n = 0; n < names().size(); ++n) {
            const QPointF c = at(n);
            const QColor fill(m_colours.value(names()[n]).toString());
            p.setPen(Qt::NoPen);
            p.setBrush(fill);
            p.drawEllipse(c, n == m_over ? 8.5 : 7.5, n == m_over ? 8.5 : 7.5);
            if (n == m_now) {
                p.setBrush(Qt::NoBrush);
                p.setPen(QPen(alpha(ink, 0.75), 1.5));
                p.drawEllipse(c, 11, 11);
            }
        }
    }
    void mouseMoveEvent(QMouseEvent *e) override { over(e->position()); }
    void leaveEvent(QEvent *) override { over({-99, -99}); }
    void mouseReleaseEvent(QMouseEvent *e) override
    {
        over(e->position());
        if (m_over < 0)
            return;
        QList<QUrl> changed;
        for (const QString &folder : std::as_const(m_folders)) {
            const QString note = folder + QStringLiteral("/.directory");
            {
                KConfig file(note, KConfig::SimpleConfig);
                KConfigGroup group = file.group(QStringLiteral("Desktop Entry"));
                if (m_over)
                    group.writeEntry("Icon", QStringLiteral("folder-") + names()[m_over]);
                else
                    group.deleteEntry("Icon");
                file.sync();
            }
            if (QFileInfo(note).size() == 0)        // nothing left to say
                QFile::remove(note);
            changed << QUrl::fromLocalFile(folder);
        }
        org::kde::KDirNotify::emitFilesChanged(changed);
        m_menu->close();
    }

private:
    static constexpr int Step = 27;
    static const QStringList &names()
    {
        static const QStringList all = {QStringLiteral("accent"), QStringLiteral("red"), QStringLiteral("yellow"), QStringLiteral("green"), QStringLiteral("cyan"), QStringLiteral("blue"), QStringLiteral("magenta")};
        return all;
    }
    QPointF at(int n) const { return {22.0 + n * Step, height() / 2.0}; }
    void over(QPointF m)
    {
        int now = -1;
        for (int n = 0; n < names().size(); ++n)
            if (QLineF(m, at(n)).length() < 13)
                now = n;
        if (now != m_over) {
            m_over = now;
            setCursor(now < 0 ? Qt::ArrowCursor : Qt::PointingHandCursor);
            update();
        }
    }
    QStringList m_folders;
    QMenu *m_menu;
    QJsonObject m_colours;
    int m_now = 0, m_over = -1;
};

// The line at the bottom counts in the same steps as the rest, but calls them KiB and MiB. One name everywhere: KB and MB
using namespace Qt::StringLiterals;
class Sizes : public QTranslator
{
public:
    using QTranslator::QTranslator;
    bool isEmpty() const override { return false; }
    QString translate(const char *context, const char *text, const char *, int) const override
    {
        const QLatin1StringView t(text);
        if (qstrncmp(context, "KFormat", 7) != 0 || !t.startsWith("%1 "_L1) || !t.endsWith("iB"_L1))
            return {};
        return QString(t).replace("iB"_L1, "B"_L1);
    }
};

class Look : public QObject
{
    Q_OBJECT
public:
    Look()
    {
        m_later.setSingleShot(true);
        connect(&m_later, &QTimer::timeout, this, &Look::recolour);
        qApp->installEventFilter(this);
        qApp->installTranslator(new Sizes(this));
    }

    bool eventFilter(QObject *o, QEvent *e) override
    {
        if (m_dressing && o->isWidgetType() && (e->type() == QEvent::StyleChange || e->type() == QEvent::PaletteChange || e->type() == QEvent::FontChange)) {
            m_news.append({static_cast<QWidget *>(o), e->type()});
            return true;
        }
        // The first widget is being made: the app is ready, but no layout exists yet.
        if (!m_started && o->isWidgetType()) {
            m_started = true;
            QFont f(QStringLiteral("Outfit"));
            f.setPointSizeF(9.75);
            QApplication::setFont(f);
            QApplication::setStyle(new Style);
            recolour();
        }
        if ((e->type() == QEvent::PaletteChange || e->type() == QEvent::Show) && o->isWidgetType())
            level(static_cast<QWidget *>(o));
        if (o == qApp && e->type() == QEvent::ApplicationPaletteChange)
            m_later.start(0);
        else if (e->type() == QEvent::Show && o->inherits("DolphinMainWindow")) {
            arrange(static_cast<QMainWindow *>(o));
            QTimer::singleShot(0, this, &Look::refresh);
        }
        if ((e->type() == QEvent::ShortcutOverride || e->type() == QEvent::KeyPress) && o->inherits("KItemListContainer")) {
            auto *key = static_cast<QKeyEvent *>(e);
            const bool typing = m_typed.isValid() && m_typed.elapsed() < 700;        // a name with a space in it
            if (key->key() == Qt::Key_Space && !key->modifiers() && !typing) {
                if (e->type() == QEvent::ShortcutOverride) {
                    e->accept();
                    return true;
                }
                if (key->isAutoRepeat() || peek(w0(o)))
                    return true;
                // Nothing chosen: take the file you are at. Unless you chose just now: Dolphin tells about that a moment later
                patient(w0(o), m_key.isValid() && m_key.elapsed() < 600 ? 12 : 0);
                return true;
            } else if (e->type() == QEvent::KeyPress) {
                m_key.start();
                if (key->text().size() == 1 && key->text().at(0).isPrint())
                    m_typed.start();
            }
        }
        if (e->type() == QEvent::Polish && o->inherits("DolphinContextMenu"))
            extend(static_cast<QMenu *>(o));
        if (e->type() == QEvent::Polish && o->inherits("KPropertiesDialog")) {
            w0(o)->setMinimumWidth(570);
            if (w0(o)->layout())
                w0(o)->layout()->setContentsMargins(16, 14, 16, 16);
        }
        if (e->type() == QEvent::Polish && o->inherits("StatusBarSpaceInfo"))
            w0(o)->setFixedWidth(0);        // the sidebar says it already
        if ((e->type() == QEvent::FocusIn || e->type() == QEvent::ContextMenu) && o->inherits("KItemListContainer"))
            m_view = w0(o);
        if (o->inherits("KFilePlacesView")) {
            if (e->type() == QEvent::Polish)
                sidebar(static_cast<QListView *>(o));
            else if (e->type() == QEvent::Resize || e->type() == QEvent::Show)
                QTimer::singleShot(0, this, [this, w = QPointer<QWidget>(static_cast<QWidget *>(o))] { if (w) line(w->window()); });
        }
        if (e->type() == QEvent::Resize && o->inherits("KSqueezedTextLabel") && o->parent() && w0(o)->window()->inherits("DolphinMainWindow"))
            QTimer::singleShot(0, o, [label = static_cast<KSqueezedTextLabel *>(o)] { room(label); });
        if (e->type() == QEvent::Paint && (o->inherits("KDEPrivate::KUrlNavigatorButton") || o->inherits("KUrlNavigatorButton"))) {
            crumb(static_cast<QWidget *>(o));
            return true;
        }
        if (e->type() == QEvent::Polish && (o->inherits("KDEPrivate::KUrlNavigatorButton") || o->inherits("KUrlNavigatorButton"))) {
            w0(o)->setFont(font(17));       // it measures itself with this
            QMetaObject::invokeMethod(o, [w = w0(o)] { w->setMinimumWidth(w->sizeHint().width()); }, Qt::QueuedConnection);
        }
        if (e->type() == QEvent::Paint && (o->inherits("KDEPrivate::KUrlNavigatorDropDownButton") || o->inherits("KUrlNavigatorDropDownButton"))) {
            more(static_cast<QWidget *>(o));
            return true;
        }
        return false;
    }

    // Told by Dolphin, for peeking
    Q_SLOT void chosen(const KFileItemList &items)
    {
        m_chosen = items;
        if (m_look)
            m_look(&m_chosen);
    }
    Q_SLOT void pointed(const KFileItem &item) { m_pointed = item; }

private:
    // Right-click: look inside, make a picture the theme, give a folder a colour
    void extend(QMenu *menu)
    {
        if (menu->property("premium").toBool() || m_chosen.isEmpty() || menu->actions().isEmpty() || !m_view)
            return;
        menu->setProperty("premium", true);
        QStringList folders;
        for (const KFileItem &item : std::as_const(m_chosen)) {
            if (item.localPath().isEmpty())
                return;         // on a phone or a server, or in the trash
            if (item.isDir() && item.isWritable())
                folders << item.localPath();
        }
        const KFileItem first = m_chosen.first();
        QAction *top = menu->actions().constFirst();
        auto *look = new QAction(QIcon::fromTheme(QStringLiteral("view-preview")), QStringLiteral("Look Inside\tSpace"), menu);
        connect(look, &QAction::triggered, this, [this] { QTimer::singleShot(0, this, [this] { if (m_view) peek(m_view); }); });
        menu->insertAction(top, look);
        static const QStringList fits = {QStringLiteral("image/png"), QStringLiteral("image/jpeg"), QStringLiteral("image/webp"), QStringLiteral("image/gif")};
        const QString maker = QDir::homePath() + QStringLiteral("/.config/theme/files-look/make-theme.py");
        if (m_chosen.size() == 1 && fits.contains(first.mimetype()) && QFile::exists(maker)) {
            auto *make = new QAction(QIcon::fromTheme(QStringLiteral("preferences-desktop-color")), QStringLiteral("Make This My Theme"), menu);
            connect(make, &QAction::triggered, this, [maker, path = first.localPath()] { QProcess::startDetached(maker, {path}); });
            menu->insertAction(top, make);
        }
        auto add = [this, menu, top](const char *icon, const QString &text, const char *what) {
            auto *act = new QAction(QIcon::fromTheme(QLatin1String(icon)), text, menu);
            connect(act, &QAction::triggered, this, [this, what] { QTimer::singleShot(0, this, [this, what] {
                if (m_view && load())
                    if (const auto go = reinterpret_cast<Open>(m_lib.resolve(what)))
                        go(m_view->window(), m_view, &m_chosen);
            }); });
            menu->insertAction(top, act);
        };
        QStringList files;
        for (const KFileItem &item : std::as_const(m_chosen))
            files << item.localPath();
        if (std::all_of(files.cbegin(), files.cend(), canUnpack))
            add("archive-extract", QStringLiteral("Unpack"), "peekUnpack");
        else if (canPack(files)) {
            add("archive-insert", QStringLiteral("Pack"), "peekPack");
            add("object-locked", QStringLiteral("Pack with Password"), "peekPackLocked");
        }
        menu->insertSeparator(top);
        if (folders.size() == m_chosen.size()) {
            auto *row = new QWidgetAction(menu);
            row->setDefaultWidget(new Dots(folders, menu));
            menu->insertAction(menu->actions().constLast(), row);
            menu->insertSeparator(menu->actions().constLast());
        }
    }

    // Space shows what is in the file: peek.cpp, loaded now and not before
    bool load()
    {
        if (!m_open) {
            m_lib.setFileName(QDir::homePath() + QStringLiteral("/.local/lib/qt6/files-peek.so"));
            m_open = reinterpret_cast<Open>(m_lib.resolve("peekOpen"));
            m_look = reinterpret_cast<LookAt>(m_lib.resolve("peekLook"));
            if (!m_open)
                qWarning("Peek: %s", qPrintable(m_lib.errorString()));
        }
        return m_open;
    }
    bool peek(QWidget *view)
    {
        if ((m_chosen.isEmpty() && m_pointed.isNull()) || !load())
            return false;
        const KFileItemList items = m_chosen.isEmpty() ? KFileItemList{m_pointed} : m_chosen;
        m_open(view->window(), view, &items);
        return true;
    }
    using Open = void (*)(QWidget *, QWidget *, const KFileItemList *);
    using LookAt = void (*)(const KFileItemList *);
    QLibrary m_lib;
    Open m_open = nullptr;
    LookAt m_look = nullptr;
    KFileItemList m_chosen;
    KFileItem m_pointed;
    QPointer<QWidget> m_view;       // the files you last used
    QElapsedTimer m_typed, m_key;
    void patient(QWidget *w, int times)
    {
        if (times > 0)
            return QTimer::singleShot(60, w, [this, w, times] { if (w->hasFocus() && !peek(w)) patient(w, times - 1); });
        QKeyEvent take(QEvent::KeyPress, Qt::Key_Space, Qt::ControlModifier);
        QCoreApplication::sendEvent(w, &take);
        QTimer::singleShot(350, w, [this, w] { if (w->hasFocus()) peek(w); });
    }

    static QWidget *w0(QObject *o) { return static_cast<QWidget *>(o); }

    // Dolphin measures the line at the bottom a little too tight, and then leaves out letters
    static void room(KSqueezedTextLabel *label)
    {
        QWidget *bar = label;
        while (bar && !bar->inherits("DolphinStatusBar"))
            bar = bar->parentWidget();
        if (!bar || !bar->parentWidget() || label->text() == label->fullText())
            return;
        const int missing = label->fontMetrics().horizontalAdvance(label->fullText()) + 6 - label->width();
        const int most = bar->parentWidget()->width() - 40;
        if (missing > 0 && bar->width() < most)
            bar->setFixedWidth(qMin(most, bar->width() + missing));
    }

    static void sidebar(QListView *view)
    {
        if (!view->model() || view->property("premium").toBool())
            return;
        view->setProperty("premium", true);
        view->model()->setProperty("placesView", QVariant::fromValue<QObject *>(view));
        view->setItemDelegateForColumn(0, new Place(view));
        view->setMinimumWidth(170);
        // On a new installation the sidebar starts with your folders and drives only; right-click there shows the rest
        KConfigGroup first(KSharedConfig::openConfig(QStringLiteral("dolphinrc")), QStringLiteral("Sidebar"));
        if (auto *model = qobject_cast<KFilePlacesModel *>(view->model()); model && first.readEntry("CalmStart", false)) {
            for (auto group : {KFilePlacesModel::RemoteType, KFilePlacesModel::RecentlySavedType, KFilePlacesModel::SearchForType, KFilePlacesModel::TagsType})
                model->setGroupHidden(group, true);
            first.deleteEntry("CalmStart");
            first.sync();
        }
        view->setHorizontalScrollBarPolicy(Qt::ScrollBarAlwaysOff);
        view->setVerticalScrollMode(QAbstractItemView::ScrollPerPixel);
    }

    void arrange(QMainWindow *window)
    {
        if (window->property("premium").toBool())
            return;
        window->setProperty("premium", true);
        connect(window, SIGNAL(selectionChanged(KFileItemList)), this, SLOT(chosen(KFileItemList)));
        connect(window, SIGNAL(requestItemInfo(KFileItem)), this, SLOT(pointed(KFileItem)));
        if (auto *select = window->findChild<QAction *>(QStringLiteral("toggle_selection_mode")); select && select->shortcut() == QKeySequence(Qt::Key_Space))
            select->setShortcut(QKeySequence(Qt::CTRL | Qt::Key_Space));      // Space alone looks inside
        // As wide as in the Settings app, unless you made it wider
        const auto docks = window->findChildren<QDockWidget *>();
        for (QDockWidget *dock : docks)
            if (dock->objectName() == QLatin1String("placesDock") && dock->width() < 200)
                window->resizeDocks({dock}, {Wide}, Qt::Horizontal);
        auto *edge = new QWidget(window);       // one thin line between the sidebar and the files, from top to bottom
        edge->setObjectName(QStringLiteral("premiumEdge"));
        edge->setAttribute(Qt::WA_TransparentForMouseEvents);
        edge->setAttribute(Qt::WA_StyledBackground);
        line(window);
    }

    static void line(QWidget *window)
    {
        auto *edge = window->findChild<QWidget *>(QStringLiteral("premiumEdge"), Qt::FindDirectChildrenOnly);
        auto *dock = window->findChild<QDockWidget *>(QStringLiteral("placesDock"));
        if (!edge)
            return;
        const bool shown = dock && dock->isVisible() && !dock->isFloating() && dock->x() == 0;
        edge->setVisible(shown);
        if (shown) {
            edge->setGeometry(dock->geometry().right() + 1, 0, 1, window->height());
            edge->raise();
        }
    }

    // The path at the top: parents quiet, the folder you are in as a title
    static void crumb(QWidget *w)
    {
        const QString text = w->property("text").toString().remove(QLatin1Char('&'));
        bool last = true;
        const auto others = w->parentWidget()->findChildren<QWidget *>(Qt::FindDirectChildrenOnly);
        for (QWidget *other : others)
            if (other != w && other->isVisible() && other->metaObject() == w->metaObject() && other->x() > w->x())
                last = false;
        const QPalette pal = QGuiApplication::palette();
        const QColor ink = pal.color(QPalette::WindowText);
        const bool over = w->underMouse();
        QPainter p(w);
        p.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
        if (over && !last)
            pill(&p, QRectF(w->rect()).adjusted(0, 3, -13, -3), alpha(ink, 0.07), 8);
        p.setFont(font(last ? 16 : 14, last ? QFont::DemiBold : QFont::Normal));
        p.setPen(last ? ink : alpha(ink, over ? 0.95 : 0.6));
        const int wide = w->width() - (last ? 6 : 20);
        p.drawText(QRect(6, 0, wide, w->height()), Qt::AlignLeft | Qt::AlignVCenter, p.fontMetrics().elidedText(text, Qt::ElideMiddle, wide));
        if (!last)
            p.drawPixmap(QPoint(w->width() - 14, (w->height() - 14) / 2), tinted(QIcon::fromTheme(QStringLiteral("go-next")), 14, alpha(ink, 0.4), p.device()->devicePixelRatioF()));
    }

    // The folders above that did not fit
    static void more(QWidget *w)
    {
        const QColor ink = QGuiApplication::palette().color(QPalette::WindowText);
        QPainter p(w);
        p.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
        const int size = qMin(16, w->width());
        p.drawPixmap(QPoint((w->width() - size) / 2, (w->height() - size) / 2), tinted(QIcon::fromTheme(QStringLiteral("view-more-symbolic")), size, alpha(ink, w->underMouse() ? 0.9 : 0.4), p.device()->devicePixelRatioF()));
    }

    static constexpr int Wide = 214;

    // Dolphin gives the file area its own shade; keep it level with the window.
    static void level(QWidget *view)
    {
        // Two nested layers each hold the colour, and the inner one is what you see.
        const QWidget *parent = view->parentWidget();
        if (!parent || !(parent->inherits("KItemListContainer") || parent->inherits("KItemListContainerViewport")))
            return;
        const QColor bg = QGuiApplication::palette().color(QPalette::Window);
        QPalette p = view->palette();
        if (p.color(view->backgroundRole()) != bg) {
            p.setColor(view->backgroundRole(), bg);
            view->setPalette(p);
        }
    }

    // Views made before the look was ready only listen to changes, so make one.
    void refresh()
    {
        recolour();
        const QPalette real = QGuiApplication::palette();
        QPalette other = real;
        QColor c = real.color(QPalette::Text);
        c.setRed(c.red() ^ 1);
        other.setColor(QPalette::Text, c);
        QApplication::setPalette(other);
        QApplication::setPalette(real);
        dress(QString());
        dress(m_sheet);
    }

    // Qt tells every widget about the new look while it walks through a list of them. If one answers by
    // deleting another, Qt trips over the hole. So the news waits until Qt is done.
    void dress(const QString &sheet)
    {
        m_dressing = true;
        qApp->setStyleSheet(sheet);
        m_dressing = false;
        const auto news = std::exchange(m_news, {});
        for (const auto &[widget, type] : news)
            if (widget) {
                QEvent e(type);
                QCoreApplication::sendEvent(widget, &e);
            }
    }

    void recolour()
    {
        QPalette p = QGuiApplication::palette();
        const QColor bg = p.color(QPalette::Window), text = p.color(QPalette::WindowText);
        // Selections are a light tint, so their text stays the normal colour.
        if (qAbs(p.color(QPalette::HighlightedText).red() - text.red()) > 1 || p.color(QPalette::Base) != bg) {
            for (auto g : {QPalette::Active, QPalette::Inactive, QPalette::Disabled}) {
                p.setColor(g, QPalette::HighlightedText, text);
                p.setColor(g, QPalette::Base, bg);          // one calm surface
            }
            QApplication::setPalette(p);
        }
        const QString sheet = build(bg, text, p.color(QPalette::Highlight), p.color(QPalette::Button));
        if (sheet != m_sheet) {
            m_sheet = sheet;
            dress(sheet);
        }
        const auto widgets = QApplication::allWidgets();
        for (QWidget *w : widgets)
            level(w);
    }

    static QString build(QColor bg, QColor text, QColor accent, QColor raised)
    {
        QString s = QStringLiteral(R"(
QMainWindow, QDockWidget, QDockWidget > QWidget { background: @bg; }
QMainWindow::separator { background: transparent; width: 6px; height: 6px; }
QSplitter::handle { background: transparent; }

QToolBar { background: @bg; border: none; padding: 11px 12px 9px 12px; spacing: 4px; }
#premiumEdge { background: @hair; }
QToolBar::separator { background: @line; width: 1px; margin: 7px 5px; }
QToolBar QToolButton { background: transparent; border: none; border-radius: 9px; padding: 6px; }
QToolBar QToolButton:hover { background: @hover; }
QToolBar QToolButton:pressed, QToolBar QToolButton:checked { background: @tint; }
QToolBar QToolButton[popupMode="1"] { padding-right: 13px; }
QToolBar QToolButton::menu-button { border: none; width: 12px; border-top-right-radius: 9px; border-bottom-right-radius: 9px; }
QToolBar QToolButton::menu-indicator { image: none; }

QMenuBar { background: @bg; border: none; padding: 4px 8px 0px 8px; }
QMenuBar::item { background: transparent; color: @muted; border-radius: 8px; padding: 5px 10px; }
QMenuBar::item:selected, QMenuBar::item:pressed { background: @hover; color: @text; }
QHeaderView { background: transparent; border: none; }
QHeaderView::section { background: transparent; color: @muted; border: none; padding: 5px 8px; }
QStatusBar { background: @bg; border: none; }
QStatusBar::item { border: none; }
DolphinStatusBar QLabel { color: @muted; }
KSeparator { background: @hair; border: none; max-height: 1px; }
QProgressBar { background: @hover; border: none; border-radius: 2px; max-height: 4px; color: transparent; }
QProgressBar::chunk { background: @accent; border-radius: 2px; }

Search--Bar QToolButton, Search--Bar QPushButton, DolphinSearchBar QToolButton { background: transparent; color: @muted; border: none; border-radius: 9px; padding: 5px 11px; }
Search--Bar QToolButton:hover, Search--Bar QPushButton:hover { background: @hover; color: @text; }
Search--Bar QToolButton:checked, Search--Bar QPushButton:checked { background: @tint; color: @text; }
Search--Bar QToolButton::menu-indicator, Search--Bar QPushButton::menu-indicator { image: none; width: 0px; }
Search--Bar QLineEdit QToolButton { padding: 2px; }

QTabWidget::pane { border: none; }
QTabBar { background: transparent; border: none; qproperty-drawBase: 0; }
QTabBar::tab { background: transparent; color: @muted; border: none; border-radius: 9px; padding: 6px 12px; margin: 2px 2px 6px 2px; min-width: 70px; }
QTabBar::tab:hover { background: @hover; color: @text; }
QTabBar::tab:selected { background: @tint; color: @text; }
QTabBar::close-button { image: url(@dir/close.svg); subcontrol-position: right; border-radius: 7px; width: 14px; height: 14px; margin: 1px 3px 1px 6px; }
QTabBar::close-button:hover { image: url(@dir/close-hover.svg); background: @press; }

KFilePlacesView { background: transparent; border: none; padding: 2px 10px 10px 10px; }

QLineEdit, QSpinBox, QComboBox { background: @surface; color: @text; border: 1px solid @hair; border-radius: 9px; padding: 4px 8px; selection-background-color: @accent; selection-color: @bg; }
QLineEdit:focus, QSpinBox:focus, QComboBox:focus { border-color: @accent; }
QComboBox::drop-down { border: none; width: 20px; }
QCheckBox::indicator { width: 14px; height: 14px; border: 1px solid @faint; border-radius: 5px; }
QCheckBox::indicator:checked { background: @accent; border-color: @accent; image: url(@dir/check.svg); }
QTextEdit, QPlainTextEdit { selection-background-color: @accent; selection-color: @bg; }

QDialog QPushButton { background: @hover; color: @text; border: 1px solid @hair; border-radius: 9px; padding: 6px 14px; }
QDialog QPushButton:hover { background: @press; }
QDialog QPushButton:default { background: @accent; color: @bg; border-color: transparent; }
QDialog QPushButton:disabled { color: @faint; }

QMenu { background: @raised; border: 1px solid @line; border-radius: 13px; padding: 6px; }
QMenu::item { background: transparent; color: @text; border-radius: 8px; padding: 6px 22px 6px 10px; }
QMenu::item:selected { background: @tint; }
QMenu::item:disabled { color: @faint; }
QMenu::icon { padding-left: 8px; }
QMenu::separator { height: 1px; background: @line; margin: 5px 8px; }
QToolTip { background: @raised; color: @text; border: 1px solid @line; padding: 5px 8px; }

QScrollBar { background: transparent; border: none; }
QScrollBar:vertical { width: 10px; margin: 2px; }
QScrollBar:horizontal { height: 10px; margin: 2px; }
QScrollBar::handle { background: @thumb; border-radius: 3px; }
QScrollBar::handle:hover { background: @accent; }
QScrollBar::handle:vertical { min-height: 36px; }
QScrollBar::handle:horizontal { min-width: 36px; }
QScrollBar::add-line, QScrollBar::sub-line { width: 0; height: 0; }
QScrollBar::add-page, QScrollBar::sub-page { background: transparent; }
)");
        auto put = [&s](const char *name, const QString &v) { s.replace(QLatin1Char('@') + QLatin1String(name), v); };
        put("dir", QDir::homePath() + QStringLiteral("/.config/theme/files-look"));
        put("bg", css(bg));
        put("raised", css(raised));
        put("surface", css(text, 0.05));
        put("hover", css(text, 0.09));
        put("press", css(text, 0.15));
        put("hair", css(text, 0.07));
        put("line", css(text, 0.13));
        put("thumb", css(text, 0.22));
        put("tint", css(accent, 0.22));
        put("accent", css(accent));
        put("muted", css(text, 0.65));
        put("faint", css(text, 0.35));
        put("text", css(text));
        return s;
    }

    QTimer m_later;
    bool m_dressing = false;
    QList<std::pair<QPointer<QWidget>, QEvent::Type>> m_news;
    QString m_sheet;
    bool m_started = false;
};

extern "C" Q_DECL_EXPORT void startLook()
{
    static Look *look = new Look;
    Q_UNUSED(look)
}

#include "look.moc"
