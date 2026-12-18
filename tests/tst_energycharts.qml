import QtQuick
import QtTest
import "../qml/components"
import "../qml/components/EnergySeries.js" as Series

TestCase {
    name: "EnergyCharts"
    when: windowShown
    width: 900
    height: 260
    property double now: new Date(2026, 11, 17, 15).getTime()
    property double start: Series.midnight(now, 0)
    property var config: ({
        production: "pv", bucket: "openhab", retentionPolicy: "autogen",
        meters: [{importHt:"h", importNt:"n", export:"e"},
                 {importHt:"wh", importNt:"wn", export:"we"}]
    })
    function readings(delta) {
        return [[start - 900000, 20], [start + 900000, 20 + delta]]
    }
    function test_counters() {
        var data = {pv: readings(10), h: readings(2), n: readings(1), e: readings(2),
                    wh: readings(3), wn: readings(1), we: readings(1)}
        var balance = Series.calculate(3, config, data, now)
        compare(balance.map(s => s[0][1]), [10, 12, 4, 2])
        var rates = Series.calculate(4, config, data, now)
        compare(rates[0][0][1], 80)
        fuzzyCompare(rates[1][0][1], 100 * 8 / 12, 0.001)
        delete data.h
        compare(Series.calculate(3, config, data, now)[1].length, 0)
        compare(Series.daily([[0, 5], [2, 7], [3, 0], [4, 3]], 1, 5, true), 5)
    }
    function test_unitsAndMidnight() {
        var pv = Series.calculate(1, config, {evcc_pvPower: [[start - 1, 12], [start, 1500]]}, now)
        compare(pv[1], [[start, 1.5]])
        var car = Series.calculate(2, config, {evcc_loadpoint0_vehicleSoC: [[now, 0.4]]}, now)
        compare(car[1][0][1], 40)
    }
    QtObject {
        id: fake
        property int serial: 0
        property int canceled: 0
        function cancelRequest(id) { canceled = id }
        signal chartReady(int requestId, var data)
        function fetchChart(items, days, bucket, policy) { return ++serial }
    }
    EnergyCharts {
        id: chart
        width: 900
        height: 260
        history: config
        client: fake
        active: true
    }
    function test_leaveAndReturn() {
        chart.refresh()
        var id = chart.pending
        verify(id > 0)
        chart.active = false
        compare(fake.canceled, id)
        compare(chart.pending, 0)
        chart.refresh()
        fake.chartReady(id, {})
        compare(fake.serial, id)
        compare(chart.pending, 0)
        chart.active = true
        tryVerify(() => chart.pending > id)
        chart.select(1)
        compare(fake.canceled, id + 1)
    }
    function test_switchViews() {
        var t = Date.now()
        for (var i = 0; i < 5; i++) {
            chart.select(i)
            fake.chartReady(chart.pending - 1, {})
            verify(chart.pending > 0)
            var data = {}
            for (var name of Series.inputs(i, config))
                data[name] = [[Series.midnight(t, 0) - 1, 0], [t - 300000, 0.2], [t, 0.5]]
            fake.chartReady(chart.pending, data)
            compare(chart.message, "")
            compare(chart.curves.length, chart.labels.length)
            wait(40)
        }
    }
}
