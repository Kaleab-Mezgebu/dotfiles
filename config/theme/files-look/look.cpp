// The look of the file explorer and Kate. Loaded only in the apps listed in qt-plugin/wallpaper.cpp.
// All colours come from the palette, so it follows the theme switcher.
#include <QApplication>
#include <QDir>
#include <QEvent>
#include <QFont>
#include <QMenu>
#include <QPainter>
#include <QProxyStyle>
#include <QStyleFactory>
#include <QStyleOption>
#include <QTimer>

static QString css(QColor c, double a = 1)
{
    return QStringLiteral("rgba(%1,%2,%3,%4)").arg(c.red()).arg(c.green()).arg(c.blue()).arg(qRound(a * 255));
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
        case PE_PanelItemViewItem: {        // files and sidebar entries
            const bool on = o->state & State_Selected, over = o->state & State_MouseOver;
            if (!on && !over)
                return;
            QColor fill = o->palette.color(on ? QPalette::Highlight : QPalette::WindowText);
            fill.setAlphaF(on ? (over ? 0.42 : 0.34) : 0.08);
            p->save();
            p->setRenderHint(QPainter::Antialiasing);
            p->setPen(Qt::NoPen);
            p->setBrush(fill);
            p->drawRoundedRect(QRectF(o->rect).adjusted(1, 1, -1, -1), 9, 9);
            p->restore();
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

    int styleHint(StyleHint h, const QStyleOption *o, const QWidget *w, QStyleHintReturn *r) const override
    {
        if (h == SH_EtchDisabledText || h == SH_DitherDisabledText)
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

class Look : public QObject
{
public:
    Look()
    {
        m_later.setSingleShot(true);
        connect(&m_later, &QTimer::timeout, this, &Look::recolour);
        qApp->installEventFilter(this);
    }

    bool eventFilter(QObject *o, QEvent *e) override
    {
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
        else if (e->type() == QEvent::Show && o->inherits("DolphinMainWindow"))
            QTimer::singleShot(0, this, &Look::refresh);
        return false;
    }

private:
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
        qApp->setStyleSheet(QString());
        qApp->setStyleSheet(m_sheet);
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
            qApp->setStyleSheet(sheet);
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

QToolBar { background: @bg; border: none; padding: 7px 8px 5px 8px; spacing: 4px; }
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

QTabWidget::pane { border: none; }
QTabBar { background: transparent; border: none; qproperty-drawBase: 0; }
QTabBar::tab { background: transparent; color: @muted; border: none; border-radius: 9px; padding: 6px 12px; margin: 2px 2px 6px 2px; min-width: 70px; }
QTabBar::tab:hover { background: @hover; color: @text; }
QTabBar::tab:selected { background: @tint; color: @text; }
QTabBar::close-button { image: url(@dir/close.svg); subcontrol-position: right; border-radius: 7px; width: 14px; height: 14px; margin: 1px 3px 1px 6px; }
QTabBar::close-button:hover { image: url(@dir/close-hover.svg); background: @press; }

KFilePlacesView { background: @surface; border: 1px solid @hair; border-radius: 14px; padding: 6px; margin: 0px 2px 8px 8px; }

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
    QString m_sheet;
    bool m_started = false;
};

extern "C" Q_DECL_EXPORT void startLook()
{
    static Look *look = new Look;
    Q_UNUSED(look)
}
