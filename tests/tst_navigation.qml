import QtQuick
import QtQuick.Controls
import QtTest
import "../qml/components"

Item {
    width: 1280
    height: 300
    property var dashboardConfig: ({lcars: false})
    StatusBar {
        id: bar
        width: parent.width
        pages: [{title: "ÜBERSICHT"}, {title: "RÄUME EG", navLabel: "EG"},
                {title: "GARTEN"}, {title: "SICHERHEIT"}, {title: "KLIMA"},
                {title: "ENERGIE"}, {title: "OG"}, {title: "MEDIEN"}, {title: "DIAGRAMME"}]
        pageIndex: view.currentIndex
        onPageIndexClicked: function(index) { view.currentIndex = index }
    }

    SwipeView {
        id: view
        anchors.top: bar.bottom
        width: 400
        height: 180
        Repeater {
            model: bar.pages
            Item {}
        }
    }

    TestCase {
        name: "Navigation"
        when: windowShown
        function test_shortcuts() {
            const tabs = bar.children[1]
            tryCompare(tabs, "count", 9)
            compare(tabs.currentItem.text, "ÜBERSICHT")
            verify(!tabs.interactive)
            const eg = tabs.itemAtIndex(1)
            compare(eg.text, "EG")
            mouseClick(eg)
            compare(bar.pageIndex, 1)
            verify(eg.selected)
            tryCompare(view.contentItem, "contentX", view.width)
            mouseDrag(view, 370, 90, -320, 0, Qt.LeftButton, Qt.NoModifier, 40)
            tryCompare(bar, "pageIndex", 2)
            compare(tabs.currentItem.text, "GARTEN")
            tryCompare(view.contentItem, "contentX", 2 * view.width)
            tryVerify(() => !view.contentItem.moving && !tabs.moving)
            bar.width = 700
            tryCompare(tabs, "interactive", true)
            view.currentIndex = 8
            tryVerify(() => tabs.currentItem && tabs.currentItem.text === "DIAGRAMME")
            tryVerify(() => tabs.currentItem.mapToItem(tabs, tabs.currentItem.width, 0).x <= tabs.width + 1)
            bar.pages = [{title: "ÜBERSICHT"}]
            verify(!tabs.visible)
        }
    }
}
