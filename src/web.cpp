#include "DashboardConfig.h"
#include "InfluxHistoryClient.h"
#include "MjpegView.h"
#include "OpenHabClient.h"
#include "SonosClient.h"
#include <QJsonDocument>
#include <QJsonObject>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <emscripten/val.h>

int main(int argc, char **argv)
{
    // The browser event loop outlives main().
    static QGuiApplication app(argc, argv);
    static DashboardConfig config;
    static OpenHabClient client;
    static InfluxHistoryClient history;
    static SonosClient sonos;
    static QObject mqtt;
    static QNetworkAccessManager network;
    static QQmlApplicationEngine engine;
    engine.addImportPath("qrc:/");
    const auto origin = QString::fromStdString(
        emscripten::val::global("location")["origin"].as<std::string>());
    client.setBaseUrl(origin);
    history.setHistoryFallback(&client);
    qmlRegisterType<MjpegView>("HomeUI", 1, 0, "MjpegView");
    auto *context = engine.rootContext();
    context->setContextProperty("dashboardConfig", &config);
    context->setContextProperty("openhabClient", &client);
    context->setContextProperty("influxHistoryClient", &history);
    context->setContextProperty("sonosClient", &sonos);
    context->setContextProperty("mqttClient", &mqtt);
    const int font = QFontDatabase::addApplicationFont(":/homeui-fonts/Antonio-LCARS.ttf");
    context->setContextProperty("lcarsFontFamily", QFontDatabase::applicationFontFamilies(font).value(0));
    auto *reply = network.get(QNetworkRequest(QUrl(origin + "/dashboard.json")));
    QObject::connect(reply, &QNetworkReply::finished, reply, [reply] {
        reply->deleteLater();
        config.setSourcePath("/dashboard.json");
        const auto data = reply->readAll();
        if (reply->error()) {
            const auto detail = QJsonDocument::fromJson(data).object().value("error").toString();
            config.reportLoadError(QStringLiteral("Could not fetch /dashboard.json. %1")
                .arg(detail.isEmpty() ? reply->errorString() : detail));
        } else if (config.loadJson(data)) {
            client.start();
        }
        engine.load(QUrl("qrc:/HomeUI/qml/Main.qml"));
    });
    return app.exec();
}
