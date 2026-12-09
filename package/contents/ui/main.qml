import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtMultimedia
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.kquickcontrolsaddons 2.0
import org.kde.notification 1.0 as KDE

import "../code/timerutils.js" as Utils

PlasmoidItem {
    id: root
    Plasmoid.title: i18n("Kountdown")
    Plasmoid.icon: "chronometer"
    Plasmoid.constraintHints: PlasmaCore.Types.CanFillArea
    toolTipMainText: timerList.length > 1 ? i18np("%1 timer", "%1 timers", timerList.length)
                                          : (pinnedTimer ? displayTimerName(pinnedTimer) : i18n("Kountdown"))
    toolTipSubText: tooltipSummary()

    // Timer definitions, parsed from plasmoid.configuration.timers.
    property var timerList: []
    // Runtime state per timer id: { target: ms, finished: bool, paused: bool, remainingMs: ms }.
    // Date/time timers always have a state while their target is valid; duration
    // timers have one only while started. Always replaced (never mutated) so
    // bindings re-evaluate.
    property var timerStates: ({})
    property real now: Date.now()
    property bool initialized: false

    readonly property var pinnedTimer: resolvePinnedTimer(timerList, plasmoid.configuration.pinnedTimerId)
    readonly property string pinnedId: pinnedTimer ? pinnedTimer.id : ""
    readonly property bool pinnedIsDuration: !!pinnedTimer && pinnedTimer.mode === "duration"
    readonly property int durationTimerCount: countDurationTimers(timerList)
    readonly property bool anyDurationActive: hasAnyDurationActive(timerList, timerStates)
    readonly property bool isPanel: plasmoid.formFactor === PlasmaCore.Types.Horizontal || plasmoid.formFactor === PlasmaCore.Types.Vertical
    Plasmoid.contextualActions: [toggleAction, stopAction, restartAction, copyTimeAction, stopAllAction]

    preferredRepresentation: isPanel ? compactRepresentation : fullRepresentation

    // ---- Lookup and formatting ----------------------------------------------

    function twoDigits(value) { return Utils.twoDigits(value) }
    function asBool(value) { return value === true || value === "true" || value === 1 || value === "1" }
    function timerById(id) {
        for (var i = 0; i < timerList.length; ++i) if (timerList[i].id === id) return timerList[i]
        return null
    }
    function resolvePinnedTimer(list, wantedId) {
        if (list.length === 0) return null
        for (var i = 0; i < list.length; ++i) if (list[i].id === wantedId) return list[i]
        return list[0]
    }
    function countDurationTimers(list) {
        var n = 0
        for (var i = 0; i < list.length; ++i) if (list[i].mode === "duration") n++
        return n
    }
    function hasAnyDurationActive(list, states) {
        for (var i = 0; i < list.length; ++i) if (list[i].mode === "duration" && states[list[i].id]) return true
        return false
    }
    function displayTimerName(timer) {
        var name = timer ? String(timer.name || "").trim() : ""
        return name !== "" ? name : i18n("Timer")
    }

    function hasActive(id) { return !!timerStates[id] }
    function isRunning(id) { var s = timerStates[id]; return !!s && !s.finished && !s.paused }
    function isPaused(id) { var s = timerStates[id]; return !!s && !!s.paused }
    function isFinished(id) { var s = timerStates[id]; return !!s && s.finished }
    function remainingOf(id) {
        var s = timerStates[id]
        if (!s) return 0
        if (s.paused) return Math.ceil(s.remainingMs / 1000)
        return Math.max(0, Math.ceil((s.target - now) / 1000))
    }

    function formatClock(seconds) {
        var days = Math.floor(seconds / 86400), h = Math.floor((seconds % 86400) / 3600), m = Math.floor((seconds % 3600) / 60), s = seconds % 60
        var result = twoDigits(h) + ":" + twoDigits(m) + ":" + twoDigits(s)
        return days > 0 ? days + "d " + result : result
    }
    function formatRemaining(id) {
        if (!hasActive(id)) return i18n("No timer")
        var seconds = remainingOf(id)
        return seconds <= 0 ? i18n("Finished") : formatClock(seconds)
    }
    // Shown for a timer without state: a stopped duration timer's length, or a date/time timer with no valid target.
    function formatIdle(timer) {
        return timer.mode === "datetime" ? i18n("No target") : formatClock(Utils.durationSeconds(timer))
    }
    function formatCompactRemaining(id) {
        if (!hasActive(id)) return i18n("No Timer")
        var seconds = remainingOf(id)
        if (seconds <= 0) return i18n("Done")
        var secondsSetting = plasmoid.configuration.showSeconds
        var days = Math.floor(seconds / 86400)
        var h = Math.floor((seconds % 86400) / 3600), m = Math.floor((seconds % 3600) / 60), s = seconds % 60

        if (days > 0) {
            if (h > 0)
                return secondsSetting ? days + "d, " + twoDigits(h) + ":" + twoDigits(m) + ":" + twoDigits(s) : days + "d, " + twoDigits(h) + ":" + twoDigits(m)
            if (m > 0)
                return secondsSetting ? days + "d, " + twoDigits(m) + ":" + twoDigits(s) : days + "d, " + m + " min"
            return days + "d, " + s + " sec"
        }
        if (h > 0)
            return secondsSetting ? twoDigits(h) + ":" + twoDigits(m) + ":" + twoDigits(s) : twoDigits(h) + ":" + twoDigits(m)
        if (m > 0)
            return secondsSetting ? twoDigits(m) + ":" + twoDigits(s) : m + " min"
        return s + " sec"
    }
    function formatDuration(timer) {
        var h = Number(timer.durationHours), m = Number(timer.durationMinutes), s = Number(timer.durationSeconds), r = ""
        if (h > 0) r = i18n("%1 h", h)
        if (m > 0) r += (r ? " " : "") + i18n("%1 min", m)
        if (s > 0 || r === "") r += (r ? " " : "") + i18n("%1 s", s)
        return r
    }
    function timerDetails(timer) {
        return timer.mode === "datetime"
            ? i18n("Target: %1", timer.targetDateTime)
            : i18n("Duration: %1", formatDuration(timer))
    }
    function statusText(timer) {
        if (!hasActive(timer.id)) return timer.mode === "datetime" ? i18n("no target") : i18n("stopped")
        return isPaused(timer.id) ? i18n("%1 (paused)", formatRemaining(timer.id)) : formatRemaining(timer.id)
    }
    function tooltipSummary() {
        if (timerList.length === 0) return i18n("No timers configured")
        if (timerList.length === 1) return hasActive(timerList[0].id) ? statusText(timerList[0]) : i18n("No active countdown")
        var lines = []
        for (var i = 0; i < timerList.length; ++i)
            lines.push(displayTimerName(timerList[i]) + ": " + statusText(timerList[i]))
        return lines.join("\n")
    }

    // ---- State changes ------------------------------------------------------

    function copyStates() {
        var copy = {}
        for (var id in timerStates) {
            var s = timerStates[id]
            copy[id] = { target: s.target, finished: s.finished, paused: !!s.paused, remainingMs: s.remainingMs || 0 }
        }
        return copy
    }
    function runningState(target) { return { target: target, finished: false, paused: false, remainingMs: 0 } }
    // Persists running and paused duration timers. Date/time timers are derived
    // from their target, and finished timers reset on reload, as in v1.
    function setStates(states) {
        timerStates = states
        var persisted = {}
        for (var id in states) {
            var s = states[id], timer = timerById(id)
            if (!timer || timer.mode !== "duration" || s.finished) continue
            persisted[id] = s.paused ? { paused: Math.round(s.remainingMs) } : { target: Math.round(s.target) }
        }
        var json = JSON.stringify(persisted)
        if (plasmoid.configuration.timerStates !== json) plasmoid.configuration.timerStates = json
    }
    // Gives every date/time timer a state that matches its target. An unchanged
    // target keeps its state, so a finished timer does not notify again.
    function syncDatetimeStates(states, list, nowMs) {
        for (var i = 0; i < list.length; ++i) {
            var timer = list[i]
            if (timer.mode !== "datetime") continue
            var target = Utils.parseDateTime(timer.targetDateTime)
            if (target <= 0) { delete states[timer.id]; continue }
            var s = states[timer.id]
            if (s && s.target === target && !s.paused) continue
            states[timer.id] = { target: target, finished: target <= nowMs, paused: false, remainingMs: 0 }
        }
    }

    function isDurationTimer(id) { var t = timerById(id); return !!t && t.mode === "duration" }
    function startTimer(id) {
        if (!isDurationTimer(id)) return false
        now = Date.now()
        var target = Utils.computeTarget(timerById(id), now)
        var states = copyStates()
        if (target <= now) delete states[id]
        else states[id] = runningState(target)
        setStates(states)
        return target > now
    }
    function pauseTimer(id) {
        if (!isDurationTimer(id) || !isRunning(id)) return
        var states = copyStates()
        states[id].paused = true
        states[id].remainingMs = Math.max(0, states[id].target - Date.now())
        setStates(states)
    }
    function resumeTimer(id) {
        if (!isPaused(id)) return
        now = Date.now()
        var states = copyStates()
        states[id] = runningState(now + states[id].remainingMs)
        setStates(states)
    }
    function toggleTimer(id) {
        if (isRunning(id)) pauseTimer(id)
        else if (isPaused(id)) resumeTimer(id)
        else startTimer(id)
    }
    function stopTimer(id) {
        if (!isDurationTimer(id) || !hasActive(id)) return
        var states = copyStates()
        delete states[id]
        setStates(states)
    }
    function stopAllTimers() {
        var states = copyStates()
        for (var i = 0; i < timerList.length; ++i) if (timerList[i].mode === "duration") delete states[timerList[i].id]
        setStates(states)
    }
    function copyRemainingTime(id) { clipboard.content = formatRemaining(id) }
    function openSettingsDialog() {
        const configureAction = plasmoid.internalAction("configure")
        if (configureAction) configureAction.trigger()
    }

    // Labels and icons for the start/pause/resume control.
    function toggleText(id) {
        if (isRunning(id)) return i18n("Pause")
        if (isPaused(id)) return i18n("Resume")
        return isFinished(id) ? i18n("Restart") : i18n("Start")
    }
    function toggleIcon(id) { return isRunning(id) ? "media-playback-pause" : "media-playback-start" }

    function notifyTimersFinished(timers) {
        if (timers.length === 0 || !asBool(plasmoid.configuration.notificationsEnabled)) return
        finishNotification.title = i18n("Kountdown")
        var parts = []
        for (var i = 0; i < timers.length; ++i)
            parts.push(i18n("Countdown finished: %1 \n%2", displayTimerName(timers[i]), timerDetails(timers[i])))
        finishNotification.text = parts.join("\n\n")
        finishNotification.sendEvent()
        if (asBool(plasmoid.configuration.soundEnabled)) {
            finishSound.stop()
            finishSound.source = String(plasmoid.configuration.notificationSound || "")
            finishSound.play()
        }
    }
    function updateCountdowns() {
        now = Date.now()
        var states = null, finishedTimers = []
        for (var id in timerStates) {
            var s = timerStates[id]
            if (s.finished || s.paused || s.target > now) continue
            if (!states) states = copyStates()
            states[id].finished = true
            var timer = timerById(id)
            if (timer) finishedTimers.push(timer)
        }
        if (states) {
            setStates(states)
            notifyTimersFinished(finishedTimers)
        }
    }

    // ---- Configuration ------------------------------------------------------

    // Re-reads the timer list after the settings dialog changes it. Removed
    // timers are dropped and date/time timers follow their target. A running
    // duration timer whose length changed restarts; a paused or finished one,
    // or one that was a date/time timer, is stopped.
    function applyTimerConfig() {
        var oldList = timerList
        var newList = Utils.parseTimers(plasmoid.configuration.timers)
        var oldKeys = {}
        for (var i = 0; i < oldList.length; ++i) oldKeys[oldList[i].id] = Utils.definitionKey(oldList[i])

        var nowMs = Date.now()
        var states = {}
        for (var j = 0; j < newList.length; ++j) {
            var timer = newList[j], state = timerStates[timer.id]
            if (!state || timer.mode !== "duration") {
                if (state) states[timer.id] = state
                continue
            }
            if (oldKeys[timer.id] === Utils.definitionKey(timer)) {
                states[timer.id] = state
            } else if (!state.paused && !state.finished && Utils.durationSeconds(timer) > 0
                       && String(oldKeys[timer.id]).indexOf("duration|") === 0) {
                states[timer.id] = runningState(Utils.computeTarget(timer, nowMs))
            }
        }

        timerList = newList
        syncDatetimeStates(states, newList, nowMs)
        now = nowMs
        setStates(states)
    }

    // Converts the v1 single-timer settings into the first v2 timer.
    function migrateFromV1() {
        var cfg = plasmoid.configuration
        var upgraded = asBool(cfg.hasInitializedStartupState)
        var timer = Utils.normalizeTimer({
            name: cfg.timerName,
            mode: cfg.mode,
            targetDateTime: cfg.targetDateTime,
            durationHours: cfg.durationHours,
            durationMinutes: cfg.durationMinutes,
            durationSeconds: cfg.durationSeconds
        })
        if (!upgraded && timer.mode === "duration" && Utils.durationSeconds(timer) === 0) timer.durationMinutes = 5

        var states = {}
        if (upgraded && asBool(cfg.activeTimerRunning)) {
            var target = Number(cfg.activeTimerTargetTimestamp)
            if (isFinite(target) && target > Date.now()) states[timer.id] = { target: Math.round(target) }
        }
        cfg.timerStates = JSON.stringify(states)
        cfg.pinnedTimerId = timer.id
        cfg.timers = JSON.stringify([timer])
        cfg.activeTimerRunning = false
        cfg.activeTimerTargetTimestamp = "0"
        cfg.hasInitializedStartupState = true
    }

    function restoreStates() {
        var stored = Utils.parseStates(plasmoid.configuration.timerStates)
        var nowMs = Date.now(), states = {}
        for (var i = 0; i < timerList.length; ++i) {
            var timer = timerList[i], entry = stored[timer.id]
            if (timer.mode !== "duration" || entry === undefined || entry === null) continue
            if (typeof entry === "number") entry = { target: entry }   // early v2 format
            var paused = Number(entry.paused), target = Number(entry.target)
            if (entry.paused !== undefined && isFinite(paused) && paused > 0)
                states[timer.id] = { target: 0, finished: false, paused: true, remainingMs: paused }
            else if (isFinite(target) && target > nowMs)
                states[timer.id] = runningState(target)
        }
        syncDatetimeStates(states, timerList, nowMs)
        now = nowMs
        setStates(states)
    }

    Component.onCompleted: {
        if (String(plasmoid.configuration.timers || "").trim() === "") migrateFromV1()
        timerList = Utils.parseTimers(plasmoid.configuration.timers)
        restoreStates()
        initialized = true
    }

    Connections {
        target: plasmoid.configuration
        function onTimersChanged() { if (root.initialized) root.applyTimerConfig() }
    }

    Timer { interval: 250; repeat: true; running: root.initialized; onTriggered: root.updateCountdowns() }
    Clipboard { id: clipboard }

    // Context-menu actions act on the pinned timer. Date/time timers run on
    // their own, so they only offer Copy.
    PlasmaCore.Action {
        id: toggleAction
        text: root.toggleText(root.pinnedId)
        icon.name: root.toggleIcon(root.pinnedId)
        visible: root.pinnedIsDuration
        onTriggered: root.toggleTimer(root.pinnedId)
    }
    PlasmaCore.Action {
        id: stopAction
        text: i18n("Stop")
        icon.name: "media-playback-stop"
        visible: root.pinnedIsDuration
        enabled: root.hasActive(root.pinnedId)
        onTriggered: root.stopTimer(root.pinnedId)
    }
    PlasmaCore.Action {
        id: restartAction
        text: i18n("Restart")
        icon.name: "view-refresh"
        visible: root.pinnedIsDuration
        enabled: root.hasActive(root.pinnedId)
        onTriggered: root.startTimer(root.pinnedId)
    }
    PlasmaCore.Action {
        id: copyTimeAction
        text: i18n("Copy remaining time")
        icon.name: "edit-copy"
        enabled: root.hasActive(root.pinnedId)
        onTriggered: root.copyRemainingTime(root.pinnedId)
    }
    PlasmaCore.Action {
        id: stopAllAction
        text: i18n("Stop all timers")
        icon.name: "media-playback-stop"
        visible: root.durationTimerCount > 1
        enabled: root.anyDurationActive
        onTriggered: root.stopAllTimers()
    }

    MediaPlayer {
        id: finishSound
        audioOutput: AudioOutput {
            volume: 1.0
        }
    }
    KDE.Notification {
        id: finishNotification
        componentName: "plasma_workspace"
        eventId: "notification"
        iconName: "chronometer"
    }

    compactRepresentation: Component {
        Item {
            id: compactArea
            readonly property real compactMaxWidth: Kirigami.Units.gridUnit * 10
            readonly property real compactPadding: Kirigami.Units.largeSpacing * 2 + Kirigami.Units.smallSpacing * 2
            readonly property real compactContentWidth: Math.max(compactTitleMetrics.advanceWidth, compactTimerMetrics.advanceWidth)
            implicitWidth: Math.min(compactMaxWidth, compactContentWidth + compactPadding)
            implicitHeight: Math.max(Kirigami.Units.gridUnit * 3, compactLayout.implicitHeight + Kirigami.Units.smallSpacing * 2)
            Layout.minimumWidth: implicitWidth
            Layout.preferredWidth: implicitWidth

            TextMetrics {
                id: compactTitleMetrics
                font: compactTitleLabel.font
                text: compactTitleLabel.text
            }
            TextMetrics {
                id: compactTimerMetrics
                font: compactTimerLabel.font
                text: compactTimerLabel.text
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                enabled: !plasmoid.userConfiguring
                onClicked: root.expanded = !root.expanded
            }

            ColumnLayout {
                id: compactLayout
                anchors.fill: parent
                anchors.margins: Kirigami.Units.smallSpacing
                spacing: 0

                PlasmaComponents.Label {
                    id: compactTitleLabel
                    Layout.fillWidth: true
                    text: root.pinnedTimer ? root.displayTimerName(root.pinnedTimer) : i18n("Kountdown")
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    opacity: 0.8
                }
                PlasmaComponents.Label {
                    id: compactTimerLabel
                    Layout.fillWidth: true
                    text: root.pinnedTimer ? root.formatCompactRemaining(root.pinnedId) : i18n("No Timers")
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    font.bold: true
                    opacity: root.isPaused(root.pinnedId) ? 0.6 : 1
                }
            }
        }
    }

    fullRepresentation: Component {
        Item {
            id: fullView
            readonly property real chromeHeight: footer.implicitHeight + Kirigami.Units.largeSpacing * 2 + Kirigami.Units.smallSpacing
            implicitWidth: Kirigami.Units.gridUnit * 22
            implicitHeight: Math.min(Kirigami.Units.gridUnit * 30,
                                     Math.max(Kirigami.Units.gridUnit * 8, timerListView.contentHeight + chromeHeight))
            Layout.minimumWidth: Kirigami.Units.gridUnit * 18
            Layout.minimumHeight: Kirigami.Units.gridUnit * 8
            Layout.preferredWidth: implicitWidth
            Layout.preferredHeight: implicitHeight

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents.ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.timerList.length > 0

                    ListView {
                        id: timerListView
                        model: root.timerList
                        clip: true
                        spacing: 0
                        delegate: timerRow
                    }
                }

                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.timerList.length === 0
                    text: i18n("No timers yet. Add one in the settings.")
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    wrapMode: Text.WordWrap
                    opacity: 0.7
                }

                RowLayout {
                    id: footer
                    Layout.alignment: Qt.AlignHCenter
                    PlasmaComponents.Button {
                        text: i18n("Stop all")
                        icon.name: "media-playback-stop"
                        visible: stopAllAction.visible
                        enabled: stopAllAction.enabled
                        onClicked: root.stopAllTimers()
                    }
                    PlasmaComponents.Button {
                        text: root.timerList.length === 0 ? i18n("Add timer…") : i18n("Settings")
                        icon.name: root.timerList.length === 0 ? "list-add" : "configure"
                        onClicked: root.openSettingsDialog()
                    }
                }
            }

            Component {
                id: timerRow

                Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property var timer: modelData
                    readonly property bool active: root.hasActive(timer.id)
                    readonly property bool running: root.isRunning(timer.id)
                    readonly property bool paused: root.isPaused(timer.id)
                    readonly property bool finished: root.isFinished(timer.id)
                    readonly property bool isDuration: timer.mode === "duration"
                    width: ListView.view.width
                    implicitHeight: rowContent.implicitHeight + Kirigami.Units.largeSpacing * 2

                    Kirigami.Separator {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        visible: row.index > 0
                    }

                    ColumnLayout {
                        id: rowContent
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: Kirigami.Units.smallSpacing
                        anchors.rightMargin: Kirigami.Units.smallSpacing
                        spacing: Kirigami.Units.smallSpacing

                        // Name and controls
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing

                            Kirigami.Icon {
                                source: "pin"
                                visible: root.isPanel && row.timer.id === root.pinnedId && root.timerList.length > 1
                                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                Layout.preferredHeight: Kirigami.Units.iconSizes.small
                            }
                            PlasmaComponents.Label {
                                Layout.fillWidth: true
                                text: root.displayTimerName(row.timer)
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                            PlasmaComponents.ToolButton {
                                // Depends on row.running/paused/finished so it re-evaluates.
                                icon.name: row.running ? "media-playback-pause" : "media-playback-start"
                                text: row.running ? i18n("Pause") : (row.paused ? i18n("Resume") : (row.finished ? i18n("Restart") : i18n("Start")))
                                display: QQC2.AbstractButton.IconOnly
                                visible: row.isDuration
                                onClicked: root.toggleTimer(row.timer.id)
                                QQC2.ToolTip.text: text
                                QQC2.ToolTip.visible: hovered
                                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                            }
                            PlasmaComponents.ToolButton {
                                icon.name: "media-playback-stop"
                                text: i18n("Stop")
                                display: QQC2.AbstractButton.IconOnly
                                visible: row.isDuration
                                enabled: row.active
                                onClicked: root.stopTimer(row.timer.id)
                                QQC2.ToolTip.text: text
                                QQC2.ToolTip.visible: hovered
                                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                            }
                            PlasmaComponents.ToolButton {
                                icon.name: "view-refresh"
                                text: i18n("Restart")
                                display: QQC2.AbstractButton.IconOnly
                                visible: row.isDuration
                                enabled: row.active
                                onClicked: root.startTimer(row.timer.id)
                                QQC2.ToolTip.text: text
                                QQC2.ToolTip.visible: hovered
                                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                            }
                            PlasmaComponents.ToolButton {
                                icon.name: "edit-copy"
                                text: i18n("Copy remaining time")
                                display: QQC2.AbstractButton.IconOnly
                                enabled: row.active
                                onClicked: root.copyRemainingTime(row.timer.id)
                                QQC2.ToolTip.text: text
                                QQC2.ToolTip.visible: hovered
                                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                            }
                        }

                        // Remaining time
                        PlasmaComponents.Label {
                            Layout.fillWidth: true
                            text: row.active ? root.formatRemaining(row.timer.id) : root.formatIdle(row.timer)
                            font.bold: row.active
                            font.pixelSize: Kirigami.Units.gridUnit * 1.6
                            opacity: row.paused ? 0.6 : (row.active ? 1 : 0.5)
                            color: row.finished ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.textColor
                            elide: Text.ElideRight
                        }

                        // Target or duration
                        PlasmaComponents.Label {
                            Layout.fillWidth: true
                            text: row.paused ? i18n("Paused · %1", root.timerDetails(row.timer)) : root.timerDetails(row.timer)
                            font: Kirigami.Theme.smallFont
                            opacity: 0.7
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
