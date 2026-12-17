import QtQuick
import QtTest
import "../qml/components/Format.js" as Fmt

TestCase {
    name: "RoomSetpoint"
    property string state: ""
    property var sensor: ({format: "temperature", item: "GF_LivingRoom_Temperature"})
    function readState(item) {
        return item === "GF_LivingRoom_Temperature_Setpoint" ? state : ""
    }
    readonly property string target: Fmt.roomSetpoint(sensor, readState)
    function test_liveReading() {
        compare(target, "")
        state = "22.34"
        compare(target, "Soll 22.3 \u00b0C")
        state = "0 \u00b0C"
        compare(target, "Soll 0.0 \u00b0C")
        state = "NULL"
        compare(target, "")
        state = "UNDEF"
        compare(target, "")
    }
}
