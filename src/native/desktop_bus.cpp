#include "native/desktop_bus.h"
#include "native/sensitive_clipboard.h"

#include <KAboutData>
#include <KDBusService>
#include <KWindowSystem>
#include <QByteArray>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusReply>
#include <QGuiApplication>
#include <QPointer>
#include <QTimer>
#include <QWindow>

#include <algorithm>
#include <chrono>
#include <cstddef>

namespace
{
// Set by installMainWindowStateSaver; marks the main window among the top-level ones.
constexpr auto kMainWindowProperty = "kryptopassMainWindowStateSaverInstalled";
QPointer<KDBusService> service;
QPointer<QObject> vaultActionReceiver;

// How long a token given over the bus waits for the window it is meant for.
constexpr auto kActivationTokenLifetime = std::chrono::seconds(5);

// Qt reads the token from this variable, once, when a window is next activated.
// Copies that need no approval open no window, so an unused token is dropped.
void offerActivationToken(const QString &token)
{
    constexpr auto variable = "XDG_ACTIVATION_TOKEN";
    const QByteArray value = token.toUtf8();
    qputenv(variable, value);
    QTimer::singleShot(kActivationTokenLifetime, qApp, [value] {
        if (qgetenv(variable) == value)
            qunsetenv(variable);
    });
}

void raiseMainWindow()
{
    for (QWindow *window : QGuiApplication::topLevelWindows()) {
        if (!window->property(kMainWindowProperty).toBool())
            continue;
        if (window->windowState() & Qt::WindowMinimized)
            window->showNormal();
        else
            window->show();
        // The activation token is only available while activateRequested runs.
        KWindowSystem::updateStartupId(window);
        window->raise();
        KWindowSystem::activateWindow(window);
        return;
    }
}
}

namespace kryptopass::desktop::native
{

bool register_unique_application()
{
    // KDBusService names the bus <reversed organization domain>.<component>, and our
    // component already is the full app ID. Lend it the last label only while it
    // registers, so the bus name equals the desktop file ID; settings, shortcuts and
    // the handbook keep using the real component name.
    const KAboutData about = KAboutData::applicationData();
    const QString appId = about.componentName();
    QStringList domainLabels = about.organizationDomain().split(QLatin1Char('.'));
    std::reverse(domainLabels.begin(), domainLabels.end());
    const QString domainPrefix = domainLabels.join(QLatin1Char('.')) + QLatin1Char('.');
    if (appId.startsWith(domainPrefix)) {
        KAboutData busAbout(appId.mid(domainPrefix.size()), about.displayName(), about.version());
        busAbout.setOrganizationDomain(about.organizationDomain().toUtf8());
        busAbout.setDesktopFileName(about.desktopFileName());
        KAboutData::setApplicationData(busAbout);
    }
    // A duplicate instance forwards its arguments to the running one and exits here,
    // before it opens the vault or starts device listeners.
    service = new KDBusService(KDBusService::Unique | KDBusService::NoExitOnFailure, qApp);
    KAboutData::setApplicationData(about);
    return service->isRegistered();
}

void install_activation_receiver(QObject *receiver)
{
    if (!service)
        return;
    QObject::connect(service, &KDBusService::activateRequested, receiver, [receiver](const QStringList &arguments, const QString &workingDirectory) {
        raiseMainWindow();
        QMetaObject::invokeMethod(receiver, "receiveActivation", Qt::DirectConnection, Q_ARG(QStringList, arguments), Q_ARG(QString, workingDirectory));
    });
}

void install_vault_bus_actions(QObject *receiver)
{
    vaultActionReceiver = receiver;
}


void dispatch_bus_action(rust::Str action, rust::Str argument) noexcept
{
    auto *app = QCoreApplication::instance();
    if (app == nullptr)
        return;
    const QString name = QString::fromUtf8(action.data(), static_cast<qsizetype>(action.size()));
    const QString text = QString::fromUtf8(argument.data(), static_cast<qsizetype>(argument.size()));
    // The receiver is only touched on the UI thread, where it is created and destroyed.
    QMetaObject::invokeMethod(
        app,
        [name, text] {
            if (name == QLatin1String("activationToken")) {
                offerActivationToken(text);
                return;
            }
            if (vaultActionReceiver)
                QMetaObject::invokeMethod(vaultActionReceiver, "receiveBusAction", Qt::QueuedConnection, Q_ARG(QString, name), Q_ARG(QString, text));
        },
        Qt::QueuedConnection);
}

void queue_sensitive_copy(rust::Str text) noexcept
{
    auto *app = QCoreApplication::instance();
    if (app == nullptr)
        return;
    QString value = QString::fromUtf8(text.data(), static_cast<qsizetype>(text.size()));
    QMetaObject::invokeMethod(
        app,
        [value = std::move(value)]() mutable {
            copy_sensitive(value, auto_clear_seconds());
            value.fill(QChar(u'\0'));
        },
        Qt::QueuedConnection);
}

}
