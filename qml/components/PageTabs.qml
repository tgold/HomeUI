import QtQuick
import QtQuick.Controls

ListView {
    id: tabs
    signal pageRequested(int index)

    implicitHeight: 44
    orientation: ListView.Horizontal
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentWidth > width
    keyNavigationEnabled: false
    highlightMoveDuration: 120

    delegate: ItemDelegate {
        id: tab
        required property int index
        required property var modelData
        readonly property bool selected: ListView.isCurrentItem
        width: Math.max(100, tabs.width / Math.max(1, tabs.count))
        height: tabs.height
        horizontalPadding: 4
        text: modelData.navLabel || modelData.title
        Accessible.name: modelData.title
        Accessible.role: Accessible.PageTab
        Accessible.selected: selected
        onClicked: tabs.pageRequested(index)

        contentItem: Text {
            text: tab.text
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            font.pixelSize: 12
            font.bold: true
            color: tab.selected ? "#fbbf24" : "#cbd5e1"
        }
        background: Rectangle {
            color: tab.down || tab.visualFocus ? "#26364d"
                   : tab.selected || tab.hovered ? "#172235" : "transparent"
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 3
                visible: tab.selected
                color: "#f59e0b"
            }
        }
    }
}
