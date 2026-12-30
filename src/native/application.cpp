#include "application.h"
#include "native/system_tray.h"

#include "cxx-qt-lib/qcoreapplication.h"
#include <KWindowStateSaver>
#include <QApplication>
#include <QDBusPendingCallWatcher>
#include <QDeadlineTimer>
#include <QEvent>
#include <QEventLoop>
#include <QPointer>
#include <QQmlApplicationEngine>
#include <QQmlError>
#include <QTimer>
#include <QUrl>
#include <QWindow>

#include <stdexcept>

namespace kryptopass
{
std::unique_ptr<QGuiApplication> newApplication(const QVector<QByteArray> &args)
{
    // KDE's contact editor uses widgets; keep argv alive for the application lifetime.
    auto argsData = std::make_unique<rust::cxxqtlib1::ApplicationArgsData>(args);
    auto app = std::make_unique<QApplication>(argsData->size(), argsData->data());
    // The application owns the arguments as their QObject parent.
    argsData.release()->setParent(app.get());
    // The main window may be hidden in the tray while Settings or Devices is the
    // last visible window; closing that must not end the app. Main.qml quits
    // explicitly when the main window really closes.
    QGuiApplication::setQuitOnLastWindowClosed(false);
    return app;
}

void finishDesktopRegistration()
{
#ifdef Q_OS_LINUX
    // Qt queues host-portal registration until the desktop ID is available.
    // Finish that public bootstrap before PR_SET_DUMPABLE blocks /proc access.
    QCoreApplication::sendPostedEvents(nullptr, QEvent::MetaCall);
    QList<QPointer<QDBusPendingCallWatcher>> pending;
    for (auto *watcher : qApp->findChildren<QDBusPendingCallWatcher *>())
        pending.append(watcher);

    const QDeadlineTimer deadline(1500);
    for (const auto &watcher : pending) {
        if (!watcher || watcher->isFinished())
            continue;
        if (deadline.hasExpired())
            break;
        QEventLoop loop;
        QTimer timeout;
        timeout.setSingleShot(true);
        QObject::connect(watcher, &QDBusPendingCallWatcher::finished, &loop, &QEventLoop::quit);
        QObject::connect(&timeout, &QTimer::timeout, &loop, &QEventLoop::quit);
        timeout.start(static_cast<int>(deadline.remainingTime()));
        loop.exec(QEventLoop::ExcludeUserInputEvents);
    }
#endif
}

void loadMainWindow(QQmlApplicationEngine &engine, const QUrl &url)
{
    bool failed = false;
    QStringList reasons;
    // Its connections end with this function.
    QObject listener;
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &listener, [&failed] {
        failed = true;
    });
    QObject::connect(&engine, &QQmlEngine::warnings, &listener, [&reasons](const QList<QQmlError> &warnings) {
        for (const auto &warning : warnings)
            reasons.append(warning.toString());
    });
    engine.load(url);
    if (failed)
        throw std::runtime_error(reasons.join(QLatin1Char('\n')).toStdString());
}

void installMainWindowStateSaver(const QQmlApplicationEngine &engine)
{
    constexpr auto saverInstalledProperty = "kryptopassMainWindowStateSaverInstalled";
    for (QObject *rootObject : engine.rootObjects()) {
        auto *window = qobject_cast<QWindow *>(rootObject);
        if (!window)
            continue;
        if (window->property(saverInstalledProperty).toBool())
            return;

        new KWindowStateSaver(window, QStringLiteral("MainWindow"));
        kryptopass::desktop::native::attach_system_tray_window(window);
        window->setProperty(saverInstalledProperty, true);
        return;
    }
}
}
