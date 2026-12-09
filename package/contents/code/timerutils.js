.pragma library

// Pure helpers shared by the widget and its settings page.
// A timer definition looks like:
// { id, name, mode: "duration" | "datetime", targetDateTime: "YYYY-MM-DD HH:MM:SS",
//   durationHours, durationMinutes, durationSeconds }

function twoDigits(value) { return value < 10 ? "0" + value : String(value) }

// Returns milliseconds since epoch, or 0 when the value cannot be parsed.
function parseDateTime(value) {
    if (!value || String(value).trim() === "") return 0
    var parts = String(value).trim().split(" ")
    if (parts.length !== 2) return 0
    var d = parts[0].split("-"), t = parts[1].split(":")
    if (d.length !== 3 || t.length < 2) return 0
    var date = new Date(Number(d[0]), Number(d[1]) - 1, Number(d[2]), Number(t[0]), Number(t[1]), t.length >= 3 ? Number(t[2]) : 0)
    return isNaN(date.getTime()) ? 0 : date.getTime()
}

function formatDateTime(date) {
    return date.getFullYear() + "-" + twoDigits(date.getMonth() + 1) + "-" + twoDigits(date.getDate())
        + " " + twoDigits(date.getHours()) + ":" + twoDigits(date.getMinutes()) + ":" + twoDigits(date.getSeconds())
}

function newId() {
    return Date.now().toString(36) + Math.floor(Math.random() * 1e9).toString(36)
}

function clampInt(value, min, max) {
    var n = Math.floor(Number(value))
    if (!isFinite(n)) n = 0
    return Math.max(min, Math.min(max, n))
}

function normalizeTimer(raw) {
    raw = raw || {}
    return {
        id: raw.id ? String(raw.id) : newId(),
        name: raw.name ? String(raw.name) : "",
        mode: raw.mode === "datetime" ? "datetime" : "duration",
        targetDateTime: raw.targetDateTime ? String(raw.targetDateTime) : "",
        durationHours: clampInt(raw.durationHours, 0, 999999),
        durationMinutes: clampInt(raw.durationMinutes, 0, 59),
        durationSeconds: clampInt(raw.durationSeconds, 0, 59)
    }
}

function parseTimers(json) {
    var list
    try { list = JSON.parse(json || "[]") } catch (e) { list = [] }
    if (!Array.isArray(list)) return []
    var seen = {}, result = []
    for (var i = 0; i < list.length; ++i) {
        var t = normalizeTimer(list[i])
        if (seen[t.id]) t.id = newId()
        seen[t.id] = true
        result.push(t)
    }
    return result
}

// Returns an { id: targetTimestampMs } map.
function parseStates(json) {
    var map
    try { map = JSON.parse(json || "{}") } catch (e) { map = {} }
    return (map && typeof map === "object" && !Array.isArray(map)) ? map : {}
}

function durationSeconds(timer) {
    return Number(timer.durationHours) * 3600 + Number(timer.durationMinutes) * 60 + Number(timer.durationSeconds)
}

// The target timestamp a timer would count down to if started now.
function computeTarget(timer, nowMs) {
    return timer.mode === "datetime" ? parseDateTime(timer.targetDateTime) : nowMs + durationSeconds(timer) * 1000
}

// Changes to this key restart a running timer; renaming does not.
function definitionKey(timer) {
    return timer.mode === "datetime"
        ? "datetime|" + timer.targetDateTime
        : "duration|" + durationSeconds(timer)
}
