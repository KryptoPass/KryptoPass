#include "native/desktop_bus.h"

#include <KAboutData>
#include <KDBusService>
#include <KWindowSystem>
#include <QByteArray>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusReply>
#include <QGuiApplication>
#include <QPointer>
#include <QWindow>

#include <algorithm>
#include <cstddef>

namespace
{
constexpr auto kVaultObjectPath = "/Vault";
// Set by installMainWindowStateSaver; marks the main window among the top-level ones.
constexpr auto kMainWindowProperty = "kryptopassMainWindowStateSaverInstalled";
QPointer<KDBusService> service;
QPointer<QObject> vaultActionReceiver;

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

void dispatchVaultAction(const QString &action)
{
    if (!vaultActionReceiver)
        return;
    QMetaObject::invokeMethod(vaultActionReceiver, "receiveTrayAction", Qt::QueuedConnection, Q_ARG(QString, action));
}
}

namespace kryptopass::desktop::native
{

void VaultBusAdaptor::set_locked(bool locked)
{
    if (locked_ == locked)
        return;
    locked_ = locked;
    Q_EMIT lockedChanged(locked_);
}

void VaultBusAdaptor::Lock()
{
    Q_EMIT lockRequested();
}

void VaultBusAdaptor::ShowWindow()
{
    Q_EMIT showWindowRequested();
}

void VaultBusAdaptor::NewEntry()
{
    if (locked_)
        return;
    Q_EMIT newEntryRequested();
}

void VaultBusAdaptor::Search()
{
    if (locked_)
        return;
    Q_EMIT searchRequested();
}

bool VaultBusAdaptor::IsLocked() const
{
    return locked_;
}

void VaultBusAdaptor::Configure()
{
    Q_EMIT configureRequested();
}

void VaultBusAdaptor::ShowDevices()
{
    Q_EMIT showDevicesRequested();
}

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

void install_vault_bus(QObject *receiver)
{
    auto *adaptor = new VaultBusAdaptor(receiver);
    QObject::connect(adaptor, &VaultBusAdaptor::lockRequested, receiver, [receiver] {
        QMetaObject::invokeMethod(receiver, "lockForSession", Qt::DirectConnection);
    });
    QObject::connect(adaptor, &VaultBusAdaptor::showWindowRequested, adaptor, [] {
        dispatchVaultAction(QStringLiteral("show"));
    });
    QObject::connect(adaptor, &VaultBusAdaptor::newEntryRequested, adaptor, [] {
        dispatchVaultAction(QStringLiteral("newEntry"));
    });
    QObject::connect(adaptor, &VaultBusAdaptor::searchRequested, adaptor, [] {
        dispatchVaultAction(QStringLiteral("find"));
    });
    QObject::connect(adaptor, &VaultBusAdaptor::configureRequested, adaptor, [] {
        dispatchVaultAction(QStringLiteral("configureApp"));
    });
    QObject::connect(adaptor, &VaultBusAdaptor::showDevicesRequested, adaptor, [] {
        dispatchVaultAction(QStringLiteral("devices"));
    });
    if (!QDBusConnection::sessionBus().registerObject(QLatin1String(kVaultObjectPath), adaptor, QDBusConnection::ExportScriptableSlots)) {
        qWarning("Could not export the vault D-Bus interface");
    }
}

void install_vault_bus_actions(QObject *receiver)
{
    vaultActionReceiver = receiver;
}

// The sender's PID is asked twice around the check: had the process exited in
// between, its bus connection would be gone, so a recycled PID cannot pass.
bool RunnerBusAdaptor::callerAllowed() const
{
    if (!calledFromDBus()) {
        return false;
    }
    const QString sender = message().service();
    QDBusConnectionInterface *bus = connection().interface();
    if (bus == nullptr) {
        return false;
    }
    const QDBusReply<uint> before = bus->servicePid(sender);
    if (!before.isValid() || !runner_caller_allowed(before.value())) {
        return false;
    }
    const QDBusReply<uint> after = bus->servicePid(sender);
    return after.isValid() && after.value() == before.value();
}

QString RunnerBusAdaptor::Candidates() const
{
    if (!callerAllowed()) {
        return QStringLiteral("[]");
    }
    const auto bytes = runner_candidates_json();
    return QString::fromUtf8(reinterpret_cast<const char *>(bytes.data()), static_cast<qsizetype>(bytes.size()));
}

bool RunnerBusAdaptor::Copy(const QString &id, const QString &field)
{
    if (!callerAllowed()) {
        return false;
    }
    const QByteArray idBytes = id.toUtf8();
    const QByteArray fieldBytes = field.toUtf8();
    return runner_copy(rust::Str(idBytes.constData(), static_cast<std::size_t>(idBytes.size())),
                       rust::Str(fieldBytes.constData(), static_cast<std::size_t>(fieldBytes.size())));
}

void install_runner_bus(QObject *receiver)
{
#ifdef KRYPTOPASS_KRUNNER
    auto *adaptor = new RunnerBusAdaptor(receiver);
    if (!QDBusConnection::sessionBus().registerObject(QStringLiteral("/Runner"), adaptor, QDBusConnection::ExportScriptableSlots)) {
        qWarning("Could not export the runner D-Bus interface");
    }
#else
    Q_UNUSED(receiver);
#endif
}

void set_vault_bus_locked(bool locked)
{
    auto *adaptor = qobject_cast<VaultBusAdaptor *>(QDBusConnection::sessionBus().objectRegisteredAt(QLatin1String(kVaultObjectPath)));
    if (adaptor)
        adaptor->set_locked(locked);
}

}
