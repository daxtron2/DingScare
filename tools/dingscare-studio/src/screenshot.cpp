// Self-screenshot helper for dingscare-studio.
//
// The window is grabbed with QQuickWindow::grabWindow() after the first
// frameSwapped and a delay. frameSwapped is emitted from the scene graph
// rendering thread (Qt 6 docs), so the slot is connected with
// Qt::QueuedConnection to run grabWindow() on the GUI thread, as required.

#include <QCoreApplication>
#include <QGuiApplication>
#include <QImage>
#include <QKeyEvent>
#include <QQuickWindow>
#include <QSize>
#include <QString>
#include <QTimer>
#include <QWindow>

#include <stdlib.h>

extern "C" void ds_set_env(const char *name, const char *value)
{
    // Qt reads the environment through the C runtime, which does not see
    // SetEnvironmentVariableW. _putenv_s updates the CRT copy.
#ifdef _WIN32
    _putenv_s(name, value);
#else
    setenv(name, value, 1);
#endif
}

namespace {

QString g_path;
int g_delayMs = 500;
int g_requestedWidth = 0;
int g_requestedHeight = 0;
int g_status = -1;
int g_width = 0;
int g_height = 0;
double g_dpr = 1.0;
bool g_scheduled = false;
int g_tabs = 0;
bool g_space = false;
int g_clickX = -1;
int g_clickY = -1;

QQuickWindow *quickWindow()
{
    const QWindowList windows = QGuiApplication::topLevelWindows();
    for (QWindow *window : windows) {
        if (auto *quick = qobject_cast<QQuickWindow *>(window))
            return quick;
    }
    return nullptr;
}

void grab()
{
    if (g_status >= 0)
        return;
    QQuickWindow *window = quickWindow();
    if (!window) {
        g_status = 2;
        QCoreApplication::exit(2);
        return;
    }
    if (g_requestedWidth > 0 && g_requestedHeight > 0) {
        window->setMinimumSize(QSize(0, 0));
        window->setMaximumSize(QSize(16777215, 16777215));
        window->resize(g_requestedWidth, g_requestedHeight);
    }
    const QImage image = window->grabWindow();
    if (image.isNull()) {
        g_status = 3;
        QCoreApplication::exit(3);
        return;
    }
    g_width = image.width();
    g_height = image.height();
    // The grabbed image is already in device pixels and carries no DPR, so report
    // the window's ratio: it explains the pixel size (900x700 at 2.0 -> 1800x1400).
    g_dpr = window->effectiveDevicePixelRatio();
    if (!image.save(g_path, "PNG")) {
        g_status = 4;
        QCoreApplication::exit(4);
        return;
    }
    g_status = 0;
    QCoreApplication::exit(0);
}

void sendKey(int key)
{
    QQuickWindow *window = quickWindow();
    if (!window)
        return;
    QKeyEvent press(QEvent::KeyPress, key, Qt::NoModifier, QString());
    QKeyEvent release(QEvent::KeyRelease, key, Qt::NoModifier, QString());
    QCoreApplication::sendEvent(window, &press);
    QCoreApplication::sendEvent(window, &release);
}

void sendClick()
{
    QQuickWindow *window = quickWindow();
    if (!window || g_clickX < 0)
        return;
    const QPointF local(g_clickX, g_clickY);
    const QPointF global = window->mapToGlobal(local.toPoint());
    QMouseEvent press(QEvent::MouseButtonPress, local, global, Qt::LeftButton, Qt::LeftButton,
                      Qt::NoModifier);
    QCoreApplication::sendEvent(window, &press);
    QMouseEvent release(QEvent::MouseButtonRelease, local, global, Qt::LeftButton, Qt::NoButton,
                        Qt::NoModifier);
    QCoreApplication::sendEvent(window, &release);
}

int g_keysSent = 0;
bool g_spaceSent = false;

// Keys are paced: a burst of Tabs can be coalesced before the scene is ready.
void sendNextKey()
{
    if (g_keysSent < g_tabs) {
        sendKey(Qt::Key_Tab);
        ++g_keysSent;
        QTimer::singleShot(70, sendNextKey);
        return;
    }
    if (g_space && !g_spaceSent) {
        g_spaceSent = true;
        sendKey(Qt::Key_Space);
        QTimer::singleShot(120, sendClick);
        return;
    }
    if (g_clickX >= 0)
        QTimer::singleShot(120, sendClick);
}

void attach()
{
    QQuickWindow *window = quickWindow();
    if (!window) {
        QTimer::singleShot(25, attach);
        return;
    }
    QObject::connect(window, &QQuickWindow::frameSwapped, window, []() {
        if (g_scheduled)
            return;
        g_scheduled = true;
        if (g_tabs > 0 || g_space || g_clickX >= 0)
            QTimer::singleShot(400, sendNextKey);
        QTimer::singleShot(g_delayMs, grab);
    }, Qt::QueuedConnection);
}

} // namespace

extern "C" void ds_screenshot_start(const char *path, int delay_ms, int width, int height, int tabs,
                                    int space, int click_x, int click_y)
{
    g_path = QString::fromUtf8(path);
    g_delayMs = delay_ms;
    g_requestedWidth = width;
    g_requestedHeight = height;
    g_tabs = tabs;
    g_space = space != 0;
    g_clickX = click_x;
    g_clickY = click_y;
    QTimer::singleShot(0, attach);
    // Never hang: grab anyway if no frame swap arrives.
    QTimer::singleShot(15000, []() { grab(); });
}

extern "C" int ds_screenshot_status()
{
    return g_status;
}

extern "C" int ds_screenshot_width()
{
    return g_width;
}

extern "C" int ds_screenshot_height()
{
    return g_height;
}

extern "C" double ds_screenshot_dpr()
{
    return g_dpr;
}
