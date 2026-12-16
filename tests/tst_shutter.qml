import QtQuick
import QtTest
import "../qml/components"

TestCase {
    id: test
    name: "ShutterFeedback"
    property var dashboardConfig: ({lcars: false})
    property string reading: ""
    function valueForItem(name, fallback) {
        return name === "Position" ? reading : fallback
    }

    ShutterTile {
        id: tile
        panel: test
        rawValue: "ON"
        sceneValue: "FULLUP"
    }

    function test_feedback() {
        tile.control = {item: "Switch", positionItem: "Position"}
        for (let invalid of ["", "NULL", "UNDEF", "-1", "101", "OFF"]) {
            reading = invalid
            compare(tile.positionLabel(), "--")
            verify(!tile._isSceneActive({value: "FULLUP"}))
        }
        reading = "0"
        compare(tile.positionLabel(), "offen")
        const neutralBorder = tile.border.color
        const neutralBackground = tile.color
        for (let position of ["49", "50", "51", "100"]) {
            reading = position
            compare(tile.border.color, neutralBorder)
            compare(tile.color, neutralBackground)
        }
        reading = "73.53"
        compare(tile.positionLabel(), "74 %")
        verify(!tile._isSceneActive({value: "FULLUP"}))
        reading = "50"
        verify(tile._isSceneActive({value: "HALFDOWN"}))
        reading = "100"
        compare(tile.positionLabel(), "zu")
        tile.control = {positionItem: "Position"}
        verify(!tile.hasBinding)
        compare(tile.currentPosition, 100)
        tile.control = {item: "Switch"}
        compare(tile.currentPosition, 0)
    }
}
