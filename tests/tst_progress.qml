import QtQuick
import QtTest
import "../qml/components"

TestCase {
    name: "Progress"
    property var dashboardConfig: ({lcars: false})
    ProgressTile {
        id: tile
        width: 320
        height: 100
    }

    function test_percentagePoints() {
        tile.control = {unit: "%", format: "percentagePoints", decimals: 1}
        tile.rawValue = "1"
        compare(tile._formattedValue(), "1.0 %")
        compare(tile.progressFraction, 0.01)
        tile.rawValue = "0.5"
        compare(tile.numericValue, 0.5)
        tile.control = {unit: "%"}
        compare(tile.numericValue, 50)
    }
}
