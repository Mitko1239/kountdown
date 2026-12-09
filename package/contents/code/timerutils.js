.pragma library

// Pure helpers shared by the widget and its settings page.
// A timer definition looks like:
// { id, name, mode: "duration" | "datetime", targetDateTime: "YYYY-MM-DD HH:MM:SS",
//   durationHours, durationMinutes, durationSeconds }

function twoDigits(value) { return value < 10 ? "0" + value : String(value) }

// Parses "YYYY-MM-DD", "YYYY-MM-DD HH:MM" or "YYYY-MM-DD HH:MM:SS" (a "T" may
// separate date and time) in local time. Returns milliseconds since epoch, or 0
// when the value is malformed or names a date that does not exist.
function parseDateTime(value) {
    var m = /^(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T]+(\d{1,2}):(\d{1,2})(?::(\d{1,2}))?)?$/.exec(String(value || "").trim())
    if (!m) return 0
    var y = Number(m[1]), mo = Number(m[2]) - 1, d = Number(m[3])
    var h = m[4] !== undefined ? Number(m[4]) : 0, mi = m[5] !== undefined ? Number(m[5]) : 0, s = m[6] !== undefined ? Number(m[6]) : 0
    if (h > 23 || mi > 59 || s > 59) return 0
    var date = new Date(y, mo, d, h, mi, s)
    if (isNaN(date.getTime()) || date.getFullYear() !== y || date.getMonth() !== mo || date.getDate() !== d) return 0
    return date.getTime()
}

// Like formatDateTime, but leaves out ":00" seconds; used for the editable field.
function formatDateTimeShort(date) {
    var text = formatDateTime(date)
    return date.getSeconds() === 0 ? text.slice(0, 16) : text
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

// ---- Free-form input used by the settings page ------------------------------

function unitSeconds(unit) {
    switch (unit.charAt(0)) {
    case "d": return 86400
    case "h": return 3600
    case "m": return 60
    default: return 1
    }
}

// Parses a duration typed by the user. Accepts "H:MM:SS", "M:SS",
// "1d 02:00:00", a bare number of minutes ("90"), and unit lists such as
// "1h 30m", "1.5h", "45s" or "1h30". Returns whole seconds, or -1.
function parseDurationInput(text) {
    var s = String(text || "").trim().toLowerCase()
    if (s === "") return -1

    var clock = /^(?:(\d+)\s*d(?:ays?)?\s+)?(\d+(?::\d{1,2}){1,2})$/.exec(s)
    if (clock) {
        var parts = clock[2].split(":").map(Number)
        for (var i = 1; i < parts.length; ++i) if (parts[i] > 59) return -1
        var secs = parts.length === 3 ? parts[0] * 3600 + parts[1] * 60 + parts[2] : parts[0] * 60 + parts[1]
        return (clock[1] ? Number(clock[1]) * 86400 : 0) + secs
    }
    if (/^\d+(?:\.\d+)?$/.test(s)) return Math.round(Number(s) * 60)

    var re = /(\d+(?:\.\d+)?)\s*(days|day|d|hours|hour|hrs|hr|h|minutes|minute|mins|min|m|seconds|second|secs|sec|s)\s*,?\s*/g
    var total = 0, pos = 0, lastUnit = "", m
    while (pos < s.length) {
        re.lastIndex = pos
        m = re.exec(s)
        if (!m || m.index !== pos) break
        total += Number(m[1]) * unitSeconds(m[2])
        lastUnit = m[2].charAt(0)
        pos = re.lastIndex
    }
    if (pos === 0) return -1
    if (pos < s.length) {
        // A trailing bare number takes the next smaller unit: "1h30" -> 1h 30m.
        var tail = /^\d+$/.exec(s.slice(pos))
        var next = { d: 3600, h: 60, m: 1 }[lastUnit]
        if (!tail || !next) return -1
        total += Number(tail[0]) * next
    }
    return Math.round(total)
}

function makeDate(year, monthIndex, day, h, mi, s) {
    var date = new Date(year, monthIndex, day, h || 0, mi || 0, s || 0)
    if (isNaN(date.getTime()) || date.getFullYear() !== year || date.getMonth() !== monthIndex || date.getDate() !== day) return null
    return date
}

// Parses a target typed by the user, relative to nowMs. Accepts
// "2026-12-31 20:00", "31.12.2026 20:00", "31.12.", "20:00", "8pm",
// "today 18:00", "tomorrow 9:00", "+2h" and "in 1h 30m". A time without a
// date means its next occurrence. Returns milliseconds, or 0.
function parseTargetInput(text, nowMs) {
    var s = String(text || "").trim().toLowerCase()
    if (s === "") return 0
    var strict = parseDateTime(s)
    if (strict > 0) return strict

    var rel = /^(?:\+|in\s+)\s*(.+)$/.exec(s)
    if (rel) {
        var secs = parseDurationInput(rel[1])
        return secs > 0 ? nowMs + secs * 1000 : 0
    }

    var now = new Date(nowMs), rest = s, date = null, hasDate = false, rollYear = false, dm
    if ((dm = /^today(?:\s+|$)/.exec(rest))) {
        date = new Date(nowMs)
    } else if ((dm = /^tomorrow(?:\s+|$)/.exec(rest))) {
        date = new Date(nowMs)
        date.setDate(date.getDate() + 1)
    } else if ((dm = /^(\d{4})-(\d{1,2})-(\d{1,2})(?:[\st]+|$)/.exec(rest))) {
        date = makeDate(Number(dm[1]), Number(dm[2]) - 1, Number(dm[3]))
    } else if ((dm = /^(\d{1,2})\.(\d{1,2})\.(\d{4})?(?:\s+|$)/.exec(rest))) {
        rollYear = !dm[3]
        date = makeDate(dm[3] ? Number(dm[3]) : now.getFullYear(), Number(dm[2]) - 1, Number(dm[1]))
    }
    if (dm) {
        if (!date) return 0
        hasDate = true
        rest = rest.slice(dm[0].length)
    }
    rest = rest.replace(/^at\s+/, "")

    var h = 0, mi = 0, sec = 0
    if (rest !== "") {
        var tm = /^(\d{1,2})(?::(\d{1,2}))?(?::(\d{1,2}))?\s*(am|pm)?$/.exec(rest)
        if (!tm || (tm[2] === undefined && !tm[4])) return 0
        h = Number(tm[1])
        mi = tm[2] !== undefined ? Number(tm[2]) : 0
        sec = tm[3] !== undefined ? Number(tm[3]) : 0
        if (tm[4]) {
            if (h < 1 || h > 12) return 0
            h = h % 12 + (tm[4] === "pm" ? 12 : 0)
        }
        if (h > 23 || mi > 59 || sec > 59) return 0
    } else if (!hasDate) {
        return 0
    }

    var base = date || now
    var result = new Date(base.getFullYear(), base.getMonth(), base.getDate(), h, mi, sec)
    if (!hasDate && result.getTime() <= nowMs) result.setDate(result.getDate() + 1)
    if (rollYear && result.getTime() <= nowMs) {
        var next = makeDate(result.getFullYear() + 1, result.getMonth(), result.getDate(), h, mi, sec)
        if (next) result = next
    }
    return result.getTime()
}

// Canonical text for a stored duration, e.g. "01:30:00".
function formatDurationInput(h, m, s) {
    return twoDigits(Number(h)) + ":" + twoDigits(Number(m)) + ":" + twoDigits(Number(s))
}
