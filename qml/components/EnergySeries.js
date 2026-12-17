// Points are [Unix milliseconds, value]. Calendar days follow the dashboard's local time.
function midnight(now, offset) {
    var d = new Date(now)
    return new Date(d.getFullYear(), d.getMonth(), d.getDate() + offset).getTime()
}

function inputs(view, history) {
    var pv = "evcc_pvPower", car = "evcc_loadpoint0_chargePower"
    if (view === 0) return [pv, "evcc_homePower", "waermepumpe_power", car, "evcc_batterySoC"]
    if (view === 1) return ["ForecastSolarHome_Power_Estimate", pv]
    if (view === 2) return [car, "evcc_loadpoint0_vehicleSoC"]
    var names = [history.production]
    for (var m of history.meters) names.push(m.importHt, m.importNt, m["export"])
    return names
}

function daily(points, start, end, resettable) {
    var previous = NaN, total = 0, seen = false
    for (var p of points || []) {
        if (p[0] >= end) break
        if (p[0] < start) {
            if (p[0] >= start - 172800000) previous = p[1]
            continue
        }
        if (!isFinite(previous) && resettable && p[1] === 0) previous = 0
        if (!isFinite(previous) || p[1] < 0) return NaN
        var diff = p[1] - previous
        if (diff < 0 && !resettable) return NaN
        total += diff < 0 ? p[1] : diff
        previous = p[1]
        seen = true
    }
    return seen ? total : NaN
}

function calculate(view, history, data, now) {
    var keys = inputs(view, history)
    if (view < 3) {
        var start = view === 1 ? midnight(now, 0) : now - 86400000
        return keys.map(function(key) {
            var factor = key.endsWith("SoC") ? 100 : 0.001
            return (data[key] || []).filter(p => p[0] >= start).map(p => [p[0], p[1] * factor])
        })
    }
    var days = view === 3 ? 7 : 30
    var series = view === 3 ? [[], [], [], []] : [[], []]
    for (var i = 0; i < days; i++) {
        var a = midnight(now, i - days + 1), b = midnight(now, i - days + 2)
        var pv = daily(data[history.production], a, b, true)
        var buy = 0, sell = 0
        // The household and heating meters are cascaded.
        for (var meter of history.meters) {
            buy = Math.max(buy, daily(data[meter.importHt], a, b, false)
                                + daily(data[meter.importNt], a, b, false))
            sell = Math.max(sell, daily(data[meter["export"]], a, b, false))
        }
        var used = pv + buy - sell
        var own = Math.max(0, pv - sell)
        var values = view === 3 ? [pv, used, buy, sell]
            : [pv > 0 ? 100 * own / pv : NaN, used > 0 ? 100 * own / used : NaN]
        for (var j = 0; j < values.length; j++)
            if (isFinite(values[j]) && values[j] >= 0) series[j].push([i, values[j]])
    }
    return series
}
