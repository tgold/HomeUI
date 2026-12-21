import QtQuick
import QtQuick.Layouts
import "Format.js" as Fmt

Rectangle {
    id: root

    property string title: "Room"
    property string subtitle: ""
    property string temperature: "--.- \u00B0C"
    property string humidity: "-- %"
    property bool lightOn: false
    property bool shutterClosed: false
    property string shutterPosition: "-- %"
    property var openhab: null
    property string temperatureItem: ""
    property string humidityItem: ""
    property string lightItem: ""
    property string hueItem: ""
    property string shutterItem: ""
    property bool active: true
    property int stateRevision: active && openhab ? openhab.stateRevision : -1
    readonly property string effectiveTemperature: Fmt.temperature(itemState(temperatureItem, temperature))
    readonly property string effectiveHumidity: Fmt.humidity(itemState(humidityItem, humidity))
    readonly property string effectiveLightState: itemState(lightItem, lightOn ? "ON" : "OFF")
    readonly property bool effectiveLightOn: isOnState(effectiveLightState)
    readonly property string effectiveHueState: itemState(hueItem, effectiveLightOn ? "100%" : "0%")
    readonly property string effectiveShutterState: itemState(shutterItem, shutterClosed ? "DOWN" : "UP")
    readonly property bool effectiveShutterClosed: isClosedState(effectiveShutterState)

    function itemState(itemName, fallback) {
        stateRevision
        if (openhab && itemName.length > 0) {
            return openhab.itemState(itemName, fallback)
        }
        return fallback
    }

    function isOnState(state) {
        var normalized = String(state).trim().toUpperCase()
        if (normalized === "ON" || normalized === "OPEN" || normalized === "DOWN") {
            return true
        }
        var number = Number(normalized.split(" ")[0])
        return !isNaN(number) && number > 0
    }

    function isClosedState(state) {
        var normalized = String(state).trim().toUpperCase()
        if (normalized === "DOWN" || normalized === "CLOSED") {
            return true
        }
        var number = Number(normalized.split(" ")[0])
        return !isNaN(number) && number > 50
    }

    function sendToggle(itemName, onCommand, offCommand, currentState) {
        if (!openhab || itemName.length === 0) {
            return
        }
        openhab.sendCommand(itemName, isOnState(currentState) ? offCommand : onCommand)
    }

    function sendShutterToggle() {
        if (!openhab || shutterItem.length === 0) {
            return
        }
        openhab.sendCommand(shutterItem, effectiveShutterClosed ? "UP" : "DOWN")
    }

    implicitWidth: 292
    implicitHeight: 250
    radius: dashboardConfig.lcars ? 0 : 18
    color: dashboardConfig.lcars ? "#000000" : "#0f1726"
    border.color: dashboardConfig.lcars ? "#000000" : "#26364d"
    border.width: dashboardConfig.lcars ? 0 : 1

    LcarsElbow {
        id: lcarsElbow
        seed: root.title
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: lcarsElbow.leftMargin
        anchors.rightMargin: lcarsElbow.rightMargin
        anchors.topMargin: lcarsElbow.topMargin
        anchors.bottomMargin: lcarsElbow.bottomMargin
        spacing: Fmt.panelSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            PanelHeader {
                Layout.fillWidth: true
                title: root.title
                subtitle: root.subtitle
                detail: root.effectiveTemperature
            }
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 2
            columnSpacing: Fmt.gridSpacing
            rowSpacing: Fmt.gridSpacing

            ControlTile {
                label: "Licht"
                value: root.effectiveLightOn ? "ON" : "OFF"
                secondary: "main"
                iconText: "L"
                active: root.effectiveLightOn
                interactive: root.lightItem.length > 0
                onClicked: root.sendToggle(root.lightItem, "ON", "OFF", root.effectiveLightState)
                Layout.fillWidth: true
            }

            ControlTile {
                label: "Hue"
                value: root.effectiveHueState
                secondary: "scene"
                iconText: "H"
                active: root.isOnState(root.effectiveHueState)
                interactive: root.hueItem.length > 0
                onClicked: root.sendToggle(root.hueItem, "100", "0", root.effectiveHueState)
                accentColor: "#fbbf24"
                Layout.fillWidth: true
            }

            ControlTile {
                label: "Rollo"
                value: root.effectiveShutterClosed ? "DOWN" : "UP"
                secondary: root.itemState(root.shutterItem, root.shutterPosition)
                iconText: "R"
                active: root.effectiveShutterClosed
                interactive: root.shutterItem.length > 0
                onClicked: root.sendShutterToggle()
                accentColor: "#38bdf8"
                Layout.fillWidth: true
            }

            ControlTile {
                label: "Klima"
                value: root.effectiveHumidity
                secondary: "humidity"
                iconText: "C"
                active: false
                accentColor: "#22c55e"
                Layout.fillWidth: true
            }
        }
    }
}
