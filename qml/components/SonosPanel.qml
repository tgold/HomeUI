import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Format.js" as Fmt

Rectangle {
    id: root

    property string title: "Sonos"
    property string accentColor: "#f59e0b"
    property int columnSpan: 1

    // Item bindings - all optional.
    // - controllerItem: Player item, accepts PLAY/PAUSE/NEXT/PREVIOUS
    // - volumeItem:     Dimmer item (0..100)
    // - muteItem:       Switch item (ON/OFF)
    // - trackItem:      String item, fallback display when no title/artist
    // - titleItem:      String item with the current title
    // - artistItem:     String item with the current artist
    // - albumItem:      String item with the current album
    // - stationItem:    String item with the radio station name
    // - albumArtItem:   String item containing the album-art URL
    // - stateItem:      String item that reports PLAY/PAUSE/STOP for icon hint
    // - favoriteItem:   String item that triggers favourite playback
    property var items: ({})

    // Favourites: array of { label, command } objects. When pressed the
    // command (a station / favourite name) is sent to `items.favorite`.
    property var favorites: []

    property var openhab: null
    property var sonosClient: null
    property string host: ""
    property int stateRevision: active && openhab ? openhab.stateRevision : -1
    property int directRevision: 0
    property int favoritesRevision: 0
    readonly property bool usingDirectSonos: sonosClient && host.trim().length > 0
    // Wide panels (full-width footer or multi-column span): metadata left,
    // transport/volume right, favorites on a full-width row underneath.
    readonly property bool compactLayout: root.columnSpan >= 2 || width >= 560
    readonly property var effectiveFavorites: {
        favoritesRevision
        if (usingDirectSonos && sonosClient) {
            sonosClient.favoritesRevision(host)
            return sonosClient.zoneFavorites(host)
        }
        return favorites || []
    }
    readonly property bool showFavorites: root.effectiveFavorites.length > 0
    readonly property bool showFavoriteButtons: showFavorites
            && (usingDirectSonos || root._item("favorite").length > 0)
    readonly property int artSize: compactLayout ? 72 : 96
    readonly property int favoriteColumns: compactLayout
            ? Math.min(6, Math.max(3, root.effectiveFavorites.length))
            : 3

    function _item(role) {
        if (!items || !items[role]) {
            return ""
        }
        return items[role]
    }

    function directStateValue(role, fallback) {
        directRevision
        if (!usingDirectSonos || !sonosClient) {
            return fallback
        }
        var state = sonosClient.zoneState(host)
        if (state && state[role] !== undefined && state[role] !== null && String(state[role]).length > 0) {
            return state[role]
        }
        return fallback
    }

    function itemState(name, fallback) {
        stateRevision
        if (openhab && name && name.length > 0) {
            return openhab.itemState(name, fallback)
        }
        return fallback
    }

    function sendCommand(name, command) {
        if (!openhab || !name || name.length === 0 || command === undefined || command === null) {
            return
        }
        openhab.sendCommand(name, String(command))
    }

    function isGenericSourceLabel(text) {
        var value = String(text || "").trim().toLowerCase()
        if (value.length === 0) {
            return false
        }
        return value === "spotify"
            || value === "amazon music"
            || value === "apple music"
            || value === "youtube music"
            || value === "tunein"
            || value === "pandora"
            || value === "deezer"
            || value === "soundcloud"
            || value === "qobuz"
            || value === "tidal"
            || value === "radio"
            || value === "line-in"
            || value === "audio line-in"
            || value === "tv"
    }

    function resolvedTitleText() {
        if (root.titleText.length > 0 && !root.isGenericSourceLabel(root.titleText)) {
            return root.titleText
        }
        if (root.trackText.length > 0 && !root.isGenericSourceLabel(root.trackText)) {
            return root.trackText
        }
        return ""
    }

    function resolvedArtistText() {
        if (root.artistText.length > 0 && !root.isGenericSourceLabel(root.artistText)) {
            return root.artistText
        }
        return ""
    }

    function sameText(left, right) {
        return String(left || "").trim().toLowerCase() === String(right || "").trim().toLowerCase()
    }

    function resolvedStationText() {
        var station = String(root.stationText || "").trim()
        if (station.length === 0 || root.isGenericSourceLabel(station)) {
            return ""
        }
        return station
    }

    function songTitleText() {
        var title = root.resolvedTitleText()
        var station = root.resolvedStationText()
        if (title.length === 0 || (station.length > 0 && root.sameText(title, station))) {
            return ""
        }
        return title
    }

    function nowPlayingHeadline() {
        var station = root.resolvedStationText()
        if (station.length > 0) {
            return station
        }
        var title = root.resolvedTitleText()
        var artist = root.resolvedArtistText()
        if (title.length > 0 && artist.length > 0) {
            return artist + " – " + title
        }
        if (title.length > 0) {
            return title
        }
        if (artist.length > 0) {
            return artist
        }
        return "—"
    }

    function nowPlayingSongTitle() {
        if (root.resolvedStationText().length === 0) {
            return ""
        }
        return root.songTitleText()
    }

    function nowPlayingSongArtist() {
        if (root.resolvedStationText().length === 0) {
            return ""
        }
        var artist = root.resolvedArtistText()
        if (artist.length === 0 || root.sameText(artist, root.songTitleText())) {
            return ""
        }
        return artist
    }

    function nowPlayingAlbumLine() {
        var album = String(root.albumText || "").trim()
        if (album.length === 0 || root.isGenericSourceLabel(album)) {
            return ""
        }
        if (root.sameText(album, root.nowPlayingHeadline())
                || root.sameText(album, root.resolvedStationText())
                || root.sameText(album, root.nowPlayingSongTitle())
                || root.sameText(album, root.nowPlayingSongArtist())) {
            return ""
        }
        return album
    }

    function sendTransport(command) {
        if (usingDirectSonos && sonosClient) {
            sonosClient.sendTransport(host, String(command))
            return
        }
        root.sendCommand(root.controllerItem, command)
    }

    function setMuteState(muted) {
        if (usingDirectSonos && sonosClient) {
            sonosClient.setMuted(host, muted)
            return
        }
        root.sendCommand(root.muteItem, muted ? "ON" : "OFF")
    }

    function setVolumeValue(value) {
        if (usingDirectSonos && sonosClient) {
            sonosClient.setVolume(host, Math.round(value))
            return
        }
        root.sendCommand(root.volumeItem, Math.round(value))
    }

    function playFavoriteEntry(entry) {
        if (!entry) {
            return
        }
        var key = entry.id || entry.command || entry.label || ""
        if (usingDirectSonos && sonosClient && key.length > 0) {
            sonosClient.playFavorite(host, key)
            return
        }
        root.sendCommand(root._item("favorite"), entry.command || entry.label || key)
    }

    readonly property string controllerItem: _item("controller")
    readonly property string volumeItem: _item("volume")
    readonly property string muteItem: _item("mute")
    readonly property string trackText: {
        return usingDirectSonos ? String(directStateValue("track", "")) : itemState(_item("track"), "")
    }
    readonly property string titleText: {
        return usingDirectSonos ? String(directStateValue("title", "")) : itemState(_item("title"), "")
    }
    readonly property string artistText: {
        return usingDirectSonos ? String(directStateValue("artist", "")) : itemState(_item("artist"), "")
    }
    readonly property string albumText: {
        return usingDirectSonos ? String(directStateValue("album", "")) : itemState(_item("album"), "")
    }
    readonly property string stationText: {
        return usingDirectSonos ? String(directStateValue("station", "")) : itemState(_item("station"), "")
    }
    readonly property string albumArtUrl: {
        var url = usingDirectSonos ? String(directStateValue("albumArt", "")) : itemState(_item("albumArt"), "")
        var raw = String(url).trim()
        if (raw.length === 0 || raw.toUpperCase() === "NULL" || raw.toUpperCase() === "UNDEF") {
            return ""
        }
        if (usingDirectSonos) {
            return raw
        }
        // OpenHAB bindings may reuse a stable artwork URL. Bust cache only when
        // the resolved track identity changes, not when transient source labels
        // like "Spotify" briefly replace the title.
        var title = root.resolvedTitleText()
        var artist = root.resolvedArtistText()
        if (title.length === 0 && artist.length === 0) {
            return raw
        }
        var fingerprint = artist + "|" + title + "|" + root.albumText
        var separator = raw.indexOf("?") === -1 ? "?" : "&"
        return raw + separator + "_homeui=" + encodeURIComponent(fingerprint)
    }
    property string displayedArtUrl: ""
    readonly property string stateText: {
        if (usingDirectSonos) {
            return String(directStateValue("state", "")).toUpperCase()
        }
        return String(itemState(_item("state"), "")).toUpperCase()
    }
    readonly property real volumeValue: {
        var raw = usingDirectSonos ? String(directStateValue("volume", "0")) : itemState(volumeItem, "")
        var match = String(raw).match(/^-?\d+(?:\.\d+)?/)
        if (!match) { return 0 }
        var n = Number(match[0])
        return isNaN(n) ? 0 : Math.max(0, Math.min(100, n))
    }
    readonly property bool isMuted: {
        if (usingDirectSonos) {
            return String(directStateValue("mute", "OFF")).toUpperCase() === "ON"
        }
        return String(itemState(muteItem, "")).toUpperCase() === "ON"
    }
    readonly property string normalizedState: root.stateText.trim().toUpperCase()
    readonly property bool isPlaying: {
        // "PAUSED_PLAYBACK" contains "PLAY"; treat pause/stop as not playing.
        if (root.normalizedState.length === 0) {
            return false
        }
        if (root.normalizedState.indexOf("PAUSE") !== -1 || root.normalizedState.indexOf("STOP") !== -1) {
            return false
        }
        return root.normalizedState.indexOf("PLAY") !== -1
    }

    implicitWidth: 480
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

    property bool active: false
    property bool initialized: false
    property var subscribedClient: null
    property string subscribedHost: ""

    function unsubscribe() {
        if (subscribedClient) subscribedClient.releaseZone(subscribedHost)
        subscribedClient = null
    }

    function updateSubscription() {
        unsubscribe()
        if (!initialized || !active || !sonosClient || !host.trim()) return
        subscribedClient = sonosClient
        subscribedHost = host
        sonosClient.ensureZone(host)
        directRevision = sonosClient.zoneRevision(host)
        favoritesRevision = sonosClient.favoritesRevision(host)
    }

    Component.onCompleted: {
        initialized = true
        updateSubscription()
    }
    Component.onDestruction: unsubscribe()
    onActiveChanged: updateSubscription()
    onHostChanged: updateSubscription()
    onSonosClientChanged: updateSubscription()

    Connections {
        target: root.active ? sonosClient : null
        ignoreUnknownSignals: true
        function onZoneUpdated(updatedHost) {
            if (!root.usingDirectSonos || !updatedHost) {
                return
            }
            if (String(updatedHost).toLowerCase() === String(root.host).toLowerCase()) {
                root.directRevision = root.directRevision + 1
            }
        }
        function onZoneFavoritesUpdated(updatedHost) {
            if (!root.usingDirectSonos || !updatedHost) {
                return
            }
            if (String(updatedHost).toLowerCase() === String(root.host).toLowerCase()) {
                root.favoritesRevision = sonosClient.favoritesRevision(root.host)
            }
        }
    }

    GridLayout {
        id: contentLayout
        anchors.fill: parent
        anchors.leftMargin: lcarsElbow.leftMargin
        anchors.rightMargin: lcarsElbow.rightMargin
        anchors.topMargin: lcarsElbow.topMargin
        anchors.bottomMargin: lcarsElbow.bottomMargin
        columns: root.compactLayout ? 2 : 1
        columnSpacing: Fmt.gridSpacing
        rowSpacing: Fmt.gridSpacing

        RowLayout {
            Layout.fillWidth: true
            Layout.columnSpan: root.compactLayout ? 2 : 1
            spacing: 10
            PanelHeader {
                Layout.fillWidth: true
                title: root.title
            }
            Rectangle {
                Layout.preferredWidth: 10
                Layout.preferredHeight: 10
                radius: 5
                color: root.isPlaying ? "#22c55e" : "#475569"
                visible: root.stateText.length > 0
            }
            Text {
                text: root.stateText
                visible: root.stateText.length > 0
                color: (dashboardConfig.lcars ? "#CC9966" : "#94a3b8")
                font.pixelSize: 11
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.column: 0
            Layout.row: 1
            Layout.alignment: Qt.AlignTop
            spacing: 14

            Rectangle {
                Layout.preferredWidth: root.artSize
                Layout.preferredHeight: root.artSize
                radius: 10
                color: "#0b1322"
                border.color: "#1f2a3d"
                border.width: 1
                clip: true

                Image {
                    id: artLoader
                    anchors.fill: parent
                    anchors.margins: 4
                    source: root.active ? root.albumArtUrl : ""
                    fillMode: Image.PreserveAspectFit
                    visible: false
                    asynchronous: true
                    cache: true
                    smooth: true
                    onStatusChanged: {
                        if (status === Image.Ready && source) {
                            root.displayedArtUrl = source
                        } else if (status === Image.Error && source === root.displayedArtUrl) {
                            root.displayedArtUrl = ""
                        }
                    }
                    onSourceChanged: {
                        if (!source || source.length === 0) {
                            root.displayedArtUrl = ""
                            return
                        }
                        if (source !== root.displayedArtUrl) {
                            root.displayedArtUrl = ""
                        }
                    }
                }
                Image {
                    anchors.fill: parent
                    anchors.margins: 4
                    source: root.active ? root.displayedArtUrl : ""
                    fillMode: Image.PreserveAspectFit
                    visible: root.displayedArtUrl.length > 0
                    asynchronous: false
                    cache: true
                    smooth: true
                }
                Text {
                    anchors.centerIn: parent
                    text: "MUSIC"
                    visible: root.albumArtUrl.length === 0 && root.displayedArtUrl.length === 0
                    color: "#475569"
                    font.pixelSize: 12
                    font.bold: true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: "TRACK"
                    color: "#64748b"
                    font.pixelSize: 10
                    font.bold: true
                }
                Text {
                    text: root.nowPlayingHeadline()
                    color: root.accentColor
                    font.pixelSize: 14
                    font.bold: true
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                Text {
                    text: root.nowPlayingSongTitle()
                    visible: text.length > 0
                    color: (dashboardConfig.lcars ? "#FFFF99" : "#f8fafc")
                    font.pixelSize: 13
                    font.bold: true
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                Text {
                    text: root.nowPlayingSongArtist()
                    visible: text.length > 0
                    color: (dashboardConfig.lcars ? "#FFCC99" : "#cbd5e1")
                    font.pixelSize: 12
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                Text {
                    text: root.nowPlayingAlbumLine()
                    visible: text.length > 0
                    color: (dashboardConfig.lcars ? "#CC9966" : "#94a3b8")
                    font.pixelSize: 11
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
            }
        }

        ColumnLayout {
            id: controlsColumn
            Layout.fillWidth: true
            Layout.column: root.compactLayout ? 1 : 0
            Layout.row: root.compactLayout ? 1 : 2
            Layout.alignment: Qt.AlignTop
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                visible: root.usingDirectSonos || root.controllerItem.length > 0 || root.muteItem.length > 0

                TransportButton {
                    label: "PREV"
                    onClicked: root.sendTransport("PREVIOUS")
                    enabled: root.usingDirectSonos || root.controllerItem.length > 0
                    active: root.isPlaying
                    Layout.fillWidth: true
                }
                TransportButton {
                    label: root.isPlaying ? "PAUSE" : "PLAY"
                    accent: root.isPlaying ? "#f59e0b" : "#22c55e"
                    onClicked: root.sendTransport(root.isPlaying ? "PAUSE" : "PLAY")
                    enabled: root.usingDirectSonos || root.controllerItem.length > 0
                    active: true
                    Layout.fillWidth: true
                }
                TransportButton {
                    label: "NEXT"
                    onClicked: root.sendTransport("NEXT")
                    enabled: root.usingDirectSonos || root.controllerItem.length > 0
                    active: root.isPlaying
                    Layout.fillWidth: true
                }
                TransportButton {
                    label: root.isMuted ? "UNMUTE" : "MUTE"
                    accent: root.isMuted ? "#ef4444" : "#475569"
                    onClicked: root.setMuteState(!root.isMuted)
                    enabled: root.usingDirectSonos || root.muteItem.length > 0
                    active: root.isMuted
                    Layout.fillWidth: true
                    visible: root.usingDirectSonos || root.muteItem.length > 0
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                visible: root.usingDirectSonos || root.volumeItem.length > 0

                Text {
                    text: "VOL"
                    color: (dashboardConfig.lcars ? "#CC9966" : "#94a3b8")
                    font.pixelSize: 11
                    font.bold: true
                }
                Slider {
                    id: volumeSlider
                    Layout.fillWidth: true
                    from: 0
                    to: 100
                    stepSize: 1
                    value: root.volumeValue
                    live: false
                    onPressedChanged: {
                        if (!pressed) {
                            root.setVolumeValue(value)
                        }
                    }
                }
                Text {
                    text: Math.round(root.volumeValue) + "%"
                    color: (dashboardConfig.lcars ? "#FFFF99" : "#f8fafc")
                    font.pixelSize: 13
                    font.bold: true
                    horizontalAlignment: Text.AlignRight
                    Layout.preferredWidth: 44
                }
            }

            GridLayout {
                Layout.fillWidth: true
                columns: root.favoriteColumns
                columnSpacing: 8
                rowSpacing: 8
                visible: root.showFavoriteButtons && !root.compactLayout

                Repeater {
                    model: root.effectiveFavorites
                    delegate: TransportButton {
                        label: root.shortFavoriteLabel(modelData.label || modelData.command || "—", 18)
                        accent: modelData.accentColor || "#475569"
                        onClicked: root.playFavoriteEntry(modelData)
                        active: true
                        Layout.fillWidth: true
                    }
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.columnSpan: root.compactLayout ? 2 : 1
            Layout.row: root.compactLayout ? 2 : 3
            columns: root.favoriteColumns
            columnSpacing: 8
            rowSpacing: 8
            visible: root.showFavoriteButtons && root.compactLayout

            Repeater {
                model: root.effectiveFavorites
                delegate: TransportButton {
                    label: root.shortFavoriteLabel(modelData.label || modelData.command || "—", 22)
                    accent: modelData.accentColor || "#475569"
                    onClicked: root.playFavoriteEntry(modelData)
                    active: true
                    Layout.fillWidth: true
                }
            }
        }
    }

    function shortFavoriteLabel(text, maxChars) {
        var value = String(text || "").trim()
        if (value.length <= maxChars) {
            return value
        }
        return value.substring(0, Math.max(1, maxChars - 1)) + "…"
    }

    component TransportButton: Rectangle {
        id: btn
        property string label: ""
        property color accent: "#475569"
        property bool enabled: true
        property bool active: false
        signal clicked()

        implicitHeight: 36
        radius: dashboardConfig.lcars ? height / 2 : 8
        clip: true
        color: dashboardConfig.lcars ? btn.lcarsColor()
               : (!btn.enabled ? "#141e2c" : (btn.active ? "#223047" : "#1c2839"))
        border.color: btn.accent
        border.width: dashboardConfig.lcars ? 0 : (btn.active ? 2 : 1)
        opacity: btn.enabled ? 1.0 : (dashboardConfig.lcars ? 0.45 : 0.4)

        function lcarsColor() {
            var colors = ["#FF9966", "#FFCC66", "#99CCFF", "#CC99CC",
                          "#FFCC99", "#E7B08A", "#8EC8EA", "#99CC99"]
            var s = String(btn.label || "")
            var hash = 0
            for (var i = 0; i < s.length; ++i) {
                hash = (hash * 33 + s.charCodeAt(i)) >>> 0
            }
            return colors[hash % colors.length]
        }

        Text {
            anchors.fill: parent
            anchors.margins: 6
            text: btn.label
            color: dashboardConfig.lcars ? "#000000"
                   : (btn.enabled ? (btn.active ? btn.accent : "#f8fafc") : "#64748b")
            font.pixelSize: 12
            font.bold: true
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            clip: true
        }

        MouseArea {
            anchors.fill: parent
            enabled: btn.enabled
            onClicked: btn.clicked()
        }
    }
}
