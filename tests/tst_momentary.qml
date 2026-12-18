import QtQuick
import QtTest
import "../qml/components"

Item {
    id: harness
    width: 200
    height: 100
    property var dashboardConfig: ({lcars: false})
    property var commands: []

    function dispatchCommand(control, payload) {
        commands.push([control.item, payload])
    }

    SceneTile {
        id: button
        anchors.fill: parent
        panel: harness
        rawValue: "ON"
    }

    TestCase {
        name: "MomentaryActions"
        when: windowShown

        function test_repeat() {
            for (let item of ["Doorbell_OpenDoor1", "Doorbell_Light"]) {
                harness.commands = []
                button.control = {item: item, command: "ON"}
                mouseClick(button)
                mouseClick(button)
                compare(harness.commands, [[item, "ON"], [item, "ON"]])
                verify(!button.pressed)
            }
        }
    }
}
