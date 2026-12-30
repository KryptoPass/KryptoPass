#pragma once

#include <QByteArray>
#include <QGuiApplication>
#include <QVector>
#include <memory>

class QQmlApplicationEngine;
class QUrl;

namespace kryptopass
{
/// Throws what QML says when the window does not load.
void loadMainWindow(QQmlApplicationEngine &engine, const QUrl &url);
std::unique_ptr<QGuiApplication> newApplication(const QVector<QByteArray> &args);
void finishDesktopRegistration();
void installMainWindowStateSaver(const QQmlApplicationEngine &engine);
}
