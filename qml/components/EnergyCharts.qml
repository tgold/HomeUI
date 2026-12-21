import QtQuick
import "EnergySeries.js" as Series

Rectangle {
    id: root
    implicitHeight: 260
    color: "#111e31"
    radius: 14
    property bool active: false
    property var history
    property var client: typeof influxHistoryClient !== "undefined" ? influxHistoryClient : null
    property int view: 0
    property int pending: 0
    property double now: 0
    property var curves: []
    property string message: ""
    readonly property var labels: [
        ["PV", "Haus", "WP", "Auto", "Akku"],
        ["Prognose", "PV gemessen"], ["Ladeleistung", "Ladestand"],
        ["PV", "Verbrauch", "Bezug", "Export"], ["Eigenverbrauch", "Autarkie"]
    ][view]
    readonly property var colors: ["#fbbf24", "#38bdf8", "#fb7185", "#4ade80", "#c4b5fd"]
    readonly property int days: view === 3 ? 7 : view === 4 ? 30 : 1
    readonly property bool dual: view === 0 || view === 2
    readonly property string unit: view === 3 ? "kWh" : view === 4 ? "%" : "kW"

    function cancelPending() {
        if (pending && client) client.cancelRequest(pending)
        pending = 0
    }
    onActiveChanged: if (!active) cancelPending()
    Component.onDestruction: cancelPending()

    function refresh() {
        if (!active || !history) return
        cancelPending()
        pending = client ? client.fetchChart(Series.inputs(view, history), days,
                                             history.bucket, history.retentionPolicy) : 0
        message = !pending ? "InfluxDB nicht konfiguriert" : curves.length ? "" : "Lade Verlauf ..."
    }
    function select(index) {
        view = index
        curves = []
        refresh()
        plot.requestPaint()
    }
    Connections {
        target: root.client
        function onChartReady(requestId, data) {
            if (!root.active || requestId !== root.pending) return
            root.pending = 0
            root.now = Date.now()
            root.curves = Series.calculate(root.view, root.history, data, root.now)
            root.message = root.curves.some(s => s.length) ? "" : "Keine Messdaten verf\u00fcgbar"
            plot.requestPaint()
        }
    }
    Timer {
        running: root.active
        triggeredOnStart: true
        repeat: true
        interval: 300000
        onTriggered: root.refresh()
    }
    Row {
        x: 10
        y: 8
        spacing: 4
        Repeater {
            model: ["Energie 24 h", "PV heute", "Auto 24 h", "Bilanz 7 T", "Autarkie 30 T"]
            Rectangle {
                required property int index
                required property string modelData
                width: (root.width - 36) / 5
                height: 36
                radius: 8
                color: root.view === index ? "#155e75" : "#1d3148"
                Text {
                    anchors.centerIn: parent
                    text: parent.modelData
                    color: "#f1f5f9"
                    font.pixelSize: 14
                    font.bold: root.view === parent.index
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.select(parent.index)
                }
            }
        }
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 51
        spacing: 16
        Repeater {
            model: root.labels
            Text {
                required property int index
                required property string modelData
                color: root.colors[index]
                font.pixelSize: 13
                text: {
                    var s = root.curves[index]
                    var percent = root.view === 4 || (root.dual && index === root.labels.length - 1)
                    var last = s && s.length ? s[s.length - 1] : null
                    if (!last || (root.days > 1 && last[0] !== root.days - 1))
                        return modelData + " \u2014"
                    return modelData + " " + last[1].toFixed(percent ? 0 : 2)
                            + (percent ? "%" : " " + root.unit)
                }
            }
        }
    }
    Canvas {
        id: plot
        anchors.fill: parent
        anchors.margins: 8
        anchors.topMargin: 76
        onPaint: {
            var c = getContext("2d")
            c.clearRect(0, 0, width, height)
            if (!root.curves.length || root.message) return
            var left = 64, w = width - left - 48, h = height - 33
            if (w <= 0 || h <= 0) return
            var daily = root.days > 1, bars = root.view === 3
            var start = root.view === 1 ? Series.midnight(root.now, 0) : root.now - 86400000
            var span = Math.max(1, root.now - start)
            var top = root.view === 4 ? 100 : 1
            var last = root.curves.length - 1
            for (var k = 0; k <= last; k++) {
                if (root.dual && k === last) continue
                for (var point of root.curves[k]) top = Math.max(top, Math.ceil(point[1]))
            }
            c.font = "12px sans-serif"
            c.fillStyle = "#b5c7dc"
            c.strokeStyle = "#30445e"
            c.lineWidth = 1
            for (var i = 0; i <= 4; i++) {
                var y = 9 + h * (1 - i / 4)
                c.beginPath()
                c.moveTo(left, y)
                c.lineTo(left + w, y)
                c.stroke()
                c.textAlign = "right"
                c.fillText(Number((top * i / 4).toFixed(2)) + " " + root.unit, left - 6, y + 4)
                c.textAlign = "left"
                if (root.dual) c.fillText(i * 25 + "%", left + w + 6, y + 4)
            }
            c.textAlign = "center"
            for (var j = 0; j <= 6; j++) {
                var day = Math.round(j * (root.days - 1) / 6)
                var t = daily ? Series.midnight(root.now, day - root.days + 1) : start + span * j / 6
                var x = left + w * (daily ? (day + 0.5) / root.days : j / 6)
                c.fillText(Qt.formatDateTime(new Date(t), daily ? "dd.MM" : "HH:mm"), x, height - 3)
            }
            for (var n = 0; n <= last; n++) {
                c.strokeStyle = root.colors[n]
                c.fillStyle = root.colors[n]
                c.lineWidth = 2
                var scale = root.dual && n === last ? 100 : top
                var prev = -Infinity
                c.beginPath()
                for (var p of root.curves[n]) {
                    var px = left + w * (daily ? (p[0] + 0.5) / root.days : (p[0] - start) / span)
                    var py = 9 + h * (1 - p[1] / scale)
                    if (bars) {
                        var bw = w / 35
                        c.fillRect(px + (n - 2) * bw, py, bw - 1, 9 + h - py)
                    } else {
                        if (p[0] - prev > (daily ? 1 : 900000)) c.moveTo(px, py)
                        else c.lineTo(px, py)
                        if (daily || !isFinite(prev)) c.fillRect(px - 2, py - 2, 4, 4)
                        prev = p[0]
                    }
                }
                c.stroke()
            }
        }
        Text {
            anchors.centerIn: parent
            text: root.message
            color: "#cbd5e1"
        }
    }
}
