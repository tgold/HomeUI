import QtQuick
import QtQuick.Layouts
import "Format.js" as Fmt

Rectangle {
    id: root

    property string label: ""
    property var values: []
    property color accentColor: "#38bdf8"
    property bool loading: false
    property string error: ""
    property string format: ""
    property string unit: ""
    property int decimals: -1

    readonly property bool hasValues: values && values.length > 0
    readonly property real minValue: {
        if (!hasValues) {
            return 0
        }
        var min = Number(values[0])
        for (var i = 1; i < values.length; ++i) {
            var v = Number(values[i])
            if (!isNaN(v) && v < min) {
                min = v
            }
        }
        return isNaN(min) ? 0 : min
    }
    readonly property real maxValue: {
        if (!hasValues) {
            return 0
        }
        var max = Number(values[0])
        for (var i = 1; i < values.length; ++i) {
            var v = Number(values[i])
            if (!isNaN(v) && v > max) {
                max = v
            }
        }
        return isNaN(max) ? 0 : max
    }

    function formatValue(value) {
        var opts = {}
        if (root.format.length > 0) {
            opts.format = root.format
        }
        if (root.unit.length > 0) {
            opts.unit = root.unit
        }
        if (root.decimals >= 0) {
            opts.decimals = root.decimals
        }
        return Fmt.apply(String(value), opts)
    }

    readonly property string minLabel: root.hasValues ? root.formatValue(root.minValue) : "—"
    readonly property string maxLabel: root.hasValues ? root.formatValue(root.maxValue) : "—"

    implicitWidth: 168
    implicitHeight: 72
    radius: 8
    color: "#172235"
    border.color: "#304158"
    border.width: 1
    clip: true

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 8
        spacing: 6

        Text {
            text: root.label
            color: (dashboardConfig.lcars ? "#CC9966" : "#94a3b8")
            font.pixelSize: 10
            font.bold: true
            elide: Text.ElideRight
            Layout.fillWidth: true
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 28

            Canvas {
                id: chart
                anchors.fill: parent

                onPaint: {
                    var ctx = getContext("2d")
                    ctx.reset()
                    ctx.clearRect(0, 0, width, height)

                    ctx.strokeStyle = "#334155"
                    ctx.lineWidth = 1
                    ctx.beginPath()
                    ctx.moveTo(0, height - 1)
                    ctx.lineTo(width, height - 1)
                    ctx.stroke()

                    if (root.loading) {
                        return
                    }

                    if (!root.hasValues) {
                        return
                    }

                    var min = root.minValue
                    var span = root.maxValue - min
                    var n = root.values.length
                    var strokeColor = root.error.length > 0 ? "#64748b" : root.accentColor
                    if (n === 1) {
                        ctx.beginPath()
                        ctx.arc(width / 2, height / 2, 2, 0, 2 * Math.PI)
                        ctx.fillStyle = strokeColor
                        ctx.fill()
                        return
                    }

                    var stepX = width / (n - 1)
                    ctx.beginPath()
                    for (var i = 0; i < n; ++i) {
                        var val = Number(root.values[i])
                        if (isNaN(val)) {
                            val = min
                        }
                        var x = i * stepX
                        var y = span < 1e-6 ? height / 2
                                            : height - 2 - ((val - min) / span) * (height - 4)
                        if (i === 0) {
                            ctx.moveTo(x, y)
                        } else {
                            ctx.lineTo(x, y)
                        }
                    }
                    ctx.strokeStyle = strokeColor
                    ctx.lineWidth = 2
                    ctx.stroke()
                }
            }

            Text {
                anchors.centerIn: parent
                visible: root.loading
                text: "…"
                color: "#64748b"
                font.pixelSize: 11
            }

            Text {
                anchors.centerIn: parent
                visible: !root.loading && !root.hasValues
                text: root.error.length > 0 ? "—" : ""
                color: "#64748b"
                font.pixelSize: 11
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            visible: !root.loading && root.hasValues

            Text {
                text: "min " + root.minLabel
                color: "#64748b"
                font.pixelSize: 9
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            Text {
                text: "max " + root.maxLabel
                color: root.accentColor
                font.pixelSize: 9
                font.bold: true
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideLeft
                Layout.fillWidth: true
            }
        }

        Text {
            Layout.fillWidth: true
            visible: !root.loading && !root.hasValues && root.error.length > 0
            text: root.error
            color: "#f87171"
            font.pixelSize: 9
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
    }

    onValuesChanged: chart.requestPaint()
    onLoadingChanged: chart.requestPaint()
    onErrorChanged: chart.requestPaint()
    onAccentColorChanged: chart.requestPaint()
    onWidthChanged: chart.requestPaint()
    onHeightChanged: chart.requestPaint()
}
