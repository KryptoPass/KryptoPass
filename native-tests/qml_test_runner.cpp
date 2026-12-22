// SPDX-FileCopyrightText: 2026 KryptoPass contributors
// SPDX-License-Identifier: GPL-3.0-or-later

// qmltestrunner plus the KI18n context that the application installs, which the
// `KI18n` QML singleton needs.

#include <KLocalizedQmlContext>
#include <KLocalizedString>

#include <QObject>
#include <QQmlEngine>
#include <QtQuickTest>

class Setup : public QObject
{
    Q_OBJECT

public Q_SLOTS:
    void qmlEngineAvailable(QQmlEngine *engine)
    {
        KLocalizedString::setApplicationDomain(QByteArrayLiteral("org.kryptopass.desktop"));
        KLocalization::setupLocalizedContext(engine);
    }
};

QUICK_TEST_MAIN_WITH_SETUP(kryptopass_qml, Setup)

#include "qml_test_runner.moc"
