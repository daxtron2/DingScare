// Self-screenshot helper for dingscare-studio.
//
// The window is grabbed with QQuickWindow::grabWindow() after the first
// frameSwapped and a delay. frameSwapped is emitted from the scene graph
// rendering thread (Qt 6 docs), so the slot is connected with
// Qt::QueuedConnection to run grabWindow() on the GUI thread, as required.

#include <QCoreApplication>
#include <QGuiApplication>
#include <QImage>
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
        QTimer::singleShot(g_delayMs, grab);
    }, Qt::QueuedConnection);
}

} // namespace

extern "C" void ds_screenshot_start(const char *path, int delay_ms, int width, int height)
{
    g_path = QString::fromUtf8(path);
    g_delayMs = delay_ms;
    g_requestedWidth = width;
    g_requestedHeight = height;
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
