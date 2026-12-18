import QtQuick
import QtQuick.Layouts
import "Format.js" as Fmt

Rectangle {
    id: root

    property string title: "Controls"
    property var controls: []
    property var openhab: null
    property var mqtt: null
    property bool active: true
    property int stateRevision: active && openhab ? openhab.stateRevision : -1
    property int messageRevision: active && mqtt && mqtt.messageRevision !== undefined ? mqtt.messageRevision : 0

    // Number of tiles to render per row. 0 means auto: as many as fit at
    // ~140px per tile inside the panel width.
    property int tilesPerRow: 0
    property int minTileWidth: 140

    // A room temperature sitting next to real controls is drawn as header text.
    // Panels that are only temperature readings keep every value as a tile.
    function isTemperatureValueControl(control) {
        if (!control) {
            return false
        }
        var kind = String(control.kind || control.widget || "switch").toLowerCase()
        var format = String(control.format || "").toLowerCase()
        return kind === "value" && format === "temperature"
    }

    function findHeaderTemperatureIndex(list) {
        if (!list) {
            return -1
        }
        var firstTemp = -1
        var hasOther = false
        for (var i = 0; i < list.length; ++i) {
            if (isTemperatureValueControl(list[i])) {
                if (firstTemp < 0) {
                    firstTemp = i
                }
            } else {
                hasOther = true
            }
        }
        return hasOther ? firstTemp : -1
    }

    readonly property int headerTemperatureIndex: findHeaderTemperatureIndex(controls)

    readonly property var tileControls: {
        var list = controls || []
        var skip = headerTemperatureIndex
        var out = []
        for (var i = 0; i < list.length; ++i) {
            if (i !== skip) {
                out.push(list[i])
            }
        }
        return out
    }

    readonly property string headerTemperatureText: {
        var list = controls
        var index = headerTemperatureIndex
        if (!list || index < 0 || index >= list.length) {
            return ""
        }
        var control = list[index]
        return Fmt.apply(controlValue(control), {
            format: control.format,
            unit: control.unit,
            decimals: control.decimals,
            scale: control.scale,
            valueMap: control.valueMap
        })
    }

    readonly property int effectiveColumns: {
        var count = tileControls ? tileControls.length : 0
        if (count === 0) {
            return 1
        }
        if (tilesPerRow > 0) {
            return Math.min(tilesPerRow, count)
        }
        var spacing = controlsGrid.columnSpacing
        var available = controlsGrid.width
        if (available <= 0) {
            return Math.min(count, 4)
        }
        var fit = Math.floor((available + spacing) / (minTileWidth + spacing))
        return Math.max(1, Math.min(fit, count))
    }

    function itemState(itemName, fallback) {
        stateRevision
        if (openhab && itemName && itemName.length > 0) {
            return openhab.itemState(itemName, fallback)
        }
        return fallback
    }

    function topicValue(topic, fallback) {
        messageRevision
        if (mqtt && mqtt.messageFor && topic && topic.length > 0) {
            return mqtt.messageFor(topic, fallback)
        }
        return fallback
    }

    function controlValue(control) {
        var fallback = control.value || ""
        if (control.mqttTopic && control.mqttTopic.length > 0) {
            return topicValue(control.mqttTopic, fallback)
        }
        return itemState(control.item || "", fallback)
    }

    function valueForItem(itemName, fallback) {
        if (!itemName || itemName.length === 0) {
            return fallback || ""
        }
        return itemState(itemName, fallback || "")
    }

    function controlSecondary(control) {
        if (control.currentItem && control.currentItem.length > 0) {
            return itemState(control.currentItem, control.secondary || "")
        }
        return control.secondary || ""
    }

    function isOnState(state) {
        var normalized = String(state).trim().toUpperCase()
        if (normalized === "ON" || normalized === "OPEN" || normalized === "DOWN" || normalized === "LOCKED" || normalized === "HOME") {
            return true
        }
        var number = Number(normalized.split(" ")[0])
        return !isNaN(number) && number > 0
    }

    // Maps common textual status values to semantic colors so value-like tiles
    // can still communicate health (e.g. CONNECTED vs DISCONNECTED).
    function statusAccentColor(control, state) {
        var normalized = String(state || "").trim().toUpperCase()
        if (normalized.length === 0) {
            return ""
        }

        // Optional per-control override map:
        // statusColors: { "CONNECTED": "#22c55e", "DISCONNECTED": "#ef4444" }
        if (control && control.statusColors) {
            for (var key in control.statusColors) {
                if (!control.statusColors.hasOwnProperty(key)) {
                    continue
                }
                if (String(key).trim().toUpperCase() === normalized) {
                    return String(control.statusColors[key])
                }
            }
        }

        switch (normalized) {
        case "CONNECTED":
        case "ONLINE":
        case "OK":
        case "READY":
        case "RUNNING":
            return "#22c55e"
        case "DISCONNECTED":
        case "OFFLINE":
        case "ERROR":
        case "FAILED":
        case "DOWN":
            return "#ef4444"
        case "WARNING":
        case "WARN":
        case "DEGRADED":
            return "#f59e0b"
        default:
            return ""
        }
    }

    // Generic dispatch used by every tile kind. Sends an arbitrary command
    // either to MQTT (preferred when mqttTopic is set) or to OpenHAB.
    //
    // Items can opt to display state from one OpenHAB item while sending
    // commands to a different one by setting `commandItem`. This is useful
    // for shutters where the visible Switch item only accepts ON/OFF but a
    // sibling `*_Scene` String item accepts the real movement commands.
    function dispatchCommand(control, command) {
        if (!control || command === undefined || command === null) {
            return
        }
        var payload = String(command)
        var commandTopic = control.commandTopic && control.commandTopic.length > 0
                ? control.commandTopic
                : control.mqttTopic
        if (commandTopic && commandTopic.length > 0) {
            if (!mqtt || !mqtt.publish) {
                return
            }
            var qos = control.mqttQos !== undefined ? control.mqttQos : 0
            var retain = control.mqttRetain === true
            mqtt.publish(commandTopic, payload, qos, retain)
            return
        }
        var target = control.commandItem && control.commandItem.length > 0
                ? control.commandItem
                : control.item
        if (!openhab || !target || target.length === 0) {
            return
        }
        openhab.sendCommand(target, payload)
    }

    // Toggle helper used by the default switch tile. Honours `command` for
    // single-shot pushes (e.g. doorbell triggers).
    function toggleSwitch(control) {
        if (!control) {
            return
        }
        if (control.command) {
            dispatchCommand(control, control.command)
            return
        }
        if (control.mqttTopic && control.mqttTopic.length > 0
                && control.mqttPayload !== undefined && control.mqttPayload !== null) {
            dispatchCommand(control, control.mqttPayload)
            return
        }
        var currentState = controlValue(control)
        var on = control.onCommand
                || control.mqttOnPayload
                || "ON"
        var off = control.offCommand
                || control.mqttOffPayload
                || "OFF"
        dispatchCommand(control, isOnState(currentState) ? off : on)
    }

    function controlKind(control) {
        if (!control) {
            return "switch"
        }
        var kind = (control.kind || control.widget || "switch").toLowerCase()
        switch (kind) {
        case "switch":
        case "dimmer":
        case "color":
        case "shutter":
        case "thermostat":
        case "scene":
        case "progress":
        case "gauge":
        case "selector":
        case "dropdown":
        case "value":
            return kind === "gauge" ? "progress" : kind
        case "tunablewhite":
        case "whitelight":
            return "tunablewhite"
        default:
            return "switch"
        }
    }

    implicitWidth: 292
    implicitHeight: contentColumn.implicitHeight
                     + contentColumn.anchors.topMargin
                     + contentColumn.anchors.bottomMargin
    radius: dashboardConfig.lcars ? 0 : 18
    color: dashboardConfig.lcars ? "#000000" : "#0f1726"
    border.color: dashboardConfig.lcars ? "#000000" : "#26364d"
    border.width: dashboardConfig.lcars ? 0 : 1

    LcarsElbow {
        id: lcarsElbow
        seed: root.title
    }

    ColumnLayout {
        id: contentColumn
        anchors.fill: parent
        anchors.leftMargin: lcarsElbow.leftMargin
        anchors.rightMargin: lcarsElbow.rightMargin
        anchors.topMargin: lcarsElbow.topMargin
        anchors.bottomMargin: lcarsElbow.bottomMargin
        spacing: Fmt.panelSpacing

        PanelHeader {
            Layout.fillWidth: true
            title: root.title
            detail: root.headerTemperatureText
            detailNote: Fmt.roomSetpoint(root.controls[root.headerTemperatureIndex], root.valueForItem)
        }

        GridLayout {
            id: controlsGrid
            Layout.fillWidth: true
            columnSpacing: Fmt.gridSpacing
            rowSpacing: Fmt.gridSpacing
            columns: root.effectiveColumns

            Repeater {
                model: root.tileControls

                Loader {
                    id: tileLoader
                    readonly property var control: modelData
                    readonly property string kind: root.controlKind(modelData)
                    readonly property string rawValue: root.controlValue(modelData)
                    readonly property string currentValue: root.controlSecondary(modelData)
                    readonly property string powerValue: modelData.powerItem
                            ? root.valueForItem(modelData.powerItem, "")
                            : ""
                    readonly property string temperatureValue: modelData.temperatureItem
                            ? root.valueForItem(modelData.temperatureItem, "")
                            : ""
                    readonly property string sceneValue: modelData.sceneItem
                            ? root.valueForItem(modelData.sceneItem, "")
                            : ""
                    readonly property string footerValue: modelData.footerItem
                            ? root.valueForItem(modelData.footerItem, "")
                            : ""

                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: status === Loader.Ready && item
                            ? item.implicitHeight
                            : 0
                    Layout.minimumHeight: Layout.preferredHeight

                    sourceComponent: {
                        switch (kind) {
                        case "dimmer":
                            return dimmerComponent
                        case "tunablewhite":
                            return tunableWhiteComponent
                        case "color":
                            return colorComponent
                        case "shutter":
                            return shutterComponent
                        case "thermostat":
                            return thermostatComponent
                        case "scene":
                            return sceneComponent
                        case "progress":
                            return progressComponent
                        case "selector":
                            return selectorComponent
                        case "dropdown":
                            return dropdownComponent
                        case "value":
                            return valueComponent
                        default:
                            return switchComponent
                        }
                    }
                }
            }
        }
    }

    Component {
        id: switchComponent

        SwitchTile {
            control: parent.control
            panel: root
            rawValue: parent.rawValue
            secondary: parent.currentValue
        }
    }

    Component {
        id: dimmerComponent

        DimmerTile {
            control: parent.control
            panel: root
            rawValue: parent.rawValue
            powerValue: parent.powerValue
        }
    }

    Component {
        id: tunableWhiteComponent

        TunableWhiteTile {
            control: parent.control
            panel: root
            rawValue: parent.rawValue
            temperatureValue: parent.temperatureValue
            powerValue: parent.powerValue
        }
    }

    Component {
        id: colorComponent

        ColorTile {
            control: parent.control
            panel: root
            rawValue: parent.rawValue
            powerValue: parent.powerValue
        }
    }

    Component {
        id: shutterComponent

        ShutterTile {
            control: parent.control
            panel: root
            rawValue: parent.rawValue
            sceneValue: parent.sceneValue
        }
    }

    Component {
        id: thermostatComponent

        ThermostatTile {
            control: parent.control
            panel: root
            rawValue: parent.rawValue
            currentValue: parent.currentValue
        }
    }

    Component {
        id: sceneComponent

        SceneTile {
            control: parent.control
            panel: root
            rawValue: parent.rawValue
        }
    }

    Component {
        id: progressComponent

        ProgressTile {
            control: parent.control
            panel: root
            rawValue: parent.rawValue
            footerRawValue: parent.footerValue
        }
    }

    Component {
        id: selectorComponent

        SelectorTile {
            control: parent.control
            panel: root
            rawValue: parent.rawValue
        }
    }

    Component {
        id: dropdownComponent

        DropdownTile {
            control: parent.control
            panel: root
            rawValue: parent.rawValue
        }
    }

    // Read-only value tile - same look as switch but never wired up.
    Component {
        id: valueComponent

        ControlTile {
            readonly property var control: parent.control
            readonly property string rawValue: parent.rawValue
            readonly property string statusAccent: root.statusAccentColor(control, rawValue)
            label: control.label || "Wert"
            value: Fmt.apply(rawValue, {
                format: control.format,
                unit: control.unit,
                decimals: control.decimals,
                scale: control.scale,
                valueMap: control.valueMap
            })
            secondary: parent.currentValue || Fmt.roomSetpoint(control, root.valueForItem)
            iconText: control.iconText || ""
            active: statusAccent.length > 0
            interactive: false
            accentColor: statusAccent.length > 0 ? statusAccent : (control.accentColor || "#94a3b8")
        }
    }
}
