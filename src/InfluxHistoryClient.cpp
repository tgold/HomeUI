#include "InfluxHistoryClient.h"
#include "OpenHabClient.h"
#include <QMap>

#include <QDateTime>
#if QT_VERSION >= QT_VERSION_CHECK(6, 5, 0)
#include <QTimeZone>
#endif
#include <QVector>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLoggingCategory>
#include <QNetworkProxy>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QProcessEnvironment>
#include <QUrlQuery>

#include <algorithm>
#include <cmath>
#include <limits>
#include <memory>

namespace {
Q_LOGGING_CATEGORY(lcInflux, "homeui.influx")

QString trimmedEnv(const QProcessEnvironment &env, const QString &name, const QString &fallback = QString())
{
    return env.value(name, fallback).trimmed();
}
} // namespace

InfluxHistoryClient::InfluxHistoryClient(QObject *parent)
    : QObject(parent)
{
    m_network.setProxy(QNetworkProxy::NoProxy);

    const QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    setBaseUrl(trimmedEnv(env, QStringLiteral("HOMEUI_INFLUX_URL")));
    setToken(trimmedEnv(env, QStringLiteral("HOMEUI_INFLUX_TOKEN")));
    setUser(trimmedEnv(env, QStringLiteral("HOMEUI_INFLUX_USER")));
    setPassword(trimmedEnv(env, QStringLiteral("HOMEUI_INFLUX_PASSWORD")));
    setOrg(trimmedEnv(env, QStringLiteral("HOMEUI_INFLUX_ORG")));
    setBucket(trimmedEnv(env, QStringLiteral("HOMEUI_INFLUX_BUCKET")));
    setDatabase(trimmedEnv(env, QStringLiteral("HOMEUI_INFLUX_DATABASE")));
    setRetentionPolicy(trimmedEnv(env, QStringLiteral("HOMEUI_INFLUX_RETENTION_POLICY")));
}

QString InfluxHistoryClient::baseUrl() const
{
    QString url = m_baseUrl.toString();
    while (url.endsWith(QLatin1Char('/'))) {
        url.chop(1);
    }
    return url;
}

void InfluxHistoryClient::setBaseUrl(const QString &baseUrl)
{
    QUrl parsed(baseUrl.trimmed());
    if (!parsed.isValid() || parsed.scheme().isEmpty() || parsed.host().isEmpty()) {
        parsed = QUrl();
    }

    if (m_baseUrl == parsed) {
        return;
    }

    m_baseUrl = parsed;
    emit baseUrlChanged();
    emit configuredChanged();
}

QString InfluxHistoryClient::token() const
{
    return m_token;
}

void InfluxHistoryClient::setToken(const QString &token)
{
    const QString trimmed = token.trimmed();
    if (m_token == trimmed) {
        return;
    }

    m_token = trimmed;
    emit tokenChanged();
    emit configuredChanged();
}

QString InfluxHistoryClient::user() const
{
    return m_user;
}

void InfluxHistoryClient::setUser(const QString &user)
{
    const QString trimmed = user.trimmed();
    if (m_user == trimmed) {
        return;
    }

    m_user = trimmed;
    emit userChanged();
    emit configuredChanged();
}

QString InfluxHistoryClient::password() const
{
    return m_password;
}

void InfluxHistoryClient::setPassword(const QString &password)
{
    if (m_password == password) {
        return;
    }

    m_password = password;
    emit passwordChanged();
    emit configuredChanged();
}

QString InfluxHistoryClient::org() const
{
    return m_org;
}

void InfluxHistoryClient::setOrg(const QString &org)
{
    const QString trimmed = org.trimmed();
    if (m_org == trimmed) {
        return;
    }

    m_org = trimmed;
    emit orgChanged();
    emit configuredChanged();
}

QString InfluxHistoryClient::bucket() const
{
    return m_bucket;
}

void InfluxHistoryClient::setBucket(const QString &bucket)
{
    const QString trimmed = bucket.trimmed();
    if (m_bucket == trimmed) {
        return;
    }

    m_bucket = trimmed;
    emit bucketChanged();
    emit configuredChanged();
}

QString InfluxHistoryClient::database() const
{
    return m_database;
}

void InfluxHistoryClient::setDatabase(const QString &database)
{
    const QString trimmed = database.trimmed();
    if (m_database == trimmed) {
        return;
    }

    m_database = trimmed;
    emit databaseChanged();
    emit configuredChanged();
}

QString InfluxHistoryClient::retentionPolicy() const
{
    return m_retentionPolicy;
}

void InfluxHistoryClient::setRetentionPolicy(const QString &retentionPolicy)
{
    const QString trimmed = retentionPolicy.trimmed();
    if (m_retentionPolicy == trimmed) {
        return;
    }

    m_retentionPolicy = trimmed;
    emit retentionPolicyChanged();
}

bool InfluxHistoryClient::usesInfluxV2() const
{
    return !m_token.isEmpty();
}

QString InfluxHistoryClient::databaseName() const
{
    if (!m_database.isEmpty()) {
        return m_database;
    }
    return m_bucket;
}

bool InfluxHistoryClient::configured() const
{
    if (baseUrl().isEmpty()) {
        return false;
    }

    if (usesInfluxV2()) {
        return !m_org.isEmpty() && !m_bucket.isEmpty();
    }

    return !m_user.isEmpty() && !m_password.isEmpty() && !databaseName().isEmpty();
}

QString InfluxHistoryClient::escapeFluxString(const QString &value)
{
    return QString(value).replace(QLatin1String("\\"), QStringLiteral("\\\\")).replace(QLatin1Char('"'),
                                                                                      QStringLiteral("\\\""));
}

QString InfluxHistoryClient::escapeInfluxQlIdent(const QString &value)
{
    return QString(value).replace(QLatin1String("\\"), QStringLiteral("\\\\")).replace(QLatin1Char('"'),
                                                                                       QStringLiteral("\\\""));
}

QString InfluxHistoryClient::escapeInfluxQlString(const QString &value)
{
    return QString(value).replace(QLatin1Char('\''), QStringLiteral("\\'"));
}

QString InfluxHistoryClient::buildFluxQuery(const QString &itemName,
                                            const QString &measurement,
                                            int days,
                                            bool filterByItemTag) const
{
    const int safeDays = qMax(1, days);
    const QString range = QStringLiteral("-%1d").arg(safeDays);
    const QString measurementName = measurement.trimmed().isEmpty() ? itemName.trimmed() : measurement.trimmed();

    QString filter = QStringLiteral("  |> filter(fn: (r) => r._measurement == \"%1\" and r._field == \"value\")\n")
                         .arg(escapeFluxString(measurementName));
    if (filterByItemTag) {
        filter += QStringLiteral("  |> filter(fn: (r) => r.item == \"%1\")\n").arg(escapeFluxString(itemName.trimmed()));
    }

    return QStringLiteral("from(bucket: \"%1\")\n"
                          "  |> range(start: %2)\n"
                          "%3"
                          "  |> aggregateWindow(every: 1d, fn: mean, createEmpty: false)\n"
                          "  |> keep(columns: [\"_time\", \"_value\"])\n")
        .arg(escapeFluxString(m_bucket), range, filter);
}

QString InfluxHistoryClient::buildInfluxQlQuery(const QString &itemName,
                                                const QString &measurement,
                                                int days,
                                                bool filterByItemTag) const
{
    const int safeDays = qMax(1, days);
    const QString measurementName = measurement.trimmed().isEmpty() ? itemName.trimmed() : measurement.trimmed();
    const QString fromClause = QStringLiteral("FROM \"%1\"").arg(escapeInfluxQlIdent(measurementName));

    QString whereClause = QStringLiteral("time > now() - %1d").arg(safeDays);
    if (filterByItemTag) {
        whereClause = QStringLiteral("\"item\" = '%1' AND %2")
                          .arg(escapeInfluxQlString(itemName.trimmed()), whereClause);
    }

    return QStringLiteral("SELECT mean(\"value\") %1 WHERE %2 GROUP BY time(1d) fill(none)")
        .arg(fromClause, whereClause);
}

QVariantList InfluxHistoryClient::parseAnnotatedCsv(const QByteArray &body, QString *errorOut, bool timed)
{
    if (errorOut) {
        errorOut->clear();
    }

    const QString text = QString::fromUtf8(body).trimmed();
    if (text.isEmpty()) {
        return {};
    }

    if (text.startsWith(QLatin1Char('{')) || text.startsWith(QLatin1Char('['))) {
        const QJsonDocument doc = QJsonDocument::fromJson(body);
        if (doc.isObject()) {
            const QString message = doc.object().value(QStringLiteral("message")).toString();
            if (!message.isEmpty() && errorOut) {
                *errorOut = message;
            }
        }
        return {};
    }

    const QStringList lines = text.split(QLatin1Char('\n'), Qt::SkipEmptyParts);

    struct Point {
        qint64 epochMs = 0;
        double value = 0.0;
    };
    QVector<Point> points;

    int timeIndex = -1;
    int valueIndex = -1;
    for (int i = 0; i < lines.size(); ++i) {
        const QString line = lines.at(i).trimmed();
        if (line.isEmpty() || line.startsWith(QLatin1Char('#'))) {
            continue;
        }

        const QStringList cells = line.split(QLatin1Char(','));
        if (timeIndex < 0) {
            for (int c = 0; c < cells.size(); ++c) {
                const QString cell = cells.at(c).trimmed();
                if (cell == QStringLiteral("_time")) {
                    timeIndex = c;
                } else if (cell == QStringLiteral("_value")) {
                    valueIndex = c;
                }
            }
            continue;
        }

        if (cells.size() <= qMax(timeIndex, valueIndex)) {
            continue;
        }

        const QString timeText = cells.at(timeIndex).trimmed();
        const QString valueText = cells.at(valueIndex).trimmed();
        if (timeText.isEmpty() || valueText.isEmpty()) {
            continue;
        }

        QDateTime timestamp = QDateTime::fromString(timeText, Qt::ISODateWithMs);
        if (!timestamp.isValid()) {
            timestamp = QDateTime::fromString(timeText, Qt::ISODate);
        }
        if (!timestamp.isValid()) {
            continue;
        }

        bool ok = false;
        const double value = valueText.toDouble(&ok);
        if (!ok) {
            continue;
        }

        Point point;
        point.epochMs = timestamp.toMSecsSinceEpoch();
        point.value = value;
        points.append(point);
    }

    std::sort(points.begin(), points.end(), [](const Point &a, const Point &b) {
        return a.epochMs < b.epochMs;
    });

    QVariantList values;
    values.reserve(points.size());
    for (const Point &point : points) {
        values.append(timed ? QVariant(QVariantList{point.epochMs, point.value}) : QVariant(point.value));
    }
    return values;
}

bool InfluxHistoryClient::parseInfluxTimestamp(const QJsonValue &value, QDateTime *out)
{
    if (!out) {
        return false;
    }

    qint64 raw = 0;
    if (value.isString()) {
        const QString timeText = value.toString();
        QDateTime timestamp = QDateTime::fromString(timeText, Qt::ISODateWithMs);
        if (!timestamp.isValid()) {
            timestamp = QDateTime::fromString(timeText, Qt::ISODate);
        }
        if (!timestamp.isValid()) {
            timestamp = QDateTime::fromString(timeText, QStringLiteral("yyyy-MM-ddTHH:mm:ssZ"));
        }
        if (!timestamp.isValid()) {
            timestamp = QDateTime::fromString(timeText, QStringLiteral("yyyy-MM-ddTHH:mm:ss.zzzZ"));
        }
        if (timestamp.isValid()) {
            *out = timestamp.toUTC();
            return true;
        }

        bool ok = false;
        raw = timeText.toLongLong(&ok);
        if (!ok) {
            return false;
        }
    } else if (value.isDouble()) {
        raw = static_cast<qint64>(value.toDouble());
    } else {
        return false;
    }

    qint64 epochMs = raw;
    const qint64 absRaw = raw < 0 ? -raw : raw;
    if (absRaw >= 100000000000000000LL) {
        epochMs = raw / 1000000;
    } else if (absRaw < 10000000000LL) {
        epochMs = raw * 1000;
    }

#if QT_VERSION >= QT_VERSION_CHECK(6, 5, 0)
    *out = QDateTime::fromMSecsSinceEpoch(epochMs, QTimeZone::utc());
#else
    *out = QDateTime::fromMSecsSinceEpoch(epochMs, Qt::UTC);
#endif
    return out->isValid();
}

QVariantList InfluxHistoryClient::parseInfluxQlJson(const QByteArray &body, QString *errorOut, bool timed)
{
    if (errorOut) {
        errorOut->clear();
    }

    QJsonParseError parseError{};
    const QJsonDocument doc = QJsonDocument::fromJson(body, &parseError);
    if (parseError.error != QJsonParseError::NoError || !doc.isObject()) {
        if (errorOut) {
            *errorOut = parseError.error == QJsonParseError::NoError
                            ? QStringLiteral("invalid InfluxQL response")
                            : parseError.errorString();
        }
        return {};
    }

    const QJsonObject root = doc.object();
    const QString topLevelError = root.value(QStringLiteral("error")).toString();
    if (!topLevelError.isEmpty()) {
        if (errorOut) {
            *errorOut = topLevelError;
        }
        return {};
    }

    const QJsonArray results = root.value(QStringLiteral("results")).toArray();
    if (results.isEmpty()) {
        return {};
    }

    const QJsonObject first = results.at(0).toObject();
    const QString statementError = first.value(QStringLiteral("error")).toString();
    if (!statementError.isEmpty()) {
        if (errorOut) {
            *errorOut = statementError;
        }
        return {};
    }

    const QJsonArray series = first.value(QStringLiteral("series")).toArray();
    if (series.isEmpty()) {
        return {};
    }

    struct Point {
        qint64 epochMs = 0;
        double value = 0.0;
    };
    QVector<Point> points;

    for (const QJsonValue &seriesValue : series) {
        const QJsonObject seriesObj = seriesValue.toObject();
        const QJsonArray columns = seriesObj.value(QStringLiteral("columns")).toArray();
        const QJsonArray values = seriesObj.value(QStringLiteral("values")).toArray();
        if (columns.isEmpty() || values.isEmpty()) {
            continue;
        }

        int timeIndex = -1;
        int valueIndex = -1;
        for (int c = 0; c < columns.size(); ++c) {
            const QString column = columns.at(c).toString();
            if (column == QStringLiteral("time")) {
                timeIndex = c;
            } else if (column == QStringLiteral("mean") || column == QStringLiteral("value")
                       || column == QStringLiteral("median")) {
                valueIndex = c;
            }
        }
        if (timeIndex < 0) {
            timeIndex = 0;
        }
        if (valueIndex < 0) {
            for (int c = 0; c < columns.size(); ++c) {
                if (c != timeIndex) {
                    valueIndex = c;
                    break;
                }
            }
        }
        if (valueIndex < 0) {
            continue;
        }

        for (const QJsonValue &rowValue : values) {
            const QJsonArray row = rowValue.toArray();
            if (row.size() <= qMax(timeIndex, valueIndex) || row.at(valueIndex).isNull()) {
                continue;
            }

            QDateTime timestamp;
            if (!parseInfluxTimestamp(row.at(timeIndex), &timestamp)) {
                continue;
            }

            const QVariant valueVariant = row.at(valueIndex).toVariant();
            bool ok = false;
            double value = valueVariant.toDouble(&ok);
            if (!ok) {
                continue;
            }

            Point point;
            point.epochMs = timestamp.toMSecsSinceEpoch();
            point.value = value;
            points.append(point);
        }
    }

    if (points.isEmpty()) {
        return {};
    }

    std::sort(points.begin(), points.end(), [](const Point &a, const Point &b) {
        return a.epochMs < b.epochMs;
    });

    QVariantList out;
    out.reserve(points.size());
    for (const Point &point : points) {
        out.append(timed ? QVariant(QVariantList{point.epochMs, point.value}) : QVariant(point.value));
    }
    return out;
}

static QVariantList persistenceSeries(const QByteArray &body, bool counters)
{
    const auto rows = QJsonDocument::fromJson(body).object().value("data").toArray();
    struct Sample { double sum = 0; int count = 0; qint64 latest = -1; };
    QMap<qint64, Sample> bins;
    const qint64 interval = counters ? 900000 : 300000;
    for (const auto &row : rows) {
        const auto point = row.toObject();
        const qint64 time = point.value("time").toInteger();
        bool ok = false;
        const double value = point.value("state").toVariant().toDouble(&ok);
        if (!ok || !std::isfinite(value) || time <= 0)
            continue;
        auto &bin = bins[time - time % interval];
        if (!counters) {
            bin.sum += value;
            ++bin.count;
        } else if (time >= bin.latest) {
            bin = {value, 1, time};
        }
    }
    QVariantList result;
    for (auto it = bins.cbegin(); it != bins.cend(); ++it)
        result.append(QVariant(QVariantList{it.key(), it->sum / it->count}));
    return result;
}

void InfluxHistoryClient::cancelRequest(int id)
{
    // abort() can emit finished synchronously and modify the map.
    const auto replies = m_requests.values(id);
    m_requests.remove(id);
    for (auto *reply : replies)
        reply->abort();
}

void InfluxHistoryClient::cancelDailyMeans(const QString &item)
{
    if (auto *reply = m_inFlight.take(item.trimmed()))
        reply->abort();
}

int InfluxHistoryClient::fetchChart(const QStringList &items, int days, const QString &bucket,
                                    const QString &policy)
{
    const bool v1 = !usesInfluxV2();
    const QString database = bucket.isEmpty() ? (v1 ? databaseName() : m_bucket) : bucket;
    const bool fallback = baseUrl().isEmpty() || database.isEmpty()
                          || (v1 ? m_user.isEmpty() || m_password.isEmpty() : m_org.isEmpty());
    if (items.isEmpty() || (fallback && (!m_openHab || !m_openHab->enabled())))
        return 0;

    const bool counters = days > 1;
    const QString period = counters ? QStringLiteral("15m") : QStringLiteral("5m");
    const QString range = counters ? QString::number(qBound(2, days, 30) + 2) + "d" : QStringLiteral("24h");
    m_counterRequestId = m_counterRequestId == std::numeric_limits<int>::max() ? 1 : m_counterRequestId + 1;
    const int id = m_counterRequestId;
    struct Batch {
        qsizetype pending;
        QVariantMap data;
    };
    auto batch = std::make_shared<Batch>(Batch{items.size(), {}});
    for (const QString &item : items) {
        const QString fn = counters ? QStringLiteral("last") : QStringLiteral("mean");
        const QString query = v1
            ? QStringLiteral("SELECT %1(\"value\") AS \"value\" FROM \"%2\" WHERE time >= now() - %3 "
                             "AND time <= now() GROUP BY time(%4) fill(none)")
                  .arg(fn, escapeInfluxQlIdent(item), range, period)
            : QStringLiteral("from(bucket: \"%1\") |> range(start: -%2) "
                             "|> filter(fn: (r) => r._measurement == \"%3\" and r._field == \"value\") "
                             "|> aggregateWindow(every: %4, fn: %5, createEmpty: false, timeSrc: \"_start\") "
                             "|> keep(columns: [\"_time\", \"_value\"])")
                  .arg(escapeFluxString(database), range, escapeFluxString(item), period, fn);
        auto *reply = fallback ? m_openHab->requestHistory(item, counters ? qBound(2, days, 30) + 2 : 1)
                               : postQuery(item, query, v1, database, policy, 20000);
        m_requests.insert(id, reply);
        connect(reply, &QNetworkReply::finished, this, [this, batch, id, item, reply, v1, fallback, counters] {
            reply->deleteLater();
            if (!m_requests.remove(id, reply)) return;
            if (reply->error() == QNetworkReply::NoError) {
                QString error;
                const auto body = reply->readAll();
                batch->data.insert(item, fallback ? persistenceSeries(body, counters)
                                             : v1 ? parseInfluxQlJson(body, &error, true)
                                            : parseAnnotatedCsv(body, &error, true));
            }
            if (--batch->pending == 0)
                emit chartReady(id, batch->data);
        });
    }
    return id;
}

void InfluxHistoryClient::fetchDailyMeans(const QString &itemName,
                                          const QString &measurement,
                                          int days,
                                          bool filterByItemTag)
{
    const QString item = itemName.trimmed();
    if (item.isEmpty()) {
        emit dailyMeansReady(item, {}, QStringLiteral("empty item name"));
        return;
    }

    if (!configured()) {
        emit dailyMeansReady(item, {}, QStringLiteral("Influx not configured"));
        return;
    }

    if (m_inFlight.contains(item)) {
        return;
    }


    const bool influxV1 = !usesInfluxV2();
    const QString query = influxV1 ? buildInfluxQlQuery(item, measurement, days, filterByItemTag)
                                   : buildFluxQuery(item, measurement, days, filterByItemTag);
    QNetworkReply *reply = postQuery(item, query, influxV1, databaseName(), m_retentionPolicy);
    m_inFlight.insert(item, reply);
    connect(reply, &QNetworkReply::finished, this, [this, item, reply, influxV1]() {
        if (m_inFlight.value(item) != reply) {
            reply->deleteLater();
            return;
        }
        finishRequest(item, reply, influxV1);
    });
}

int InfluxHistoryClient::fetchDailyCounterDeltas(const QStringList &items,
                                                const QString &bucket,
                                                const QString &retentionPolicy,
                                                const QString &zeroBaselineItem)
{
    const bool influxV1 = !usesInfluxV2();
    const QString database = bucket.isEmpty() ? (influxV1 ? databaseName() : m_bucket) : bucket;
    const QString policy = retentionPolicy.isEmpty() ? m_retentionPolicy : retentionPolicy;
    const bool hasCredentials = influxV1 ? !m_user.isEmpty() && !m_password.isEmpty()
                                         : !m_org.isEmpty();
    if (items.isEmpty() || baseUrl().isEmpty() || database.isEmpty() || !hasCredentials) {
        return 0;
    }

    const QDateTime now = QDateTime::currentDateTime();
    const QString day = now.date().toString(Qt::ISODate);
    const QDateTime midnight = now.date().startOfDay().toUTC();
    const QString start = midnight.addDays(-2).toString(Qt::ISODate);
    // Both query languages use exclusive stops. Include a reading exactly at midnight.
    const QString baselineStop = midnight.toString(Qt::ISODate).chopped(1)
                                 + QStringLiteral(".000000001Z");
    const QString latestStop = now.toUTC().addMSecs(1).toString(Qt::ISODateWithMs);
    m_counterRequestId = m_counterRequestId == std::numeric_limits<int>::max() ? 1 : m_counterRequestId + 1;
    const int requestId = m_counterRequestId;

    struct Batch {
        qsizetype pending;
        QVariantMap deltas;
    };
    struct Readings {
        int pending = 2;
        double baseline = std::numeric_limits<double>::quiet_NaN();
        QVariantList values;
        bool valuesReceived = false;
    };
    const auto batch = std::make_shared<Batch>(Batch{items.size(), {}});
    for (const QString &item : items) {
        const auto readings = std::make_shared<Readings>();
        const bool resettable = item == zeroBaselineItem;
        for (const bool baseline : {true, false}) {
            const bool readToday = resettable && !baseline;
            const QString &stop = baseline ? baselineStop : latestStop;
            const QString &queryStart = readToday ? baselineStop : start;
            const QString field = readToday ? QStringLiteral("\"value\"") : QStringLiteral("LAST(\"value\") AS \"value\"");
            const QString query = influxV1
                ? QStringLiteral("SELECT %1 FROM \"%2\""
                                 " WHERE time >= '%3' AND time < '%4'")
                      .arg(field, escapeInfluxQlIdent(item), queryStart, stop)
                : QStringLiteral("from(bucket: \"%1\")\n"
                                 "  |> range(start: time(v: \"%2\"), stop: time(v: \"%3\"))\n"
                                 "  |> filter(fn: (r) => r._measurement == \"%4\" and r._field == \"value\")\n"
                                 "%5  |> keep(columns: [\"_time\", \"_value\"])\n")
                      .arg(escapeFluxString(database), queryStart, stop, escapeFluxString(item),
                           readToday ? QString() : QStringLiteral("  |> last()\n"));

            QNetworkReply *reply = postQuery(item, query, influxV1, database, policy, 15000);
            m_requests.insert(requestId, reply);
            connect(reply, &QNetworkReply::finished, this, [this, reply, influxV1, item, baseline, resettable,
                                                           readings, batch, requestId, day]() {
                reply->deleteLater();
                if (!m_requests.remove(requestId, reply)) return;
                if (reply->error() == QNetworkReply::NoError) {
                    const QByteArray body = reply->readAll();
                    QString error;
                    const QVariantList values = influxV1 ? parseInfluxQlJson(body, &error)
                                                         : parseAnnotatedCsv(body, &error);
                    if (error.isEmpty()) {
                        if (!baseline) {
                            readings->values = values;
                            readings->valuesReceived = true;
                        } else if (!values.isEmpty()) {
                            readings->baseline = values.last().toDouble();
                        }
                    }
                } else {
                    qCWarning(lcInflux, "Influx counter query for %s failed (HTTP %d, network error %d)",
                              qUtf8Printable(item),
                              reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt(),
                              int(reply->error()));
                }

                if (--readings->pending == 0) {
                    double delta = std::numeric_limits<double>::quiet_NaN();
                    const auto &values = readings->values;
                    if (resettable && readings->valuesReceived) {
                        double previous = readings->baseline;
                        if (!std::isfinite(previous) && !values.isEmpty() && values.first().toDouble() == 0.0) {
                            previous = 0.0;
                        }
                        if (std::isfinite(previous)) {
                            delta = 0.0;
                            for (const auto &value : values) {
                                const double current = value.toDouble();
                                if (!std::isfinite(current) || current < 0.0) {
                                    delta = std::numeric_limits<double>::quiet_NaN();
                                    break;
                                }
                                // After a reset, the new reading is energy accumulated from zero.
                                delta += current >= previous ? current - previous : current;
                                previous = current;
                            }
                        }
                    } else if (!values.isEmpty()) {
                        delta = values.last().toDouble() - readings->baseline;
                    }
                    if (std::isfinite(delta) && delta >= 0.0) {
                        batch->deltas.insert(item, delta);
                    }
                    if (--batch->pending == 0) {
                        emit dailyCounterDeltasReady(requestId, day, batch->deltas);
                    }
                }
            });
        }
    }
    return requestId;
}

QNetworkReply *InfluxHistoryClient::postQuery(const QString &item, const QString &query, bool influxV1,
                                            const QString &database, const QString &retentionPolicy,
                                            int timeoutMs)
{
    QUrl url(m_baseUrl);
    QNetworkRequest request;
    request.setTransferTimeout(timeoutMs);

    if (influxV1) {
        url.setPath(QStringLiteral("/query"));
        QUrlQuery urlParams;
        urlParams.addQueryItem(QStringLiteral("db"), database);
        if (!retentionPolicy.isEmpty()) {
            urlParams.addQueryItem(QStringLiteral("rp"), retentionPolicy);
        }
        urlParams.addQueryItem(QStringLiteral("u"), m_user);
        urlParams.addQueryItem(QStringLiteral("p"), m_password);
        url.setQuery(urlParams);

        QUrlQuery bodyParams;
        bodyParams.addQueryItem(QStringLiteral("q"), query);
        const QByteArray body = bodyParams.query(QUrl::FullyEncoded).toUtf8();

        request.setUrl(url);
        request.setHeader(QNetworkRequest::ContentTypeHeader,
                          QStringLiteral("application/x-www-form-urlencoded"));

        QUrl logUrl(url);
        QUrlQuery logQuery(logUrl.query());
        logQuery.removeQueryItem(QStringLiteral("p"));
        logUrl.setQuery(logQuery);
        qCDebug(lcInflux).noquote()
            << "Influx POST" << logUrl.toString()
            << "| item:" << item
            << "| db:" << database
            << "| rp:" << (retentionPolicy.isEmpty() ? QStringLiteral("default") : retentionPolicy)
            << "| query:" << query;
        return m_network.post(request, body);
    }

    url.setPath(QStringLiteral("/api/v2/query"));
    QUrlQuery params;
    params.addQueryItem(QStringLiteral("org"), m_org);
    url.setQuery(params);
    request.setUrl(url);
    request.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/vnd.flux"));
    request.setRawHeader("Authorization", QByteArray("Token ") + m_token.toUtf8());
    request.setRawHeader("Accept", "application/csv");
    qCDebug(lcInflux, "POST %s (item=%s)", qUtf8Printable(url.toString()), qUtf8Printable(item));
    return m_network.post(request, query.toUtf8());
}

void InfluxHistoryClient::finishRequest(const QString &itemName, QNetworkReply *reply, bool influxV1)
{
    reply->deleteLater();
    m_inFlight.remove(itemName);

    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const QByteArray body = reply->readAll();

    if (reply->error() != QNetworkReply::NoError) {
        const QString detail = body.isEmpty() ? reply->errorString() : QString::fromUtf8(body).trimmed();
        qCWarning(lcInflux,
                  "Influx query for %s failed: %s (HTTP %d)",
                  qUtf8Printable(itemName),
                  qUtf8Printable(detail),
                  status);
        emit dailyMeansReady(itemName, {}, detail);
        return;
    }

    QString parseError;
    const QVariantList values =
        influxV1 ? parseInfluxQlJson(body, &parseError) : parseAnnotatedCsv(body, &parseError);
    if (!parseError.isEmpty()) {
        emit dailyMeansReady(itemName, {}, parseError);
        return;
    }

    if (values.isEmpty()) {
        const QString snippet = QString::fromUtf8(body.left(320)).trimmed();
        const bool hasSeriesValues = body.contains("\"values\"");
        qCWarning(lcInflux,
                  "Influx query for %s returned no daily points (HTTP %d, hasValues=%s). Response: %s",
                  qUtf8Printable(itemName),
                  status,
                  hasSeriesValues ? "yes" : "no",
                  qUtf8Printable(snippet));
        if (hasSeriesValues && parseError.isEmpty()) {
            emit dailyMeansReady(itemName,
                                 {},
                                 QStringLiteral("failed to parse InfluxQL response"));
            return;
        }
    } else {
        qCDebug(lcInflux, "Influx daily means for %s: %d points", qUtf8Printable(itemName), values.size());
    }
    emit dailyMeansReady(itemName, values, {});
}
