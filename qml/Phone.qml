import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "components"
import "components/Format.js" as Fmt

ApplicationWindow {
    id: root
    width: 390
    height: 844
    visible: true
    title: "HomeUI"
    color: "#0b121e"
    font.family: Qt.platform.os === "windows" ? "Segoe UI" : Qt.application.font.family
    property int tab: 0
    property int floorIndex: 0
    property var room: null
    readonly property var client: phone.client
    readonly property var pages: dashboardConfig.pages
    readonly property var energy: pages[2].panels[0].items
    readonly property var titles: ["Zuhause", "Räume", "Energie", "Kamera", "Einstellungen"]
    readonly property color mint: "#6de5c4"
    readonly property color muted: "#a1b3c9"
    readonly property color card: "#162233"
    readonly property var favorites: [pages[0].panels[0], pages[0].panels[1],
                                      pages[0].panels[3], pages[0].panels[2]]
    function reading(item) {
        const revision = client.stateRevision
        if (!client.connected || !item) return ""
        const raw = client.itemState(item, "")
        return raw === "NULL" || raw === "UNDEF" ? "" : raw
    }
    function metric(item, kind) {
        const raw = reading(item)
        if (!raw) return "—"
        if (kind === "temperature") return Fmt.temperature(raw)
        if (kind === "battery") return Fmt.format(raw, { decimals: 0, unit: "%" })
        return Fmt.power(raw, /kW/i.test(raw) ? 2 : 0)
    }
    function openRoom(panel) {
        tab = 1
        room = panel
        scroll.contentY = 0
    }
    onTabChanged: {
        room = null
        scroll.contentY = 0
        Qt.inputMethod.hide()
    }
    component Caption: Text {
        font.family: root.font.family
        color: "#f4f7fc"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }
    component Action: Button {
        id: action
        property bool selected: false
        implicitHeight: 46
        background: Rectangle {
            radius: 14
            color: action.down ? "#416077" : action.selected ? root.mint : "#203147"
        }
        contentItem: Caption {
            text: action.text
            color: action.selected ? "#09231e" : "#eef5ff"
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: 14
        }
    }
    component Glyph: Canvas {
        property int symbol: 0
        property color ink: root.muted
        onInkChanged: requestPaint()
        onSymbolChanged: requestPaint()
        implicitWidth: 24
        implicitHeight: 24
        onPaint: {
            const c = getContext("2d")
            c.reset()
            c.scale(width/24, height/24)
            c.strokeStyle = ink
            c.lineWidth = 1.8
            c.lineJoin = "round"
            c.lineCap = "round"
            function line(a) {
                c.beginPath()
                c.moveTo(a[0],a[1])
                for (let i=2;i<a.length;i+=2) c.lineTo(a[i],a[i+1])
                c.stroke()
            }
            function circle(r) {
                c.beginPath()
                c.arc(12,12,r,0,Math.PI*2)
                c.stroke()
            }
            switch(symbol) {
            case 0: line([3,10,12,3,21,10,21,21,15,21,15,14,9,14,9,21,3,21,3,10]); break
            case 1:
                for (let x of [3,14]) for (let y of [3,14]) c.strokeRect(x,y,7,7)
                break
            case 2: line([14,2,4,14,11,14,10,22,20,10,13,10,14,2]); break
            case 3: c.strokeRect(2,7,20,13); circle(3.5); line([7,7,9,4,15,4,17,7]); break
            case 4:
                circle(7); circle(2.5)
                for(let i=0;i<8;i++) {
                    c.translate(12,12); c.rotate(Math.PI/4); c.translate(-12,-12)
                    line([12,2,12,5])
                }
                break
            case 5:
                c.beginPath(); c.arc(12,10,7,Math.PI*0.25,Math.PI*2.75); c.stroke()
                line([7,15,9,18,15,18,17,15]); line([10,21,14,21])
                break
            }
        }
    }
    component Field: TextField {
        Layout.fillWidth: true
        implicitHeight: 50
        color: "white"
        leftPadding: 14
        placeholderTextColor: "#899db4"
        font.pixelSize: 15
        inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText
        background: Rectangle {
            radius: 12
            color: root.card
            border.color: parent.activeFocus ? root.mint : "#2b3c51"
        }
    }
    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 20
            Caption {
                Layout.fillWidth: true
                text: root.titles[root.tab]
                font.pixelSize: root.width < 360 ? 23 : 28
                font.bold: true
            }
            Rectangle {
                implicitWidth: connection.width + 26
                implicitHeight: 32
                radius: 16
                color: "#192839"
                Row {
                    id: connection
                    anchors.centerIn: parent
                    spacing: 7
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 7; height: 7; radius: 4
                        color: root.client.eventStreamConnected ? root.mint : "#ffc276"
                    }
                    Caption {
                        text: root.client.eventStreamConnected ? "Live" : root.client.connected ? "REST" : "Offline"
                        font.pixelSize: 12
                    }
                }
                TapHandler { onTapped: root.tab = 4 }
            }
        }
        Flickable {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: body.height + 28
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: body
                x: 18
                width: parent.width - 36
                spacing: 16

                Rectangle {
                    visible: root.tab === 0 || root.tab === 2
                    width: parent.width
                    height: 184
                    radius: 24
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "#14414a" }
                        GradientStop { position: 1; color: "#20636a" }
                    }
                    Canvas {
                        anchors.fill: parent
                        onWidthChanged: requestPaint()
                        onPaint: {
                            const c = getContext("2d")
                            c.reset()
                            const x = width - 63
                            for (let r of [56,43,30,19]) {
                                c.fillStyle = r === 19 ? "#ffe39b" : "#20ffe39b"
                                c.beginPath(); c.arc(x,64,r,0,Math.PI*2); c.fill()
                            }
                            for (let j=0;j<3;j++) {
                                c.strokeStyle = ["#4c9798","#62bcb3","#7bddc3"][j]
                                c.lineWidth = 1.6
                                c.beginPath()
                                c.moveTo(width-158,150+j*8)
                                c.bezierCurveTo(width-108,146,width-80,80+j*25,width-14,125+j*10)
                                c.stroke()
                            }
                        }
                    }
                    Column {
                        x: 20; y: 20; spacing: 4
                        Caption { text: "Solarleistung"; color: "#b1e6dd"; font.pixelSize: 15 }
                        Caption {
                            text: root.metric(root.energy.pv,"power")
                            width: body.width - 128
                            font.pixelSize: 34
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 20
                        }
                    }
                    Column {
                        x: 20; y: 114; spacing: 3
                        Caption { text: "Hausverbrauch"; color: "#b1e6dd"; font.pixelSize: 13 }
                        Caption { text: root.metric(root.energy.consumption,"power"); font.pixelSize: 20 }
                    }
                    TapHandler { onTapped: root.tab = 2 }
                }
                Caption { visible: root.tab === 0; text: "Favoriten"; font.pixelSize: 20 }
                Grid {
                    visible: root.tab === 0
                    width: parent.width
                    columns: 2
                    spacing: 12
                    Repeater {
                        model: root.favorites
                        Rectangle {
                            id: favorite
                            required property var modelData
                            readonly property string lightState: root.reading(modelData.light)
                            readonly property bool lit: lightState === "ON"
                            width: (body.width-12)/2
                            height: 136
                            radius: 20
                            color: lit ? "#374035" : root.card
                            TapHandler { onTapped: root.openRoom(favorite.modelData) }
                            Glyph {
                                x: 15; y: 17; symbol: 5
                                ink: favorite.lit ? "#ffd386" : root.muted
                            }
                            Switch {
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 6
                                width: 60; height: 46
                                enabled: ["ON","OFF"].includes(favorite.lightState)
                                checked: favorite.lit
                                Accessible.name: favorite.modelData.title + " Licht"
                                indicator: Rectangle {
                                    anchors.centerIn: parent
                                    width: 44; height: 26; radius: 13
                                    color: favorite.lit ? root.mint : "#34465d"
                                    Rectangle {
                                        y: 3; x: favorite.lit ? 21 : 3
                                        width: 20; height: 20; radius: 10
                                        color: parent.parent.enabled ? "white" : "#8698af"
                                    }
                                }
                                onClicked: root.client.sendCommand(favorite.modelData.light, favorite.lit ? "OFF" : "ON")
                            }
                            Column {
                                x: 15; y: 73; spacing: 5
                                Caption { text: favorite.modelData.title; font.pixelSize: 16 }
                                Caption {
                                    text: favorite.lit ? "Licht an" : favorite.lightState === "OFF" ? "Licht aus" : "Kein Status"
                                    color: root.muted; font.pixelSize: 13
                                }
                            }
                        }
                    }
                }
                Action {
                    visible: root.tab === 0
                    width: parent.width
                    text: root.client.connected ? "Alle Räume" : "openHAB verbinden"
                    selected: true
                    onClicked: root.tab = root.client.connected ? 1 : 4
                }
                Row {
                    width: parent.width
                    visible: root.tab === 1 && !root.room
                    spacing: 8
                    Repeater {
                        model: 2
                        Action {
                            width: (body.width-8)/2
                            text: root.pages[index].title
                            selected: root.floorIndex === index
                            onClicked: root.floorIndex = index
                        }
                    }
                }
                Repeater {
                    model: root.tab === 1 && !root.room ? root.pages[root.floorIndex].panels : []
                    Rectangle {
                        width: body.width
                        height: 62
                        radius: 16
                        color: root.card
                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 16
                            Caption { Layout.fillWidth: true; text: modelData.title }
                            Caption {
                                color: root.muted
                                horizontalAlignment: Text.AlignRight
                                text: {
                                    const control = modelData.controls[0]
                                    if (!control || control.format !== "temperature") return ""
                                    const target = Fmt.roomSetpoint(control, root.reading)
                                    return root.metric(control.item, "temperature") + (target ? "\n" + target : "")
                                }
                            }
                            Caption { text: "›"; color: root.mint; font.pixelSize: 22 }
                        }
                        TapHandler { onTapped: root.openRoom(modelData) }
                    }
                }
                Action {
                    visible: root.room !== null
                    width: parent.width
                    text: "‹   Alle Räume"
                    onClicked: { root.room = null; scroll.contentY = 0 }
                }
                Caption {
                    visible: root.room !== null && !root.client.connected
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: "Offline · Die angezeigten Werte sind Platzhalter."
                    color: root.muted
                    font.pixelSize: 14
                }
                Loader {
                    width: parent.width
                    active: root.room !== null
                    sourceComponent: ControlsPanel {
                        title: root.room ? root.room.title : ""
                        controls: root.room ? root.room.controls : []
                        tilesPerRow: 1
                        openhab: root.client
                        enabled: root.client.connected
                        opacity: enabled ? 1 : 0.6
                    }
                }
                Repeater {
                    model: root.tab === 2 ? ["grid","battery"] : []
                    Rectangle {
                        width: body.width
                        height: 82; radius: 18; color: root.card
                        RowLayout {
                            anchors.fill: parent; anchors.margins: 18
                            Caption { Layout.fillWidth: true; text: index ? "Batteriestand" : "Netzleistung" }
                            Caption { text: root.metric(root.energy[modelData],modelData); color: root.mint; font.pixelSize: 21 }
                        }
                    }
                }
                CameraTile {
                    visible: root.tab === 3 && phone.camera !== ""
                    width: parent.width
                    height: width * 0.75 + 60
                    title: "Türklingel"
                    streamUrl: phone.camera
                    active: visible && Qt.application.state === Qt.ApplicationActive
                }
                Caption {
                    visible: root.tab === 3 && !phone.camera
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: "Für die Liveansicht fehlt noch die MJPEG-Adresse der Kamera."
                    color: root.muted
                }
                Action {
                    visible: root.tab === 3 || (root.tab === 2 && !root.client.connected)
                    width: parent.width
                    text: root.tab === 3 ? "Kamera einrichten" : "openHAB verbinden"
                    onClicked: root.tab = 4
                }
                ColumnLayout {
                    visible: root.tab === 4
                    width: parent.width
                    spacing: 12
                    Caption { text: "openHAB" }
                    Field {
                        id: server
                        text: phone.server
                        placeholderText: "https://openhab.local"
                    }
                    Field {
                        id: token
                        echoMode: TextInput.Password
                        inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText
                        placeholderText: "API-Token (optional)"
                    }
                    Caption {
                        Layout.fillWidth: true
                        text: "Das Token gilt nur für diese Sitzung. Verwende HTTPS für vertrauliche Daten."
                        font.pixelSize: 13; color: root.muted; wrapMode: Text.Wrap
                    }
                    Caption { text: "Türkamera"; Layout.topMargin: 12 }
                    Field {
                        id: camera
                        text: phone.camera
                        placeholderText: "https://kamera.local/stream.mjpeg"
                    }
                    Caption {
                        Layout.fillWidth: true
                        text: "Adressen werden auf diesem Gerät gespeichert. Für den Offline-Modus beide Adressen leeren."
                        font.pixelSize: 13; color: root.muted; wrapMode: Text.Wrap
                    }
                    Action {
                        Layout.fillWidth: true
                        Layout.topMargin: 10
                        text: "Speichern"
                        selected: true
                        onClicked: {
                            Qt.inputMethod.hide()
                            const ok = phone.save(server.text,camera.text,token.text)
                            result.text = ok ? "Gespeichert" : "HTTP(S)-Adresse ohne Zugangsdaten, Abfrage oder Fragment eingeben."
                            if (ok) token.clear()
                        }
                    }
                    Caption { id: result; Layout.fillWidth: true; wrapMode: Text.Wrap; color: root.mint }
                    Caption {
                        Layout.fillWidth: true; wrapMode: Text.Wrap; font.pixelSize: 14
                        text: root.client.enabled ? root.client.lastError || root.client.statusText : "Offline"
                        color: root.muted
                    }
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 76
            color: "#111d2d"
            Row {
                anchors.fill: parent
                Repeater {
                    model: ["Home","Räume","Energie","Kamera","Setup"]
                    AbstractButton {
                        id: nav
                        width: parent.width/5
                        height: parent.height
                        text: modelData
                        onClicked: {
                            root.tab = index
                            root.room = null
                            scroll.contentY = 0
                        }
                        Column {
                            anchors.centerIn: parent
                            spacing: 5
                            Glyph {
                                anchors.horizontalCenter: parent.horizontalCenter
                                symbol: index
                                ink: root.tab === index ? root.mint : root.muted
                            }
                            Caption {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: nav.text
                                font.pixelSize: 12
                                color: root.tab === index ? root.mint : root.muted
                            }
                        }
                    }
                }
            }
        }
    }
}
