#include "qml_network.h"

#include <QNetworkAccessManager>
#include <QNetworkRequest>
#include <QQmlNetworkAccessManagerFactory>

namespace kryptopass::desktop::native
{
namespace
{
class LocalOnlyManager final : public QNetworkAccessManager
{
public:
    using QNetworkAccessManager::QNetworkAccessManager;

protected:
    QNetworkReply *createRequest(Operation operation, const QNetworkRequest &request, QIODevice *outgoingData) override
    {
        const auto scheme = request.url().scheme();
        if (scheme == QLatin1String("qrc") || scheme == QLatin1String("data") || request.url().isLocalFile())
            return QNetworkAccessManager::createRequest(operation, request, outgoingData);
        // Without an address the reply fails by itself, and nothing is sent.
        return QNetworkAccessManager::createRequest(operation, QNetworkRequest(), nullptr);
    }
};

class LocalOnlyFactory final : public QQmlNetworkAccessManagerFactory
{
public:
    // Called from the image loading threads too.
    QNetworkAccessManager *create(QObject *parent) override
    {
        return new LocalOnlyManager(parent);
    }
};
}

void block_qml_network(QQmlEngine &engine)
{
    // The engine does not own it.
    static LocalOnlyFactory factory;
    engine.setNetworkAccessManagerFactory(&factory);
}
}
