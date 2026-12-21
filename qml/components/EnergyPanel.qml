import QtQuick
import QtQuick.Layouts
import "Format.js" as Fmt

Rectangle {
    id: root

    property string title: "Energie"
    property var openhab: null
    property string pvItem: ""
    property string gridItem: ""
    property string consumptionItem: ""
    property string batteryItem: ""
    property string pvDayItem: ""
    property string consumptionDayItem: ""
    property var meterHistory: null
    property bool active: false
    property int stateRevision: active && openhab ? openhab.stateRevision : -1

    readonly property var influx: typeof influxHistoryClient !== "undefined" ? influxHistoryClient : null
    readonly property var meters: meterHistory && meterHistory.meters ? meterHistory.meters : []
    readonly property string productionCounter: meterHistory && meterHistory.production ? meterHistory.production : ""
    readonly property bool useMeterHistory: meters.length > 0 || productionCounter.length > 0
    readonly property real dailyProduction: Number(counterDeltas[productionCounter])
    readonly property real dailyConsumption: dailyMeterTotal(false) + dailyProduction - dailyMeterTotal(true)
    property int counterRequestId: 0
    property string counterDay: ""
    property var counterDeltas: ({})
    property double lastCounterRequestAt: 0

    LoggingCategory {
        id: energyLog
        name: "homeui.energy"
    }

    function cancelCounters() {
        if (!counterRequestId || !influx) return
        influx.cancelRequest(counterRequestId)
        counterRequestId = 0
        lastCounterRequestAt = 0
    }
    onActiveChanged: if (!active) cancelCounters()
    Component.onDestruction: cancelCounters()

    function refreshMeterHistory() {
        if (!active || !useMeterHistory || !influx) return
        var day = Qt.formatDate(new Date(), "yyyy-MM-dd")
        if (day !== counterDay) {
            counterDay = day
            counterDeltas = ({})
            lastCounterRequestAt = 0
        }
        var now = Date.now()
        if (counterRequestId !== 0 || now - lastCounterRequestAt < meterRefreshTimer.interval) {
            return
        }

        var items = productionCounter.length > 0 ? [productionCounter] : []
        for (var meter of meters) {
            for (var item of [meter.importHt, meter.importNt, meter["export"]]) {
                if (typeof item === "string" && item.length > 0 && items.indexOf(item) < 0) {
                    items.push(item)
                }
            }
        }
        counterRequestId = influx.fetchDailyCounterDeltas(items, meterHistory.bucket || "",
                                                         meterHistory.retentionPolicy || "", productionCounter)
        lastCounterRequestAt = now
    }

    function dailyMeterTotal(isExport) {
        if (meters.length === 0) {
            return NaN
        }
        var highest = 0
        for (var meter of meters) {
            var delta = isExport ? counterDeltas[meter["export"]]
                                 : counterDeltas[meter.importHt] + counterDeltas[meter.importNt]
            if (!Number.isFinite(delta)) {
                return NaN
            }
            highest = Math.max(highest, delta)
        }
        return highest
    }

    function formatDailyEnergy(value) {
        return Number.isFinite(value) ? Fmt.energy(value + " kWh") : "—"
    }

    onMeterHistoryChanged: {
        cancelCounters()
        counterDeltas = ({})
        lastCounterRequestAt = 0
        if (meterRefreshTimer && meterRefreshTimer.running) {
            meterRefreshTimer.restart()
        }
    }

    Timer {
        id: meterRefreshTimer
        interval: 5 * 60 * 1000
        repeat: true
        triggeredOnStart: true
        running: root.active && root.useMeterHistory && root.influx !== null
        onTriggered: root.refreshMeterHistory()
    }

    Connections {
        target: root.influx

        function onDailyCounterDeltasReady(requestId, day, deltas) {
            if (requestId !== root.counterRequestId) {
                return
            }
            root.counterRequestId = 0
            root.counterDay = Qt.formatDate(new Date(), "yyyy-MM-dd")
            root.counterDeltas = day === root.counterDay ? deltas : ({})
            console.debug(energyLog, "Daily energy", root.counterDay,
                          "production:", root.dailyProduction, "consumption:", root.dailyConsumption,
                          "meters returned:", Object.keys(root.counterDeltas).join(", "))
        }
    }

    function itemState(itemName, fallback) {
        stateRevision
        if (openhab && itemName.length > 0) {
            return openhab.itemState(itemName, fallback)
        }
        return fallback
    }

    implicitWidth: 292
    implicitHeight: contentLayout.implicitHeight
                     + contentLayout.anchors.topMargin
                     + contentLayout.anchors.bottomMargin
    radius: dashboardConfig.lcars ? 0 : 18
    color: dashboardConfig.lcars ? "#000000" : "#0f1726"
    border.color: dashboardConfig.lcars ? "#000000" : "#26364d"
    border.width: dashboardConfig.lcars ? 0 : 1

    LcarsElbow {
        id: lcarsElbow
        seed: root.title
    }

    ColumnLayout {
        id: contentLayout
        anchors.fill: parent
        anchors.leftMargin: lcarsElbow.leftMargin
        anchors.rightMargin: lcarsElbow.rightMargin
        anchors.topMargin: lcarsElbow.topMargin
        anchors.bottomMargin: lcarsElbow.bottomMargin
        spacing: Fmt.panelSpacing

        RowLayout {
            Layout.fillWidth: true

            PanelHeader {
                Layout.fillWidth: true
                title: root.title
            }

            Rectangle {
                Layout.preferredWidth: 64
                Layout.preferredHeight: 28
                radius: dashboardConfig.lcars ? height / 2 : 9
                color: dashboardConfig.lcars ? "#99CC99" : "#172235"
                border.color: "#334155"
                border.width: dashboardConfig.lcars ? 0 : 1

                Text {
                    anchors.centerIn: parent
                    text: "LIVE"
                    color: dashboardConfig.lcars ? "#000000" : "#22c55e"
                    font.pixelSize: 11
                    font.bold: true
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: Fmt.gridSpacing
            rowSpacing: Fmt.gridSpacing

            MetricRow {
                label: "PV Erzeugung"
                value: Fmt.power(root.itemState(root.pvItem, "2313.5 W"))
                detail: "live"
                Layout.fillWidth: true
            }

            MetricRow {
                label: "Netz"
                value: Fmt.power(root.itemState(root.gridItem, "-1833.2 W"))
                detail: "live"
                Layout.fillWidth: true
            }

            MetricRow {
                label: "Verbrauch"
                value: Fmt.power(root.itemState(root.consumptionItem, "469.9 W"))
                detail: "live"
                Layout.fillWidth: true
            }

            MetricRow {
                label: "Batterie"
                value: Fmt.fraction(root.itemState(root.batteryItem, "100.0 %"))
                detail: "live"
                Layout.fillWidth: true
            }

            MetricRow {
                visible: root.useMeterHistory || root.pvDayItem.length > 0
                label: root.productionCounter.length > 0 ? "Produktion heute"
                       : root.useMeterHistory ? "Einspeisung heute" : "PV heute"
                value: root.useMeterHistory ? root.formatDailyEnergy(root.productionCounter.length > 0
                                                                     ? root.dailyProduction : root.dailyMeterTotal(true))
                                            : Fmt.energy(root.itemState(root.pvDayItem, "12.3 kWh"))
                detail: "today"
                Layout.fillWidth: true
            }

            MetricRow {
                visible: root.useMeterHistory || root.consumptionDayItem.length > 0
                label: root.useMeterHistory && root.productionCounter.length === 0 ? "Netzbezug heute" : "Verbrauch heute"
                value: root.useMeterHistory ? root.formatDailyEnergy(root.productionCounter.length > 0
                                                                     ? root.dailyConsumption : root.dailyMeterTotal(false))
                                            : Fmt.energy(root.itemState(root.consumptionDayItem, "18.4 kWh"))
                detail: "today"
                Layout.fillWidth: true
            }
        }
    }
}
