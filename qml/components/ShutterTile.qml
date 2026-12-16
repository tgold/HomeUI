import QtQuick
import QtQuick.Layouts
import "Format.js" as Fmt

Rectangle {
    id: root

    property var control: ({})
    property var panel: null
    property string rawValue: ""
    property string sceneValue: ""

    readonly property var sceneOptions: Fmt.asArray(control.options)
    readonly property bool hasSceneButtons: sceneOptions.length > 0 && !!(control.sceneItem || control.commandItem)

    readonly property real currentPosition: {
        if (control.positionItem) {
            var feedback = panel ? String(panel.valueForItem(control.positionItem, "")).trim() : ""
            var percent = Number(feedback)
            return feedback.length && percent >= 0 && percent <= 100 ? percent : -1
        }
        var raw = String(rawValue).trim().toUpperCase()
        switch (raw) {
        case "UP":
        case "OPEN":
        case "FULLUP":
            return 0
        case "ON":
            return control && control.invertSwitch === true ? 100 : 0
        case "OFF":
            return control && control.invertSwitch === true ? 0 : 100
        case "HALFDOWN":
        case "HALFUP":
            return 50
        case "DOWN":
        case "CLOSED":
        case "FULLDOWN":
            return 100
        case "FULLSTOP":
        case "STOP":
            return -1
        }
        var match = raw.match(/^-?\d+(?:\.\d+)?/)
        if (!match) {
            return -1
        }
        var n = Number(match[0])
        return isNaN(n) ? -1 : n
    }
    readonly property color accent: control.accentColor || "#38bdf8"
    readonly property bool hasBinding: !!(control.item || control.commandItem || control.mqttTopic || control.commandTopic)
    readonly property string upCommand: control.upCommand || "UP"
    readonly property string stopCommand: control.stopCommand || "STOP"
    readonly property string downCommand: control.downCommand || "DOWN"
    readonly property bool stopVisible: control.hideStop !== true
    readonly property string sceneState: String(sceneValue).trim()
    readonly property int buttonHeight: Fmt.actionButtonHeight

    function positionLabel() {
        var pos = currentPosition
        if (pos < 0) {
            if (control.positionItem) return "--"
            var raw = String(rawValue).trim()
            return raw.length > 0 ? raw : "--"
        }
        if (pos <= 0) {
            return "offen"
        }
        if (pos >= 100) {
            return "zu"
        }
        return Math.round(pos) + " %"
    }

    function sceneControl() {
        return {
            item: control.sceneItem || control.commandItem || "",
            mqttTopic: control.sceneMqttTopic || control.commandTopic || "",
            commandTopic: control.commandTopic || ""
        }
    }

    function _isSceneActive(opt) {
        if (!opt) {
            return false
        }
        var value = opt.value !== undefined ? String(opt.value) : ""
        if (control.positionItem) {
            switch (value.toUpperCase()) {
            case "FULLUP": return currentPosition === 0
            case "FULLDOWN": return currentPosition === 100
            case "HALFUP":
            case "HALFDOWN": return Math.round(currentPosition) === 50
            default: return false
            }
        }
        return value.length > 0 && value.toUpperCase() === sceneState.toUpperCase()
    }

    implicitWidth: 160
    implicitHeight: contentLayout.implicitHeight + 2 * Fmt.tileMargin
    radius: (dashboardConfig.lcars ? 18 : 12)
    color: dashboardConfig.lcars ? "#000000" : "#172235"
    border.color: dashboardConfig.lcars ? "#FF9966" : "#304158"
    border.width: (dashboardConfig.lcars ? 0 : 1)
    clip: true

    ColumnLayout {
        id: contentLayout
        anchors.fill: parent
        anchors.margins: Fmt.tileMargin
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: root.control.label || "Rollo"
                color: (dashboardConfig.lcars ? "#FFCC99" : "#cbd5e1")
                font.pixelSize: 11
                font.bold: true
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            Text {
                text: root.positionLabel()
                color: (dashboardConfig.lcars ? "#CC9966" : "#94a3b8")
                font.pixelSize: 10
                Layout.alignment: Qt.AlignVCenter
            }
        }

        Rectangle {
            visible: !!root.control.positionItem
            Layout.fillWidth: true
            Layout.preferredHeight: 4
            radius: 2
            color: "#304158"
            Rectangle {
                height: parent.height
                width: parent.width * Math.max(0, root.currentPosition) / 100
                radius: 2
                color: dashboardConfig.lcars ? "#FFCC66" : root.accent
            }
        }

        RowLayout {
            visible: root.hasBinding
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: root.stopVisible
                       ? [
                           { icon: "\u25B2", cmd: root.upCommand },
                           { icon: "\u25A0", cmd: root.stopCommand },
                           { icon: "\u25BC", cmd: root.downCommand }
                         ]
                       : [
                           { icon: "\u25B2", cmd: root.upCommand },
                           { icon: "\u25BC", cmd: root.downCommand }
                         ]

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.buttonHeight
                    radius: dashboardConfig.lcars ? height / 2 : 8
                    color: dashboardConfig.lcars
                           ? (movePress.pressed ? "#FFCC66" : "#99CCFF")
                           : (movePress.pressed ? root.accent : "#1f2d44")
                    border.color: dashboardConfig.lcars ? "#99CCFF" : "#304158"
                    border.width: dashboardConfig.lcars ? 0 : 1

                    Text {
                        anchors.centerIn: parent
                        text: modelData.icon
                        color: dashboardConfig.lcars ? "#000000"
                               : (movePress.pressed ? "#111827" : "#e2e8f0")
                        font.pixelSize: 14
                        font.bold: true
                    }

                    MouseArea {
                        id: movePress
                        anchors.fill: parent
                        enabled: root.hasBinding
                        onClicked: {
                            if (root.panel) {
                                root.panel.dispatchCommand(root.control, modelData.cmd)
                            }
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: root.hasSceneButtons
            spacing: 4

            Repeater {
                model: root.sceneOptions

                Rectangle {
                    readonly property var opt: modelData
                    readonly property bool sceneActive: root._isSceneActive(modelData)

                    Layout.fillWidth: true
                    Layout.preferredHeight: root.buttonHeight
                    radius: dashboardConfig.lcars ? height / 2 : 6
                    color: dashboardConfig.lcars
                           ? (scenePress.pressed ? "#FFCC66"
                              : (index % 3 === 1 ? "#CC99CC"
                                 : (index % 3 === 2 ? "#FFCC99" : "#99CCFF")))
                           : (scenePress.pressed ? root.accent : "#0f1726")
                    border.color: dashboardConfig.lcars ? "#99CCFF" : "#304158"
                    border.width: dashboardConfig.lcars ? 0 : 1

                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 6
                        text: parent.opt && parent.opt.label !== undefined
                              ? parent.opt.label
                              : (parent.opt ? parent.opt.value : "")
                        color: dashboardConfig.lcars ? "#000000"
                               : (scenePress.pressed ? "#111827" : "#cbd5e1")
                        font.underline: parent.sceneActive
                        font.pixelSize: 10
                        font.bold: true
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        id: scenePress
                        anchors.fill: parent
                        enabled: root.hasSceneButtons && root.panel
                        onClicked: {
                            if (root.panel && parent.opt && parent.opt.value !== undefined) {
                                root.panel.dispatchCommand(root.sceneControl(),
                                                           String(parent.opt.value))
                            }
                        }
                    }
                }
            }
        }
    }
}
