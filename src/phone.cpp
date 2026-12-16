#include "DashboardConfig.h"
#include "MjpegView.h"
#include "OpenHabClient.h"

#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QSettings>
#include <QTimer>
#include <QUrl>

class PhoneSession : public QObject
{
    Q_OBJECT
    Q_PROPERTY(OpenHabClient *client READ client NOTIFY changed)
    Q_PROPERTY(QString server READ server NOTIFY changed)
    Q_PROPERTY(QString camera READ camera NOTIFY changed)
public:
    explicit PhoneSession(bool smoke) : m_smoke(smoke)
    {
        if (!smoke) {
            m_server = qEnvironmentVariable("HOMEUI_OPENHAB_URL", m_settings.value("server").toString()).trimmed();
            m_camera = m_settings.value("camera").toString();
            if (!valid(m_server)) m_server.clear();
            if (!valid(m_camera)) m_camera.clear();
        }
        resetClient({});
    }

    OpenHabClient *client() const { return m_client; }
    QString server() const { return m_server; }
    QString camera() const { return m_camera; }

    Q_INVOKABLE bool save(QString server, QString camera, const QString &token)
    {
        server = server.trimmed();
        camera = camera.trimmed();
        if (m_smoke || !valid(server) || !valid(camera) || (server.isEmpty() && !token.isEmpty()))
            return false;
        m_settings.setValue("server", server);
        m_settings.setValue("camera", camera);
        if (server != m_server || !token.isEmpty())
            m_token = token;
        m_server = server;
        m_camera = camera;
        resetClient(m_token);
        m_client->start();
        return true;
    }

signals:
    void changed();

private:
    static bool valid(const QString &address)
    {
        if (address.isEmpty()) return true;
        const QUrl url(address, QUrl::StrictMode);
        return url.isValid() && !url.host().isEmpty() && url.userInfo().isEmpty()
            && !url.hasQuery() && !url.hasFragment()
            && (url.scheme() == "https" || url.scheme() == "http");
    }

    void resetClient(QString token)
    {
        // A new client isolates pending replies and cached states from the previous host.
        auto *old = m_client;
        m_client = new OpenHabClient(this);
        m_client->setEnabled(!m_server.isEmpty());
        if (!m_server.isEmpty())
            m_client->setBaseUrl(m_server);
        const auto envServer = qEnvironmentVariable("HOMEUI_OPENHAB_URL").trimmed();
        if (token.isEmpty() && !envServer.isEmpty() && envServer == m_server)
            token = qEnvironmentVariable("HOMEUI_OPENHAB_TOKEN");
        m_client->setAccessToken(token);
        emit changed();
        if (old) old->deleteLater();
    }

    bool m_smoke;
    QSettings m_settings;
    QString m_server, m_camera, m_token;
    OpenHabClient *m_client = nullptr;
};

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    QCoreApplication::setOrganizationName(QStringLiteral("HomeUI"));
    QCoreApplication::setApplicationName(QStringLiteral("HomeUI"));

    DashboardConfig dashboard;
    dashboard.setSourcePath(QStringLiteral(":/config/phone.json"));
    if (!dashboard.reload()) {
        qCritical() << dashboard.errorText();
        return 1;
    }

    const bool smoke = app.arguments().contains(QStringLiteral("--smoke-test"));
    PhoneSession session(smoke);
    qmlRegisterType<MjpegView>("HomeUI", 1, 0, "MjpegView");
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("dashboardConfig"), &dashboard);
    engine.rootContext()->setContextProperty(QStringLiteral("phone"), &session);
    engine.load(QUrl(QStringLiteral("qrc:/HomeUI/qml/Phone.qml")));
    if (engine.rootObjects().isEmpty())
        return 1;

    if (smoke) {
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        if (!window) return 1;
        QTimer capture;
        QVariantList rooms;
        for (const auto &page : dashboard.pages()) {
            for (const auto &panel : page.toMap().value("panels").toList()) {
                if (panel.toMap().value("type").toString() == "controls")
                    rooms.append(panel);
            }
        }
        int page = 0;
        QObject::connect(&capture, &QTimer::timeout, window, [&]() {
            const QString name = page == 0 ? "phone-preview.png" : QString("phone-%1.png").arg(page);
            if (!window->grabWindow().save(name)) {
                app.exit(1);
                return;
            }
            ++page;
            if (page < 5) {
                window->setProperty("tab", page);
            } else if (page == 5) {
                window->resize(320, 568);
                window->setProperty("tab", 0);
            } else if (page == 6) {
                window->setProperty("tab", 1);
                window->setProperty("floorIndex", 1);
            } else if (page - 7 < rooms.size()) {
                window->setProperty("room", rooms.at(page - 7));
            } else {
                app.quit();
            }
        });
        capture.start(450);
        return app.exec();
    }

    bool suspended = false;
    QObject::connect(&app, &QGuiApplication::applicationStateChanged, &session,
                     [&](Qt::ApplicationState state) {
        if (state == Qt::ApplicationSuspended || state == Qt::ApplicationHidden)
            suspended = true;
        if (state == Qt::ApplicationActive && suspended) {
            suspended = false;
            session.client()->refreshItems();
            session.client()->reconnectEvents();
        }
    });
    session.client()->start();
    return app.exec();
}

#include "phone.moc"
