import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

import "../code/timerutils.js" as Utils

KCM.SimpleKCM {
    id: root
    property string cfg_timers
    property string cfg_pinnedTimerId

    property bool loadingEditor: false
    property real now: Date.now()
    property string selectedId: ""
    property string selectedMode: "duration"
    readonly property bool hasSelection: timerListView.currentIndex >= 0 && timerListView.currentIndex < timerModel.count
    property int modelRevision: 0
    readonly property string effectivePinnedId: resolvePinnedId(modelRevision, timerModel.count, cfg_pinnedTimerId)

    // ---- Model <-> config ---------------------------------------------------

    function serialize() {
        var list = []
        for (var i = 0; i < timerModel.count; ++i) {
            var it = timerModel.get(i)
            list.push(Utils.normalizeTimer({
                id: it.timerId,
                name: it.timerName,
                mode: it.mode,
                targetDateTime: it.targetDateTime,
                durationHours: it.durationHours,
                durationMinutes: it.durationMinutes,
                durationSeconds: it.durationSeconds
            }))
        }
        cfg_timers = JSON.stringify(list)
        modelRevision++
    }
    function appendTimer(timer) {
        timerModel.append({
            timerId: timer.id,
            timerName: timer.name,
            mode: timer.mode,
            targetDateTime: timer.targetDateTime,
            durationHours: timer.durationHours,
            durationMinutes: timer.durationMinutes,
            durationSeconds: timer.durationSeconds
        })
    }
    function resolvePinnedId(revision, count, wantedId) {
        if (count === 0) return ""
        for (var i = 0; i < count; ++i) if (timerModel.get(i).timerId === wantedId) return wantedId
        return timerModel.get(0).timerId
    }
    function setFields(values) {
        if (loadingEditor || !hasSelection) return
        for (var role in values) timerModel.setProperty(timerListView.currentIndex, role, values[role])
        serialize()
    }
    function setField(role, value) {
        if (loadingEditor || !hasSelection) return
        timerModel.setProperty(timerListView.currentIndex, role, value)
        serialize()
    }

    // ---- Formatting ---------------------------------------------------------

    function twoDigits(value) { return Utils.twoDigits(value) }
    function displayName(name) {
        var trimmed = String(name || "").trim()
        return trimmed !== "" ? trimmed : i18n("Timer")
    }
    function summary(mode, targetDateTime, h, m, s) {
        if (mode === "datetime") {
            var ms = Utils.parseDateTime(targetDateTime)
            return ms > 0 ? Utils.formatDateTimeShort(new Date(ms)) : targetDateTime
        }
        var r = ""
        if (h > 0) r = i18n("%1 h", h)
        if (m > 0) r += (r ? " " : "") + i18n("%1 min", m)
        if (s > 0 || r === "") r += (r ? " " : "") + i18n("%1 s", s)
        return r
    }

    // ---- Editor -------------------------------------------------------------

    function loadEditor() {
        loadingEditor = true
        if (hasSelection) {
            var it = timerModel.get(timerListView.currentIndex)
            selectedId = it.timerId
            selectedMode = it.mode === "datetime" ? "datetime" : "duration"
            timerName.text = it.timerName
            modeCombo.currentIndex = selectedMode === "datetime" ? 1 : 0
            durationField.text = Utils.formatDurationInput(it.durationHours, it.durationMinutes, it.durationSeconds)
            var targetMs = Utils.parseDateTime(it.targetDateTime)
            targetField.text = targetMs > 0 ? Utils.formatDateTimeShort(new Date(targetMs)) : it.targetDateTime
        } else {
            selectedId = ""
        }
        loadingEditor = false
    }
    // Stores a target picked with the buttons and shows it in the field.
    function setTarget(date) {
        targetField.text = Utils.formatDateTimeShort(date)
        setField("targetDateTime", Utils.formatDateTime(date))
    }
    // Stores what was typed when it parses; an invalid entry is not saved.
    function commitTypedTarget() {
        var ms = Utils.parseTargetInput(targetField.text, Date.now())
        if (ms > 0) setField("targetDateTime", Utils.formatDateTime(new Date(ms)))
    }
    function adjustTarget(seconds) {
        var ms = Utils.parseTargetInput(targetField.text, Date.now())
        setTarget(new Date((ms > 0 ? ms : Date.now()) + seconds * 1000))
    }
    function ensureTargetDateTimeValue() {
        if (Utils.parseTargetInput(targetField.text, Date.now()) > 0) return
        var inOneHour = new Date(Date.now() + 3600 * 1000)
        inOneHour.setMinutes(0, 0, 0)
        setTarget(inOneHour)
    }
    // Stores a typed duration when it parses; an invalid entry is not saved.
    // Parses the text directly: in onTextEdited the field's bindings still hold
    // the value from before the keystroke.
    function isValidDuration(seconds) { return seconds > 0 && seconds < 999999 * 3600 }
    function commitTypedDuration() {
        var t = Utils.parseDurationInput(durationField.text)
        if (!isValidDuration(t)) return
        setFields({ durationHours: Math.floor(t / 3600), durationMinutes: Math.floor(t % 3600 / 60), durationSeconds: t % 60 })
    }
    function humanDuration(totalSeconds) {
        var days = Math.floor(totalSeconds / 86400), hours = Math.floor(totalSeconds % 86400 / 3600)
        var minutes = Math.floor(totalSeconds % 3600 / 60), seconds = totalSeconds % 60, parts = []
        if (days > 0) parts.push(i18np("%1 day", "%1 days", days))
        if (hours > 0) parts.push(i18np("%1 hour", "%1 hours", hours))
        if (minutes > 0) parts.push(i18np("%1 minute", "%1 minutes", minutes))
        if (seconds > 0) parts.push(i18np("%1 second", "%1 seconds", seconds))
        return parts.join(", ")
    }
    function relativeText(targetMs, nowMs) {
        var diff = Math.abs(targetMs - nowMs)
        var days = Math.floor(diff / 86400000), hours = Math.floor(diff % 86400000 / 3600000), minutes = Math.floor(diff % 3600000 / 60000)
        var parts = []
        if (days > 0) parts.push(i18np("%1 day", "%1 days", days))
        if (hours > 0) parts.push(i18np("%1 hour", "%1 hours", hours))
        if (days === 0 && minutes > 0) parts.push(i18np("%1 minute", "%1 minutes", minutes))
        if (parts.length === 0) return targetMs >= nowMs ? i18n("in less than a minute") : i18n("just now")
        return targetMs >= nowMs ? i18n("in %1", parts.join(", ")) : i18n("%1 ago", parts.join(", "))
    }
    function targetHint(text, nowMs) {
        var ms = Utils.parseTargetInput(text, nowMs)
        if (ms <= 0) return i18n("Try 2026-12-31 20:00, 31.12., 20:00, tomorrow 9:00 or +2h")
        var date = new Date(ms)
        return date.toLocaleDateString(Qt.locale(), Locale.LongFormat) + ", "
            + date.toLocaleTimeString(Qt.locale(), Locale.ShortFormat) + " · " + relativeText(ms, nowMs)
    }

    // ---- List actions -------------------------------------------------------

    function addTimer() {
        appendTimer(Utils.normalizeTimer({ mode: "duration", durationMinutes: 5 }))
        timerListView.currentIndex = timerModel.count - 1
        serialize()
        timerName.forceActiveFocus()
    }
    function removeSelected() {
        if (!hasSelection) return
        var index = timerListView.currentIndex
        if (timerModel.get(index).timerId === cfg_pinnedTimerId) cfg_pinnedTimerId = ""
        timerModel.remove(index)
        timerListView.currentIndex = Math.min(index, timerModel.count - 1)
        loadEditor()
        serialize()
    }
    function moveSelected(delta) {
        var from = timerListView.currentIndex, to = from + delta
        if (!hasSelection || to < 0 || to >= timerModel.count) return
        timerModel.move(from, to, 1)
        timerListView.currentIndex = to
        serialize()
    }

    ListModel { id: timerModel }
    Timer {
        interval: 30000
        repeat: true
        running: root.selectedMode === "datetime"
        onTriggered: root.now = Date.now()
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            QQC2.ScrollView {
                Layout.fillWidth: true
                Layout.minimumWidth: Kirigami.Units.gridUnit * 14
                Layout.preferredHeight: Kirigami.Units.gridUnit * 10
                Component.onCompleted: {
                    if (background) background.visible = true
                }

                ListView {
                    id: timerListView
                    clip: true
                    model: timerModel
                    currentIndex: -1
                    onCurrentIndexChanged: root.loadEditor()

                    delegate: QQC2.ItemDelegate {
                        id: delegate
                        required property int index
                        required property string timerId
                        required property string timerName
                        required property string mode
                        required property string targetDateTime
                        required property int durationHours
                        required property int durationMinutes
                        required property int durationSeconds
                        width: ListView.view.width
                        highlighted: ListView.isCurrentItem
                        onClicked: timerListView.currentIndex = index

                        contentItem: RowLayout {
                            spacing: Kirigami.Units.smallSpacing
                            Kirigami.Icon {
                                source: delegate.timerId === root.effectivePinnedId ? "pin" : (delegate.mode === "datetime" ? "view-calendar" : "chronometer")
                                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                Layout.preferredHeight: Kirigami.Units.iconSizes.small
                            }
                            QQC2.Label {
                                Layout.fillWidth: true
                                text: root.displayName(delegate.timerName)
                                elide: Text.ElideRight
                            }
                            QQC2.Label {
                                text: root.summary(delegate.mode, delegate.targetDateTime, delegate.durationHours, delegate.durationMinutes, delegate.durationSeconds)
                                opacity: 0.7
                            }
                        }
                    }

                    Kirigami.PlaceholderMessage {
                        parent: timerListView
                        anchors.centerIn: parent
                        width: parent.width - Kirigami.Units.gridUnit * 2
                        visible: timerModel.count === 0
                        text: i18n("No timers")
                        explanation: i18n("Click “Add” to create a countdown.")
                    }
                }
            }

            ColumnLayout {
                Layout.alignment: Qt.AlignTop
                Layout.fillWidth: false
                spacing: Kirigami.Units.smallSpacing
                QQC2.Button {
                    Layout.fillWidth: true
                    text: i18n("Add")
                    icon.name: "list-add"
                    onClicked: root.addTimer()
                }
                QQC2.Button {
                    Layout.fillWidth: true
                    text: i18n("Remove")
                    icon.name: "list-remove"
                    enabled: root.hasSelection
                    onClicked: root.removeSelected()
                }
                QQC2.Button {
                    Layout.fillWidth: true
                    text: i18n("Move Up")
                    icon.name: "go-up"
                    enabled: root.hasSelection && timerListView.currentIndex > 0
                    onClicked: root.moveSelected(-1)
                }
                QQC2.Button {
                    Layout.fillWidth: true
                    text: i18n("Move Down")
                    icon.name: "go-down"
                    enabled: root.hasSelection && timerListView.currentIndex < timerModel.count - 1
                    onClicked: root.moveSelected(1)
                }
                QQC2.Button {
                    Layout.fillWidth: true
                    text: i18n("Show in Panel")
                    icon.name: "pin"
                    enabled: root.hasSelection && root.selectedId !== root.effectivePinnedId
                    onClicked: root.cfg_pinnedTimerId = root.selectedId
                    QQC2.ToolTip.text: i18n("Show this timer when the widget is in a panel")
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                }
            }
        }

        Kirigami.FormLayout {
            Layout.fillWidth: true
            visible: root.hasSelection

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Selected Timer")
            }

            QQC2.TextField {
                id: timerName
                Kirigami.FormData.label: i18n("Name:")
                placeholderText: i18n("Timer")
                onTextEdited: root.setField("timerName", text)
            }

            QQC2.ComboBox {
                id: modeCombo
                Kirigami.FormData.label: i18n("Countdown type:")
                textRole: "label"
                model: [
                    { label: i18n("Duration"), name: "duration" },
                    { label: i18n("Date and time"), name: "datetime" }
                ]
                onActivated: index => {
                    root.selectedMode = model[index].name
                    root.setField("mode", root.selectedMode)
                    if (root.selectedMode === "datetime") root.ensureTargetDateTimeValue()
                }
            }

            ColumnLayout {
                visible: root.selectedMode === "datetime"
                Kirigami.FormData.label: i18n("Target:")
                Kirigami.FormData.buddyFor: targetField
                spacing: Kirigami.Units.smallSpacing

                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.TextField {
                        id: targetField
                        readonly property bool valid: Utils.parseTargetInput(text, root.now) > 0
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                        placeholderText: "2026-12-31 23:59"
                        onTextEdited: root.commitTypedTarget()
                        onEditingFinished: {
                            var ms = Utils.parseTargetInput(text, Date.now())
                            if (ms > 0) text = Utils.formatDateTimeShort(new Date(ms))
                        }
                    }
                    QQC2.Button {
                        text: i18n("Now")
                        icon.name: "clock"
                        onClicked: root.setTarget(new Date())
                    }
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    text: root.targetHint(targetField.text, root.now)
                    color: targetField.valid ? Kirigami.Theme.textColor : Kirigami.Theme.negativeTextColor
                    opacity: targetField.valid ? 0.7 : 1
                    font: Kirigami.Theme.smallFont
                    wrapMode: Text.WordWrap
                }
            }

            RowLayout {
                visible: root.selectedMode === "datetime"
                Kirigami.FormData.label: i18n("Adjust:")
                spacing: Kirigami.Units.smallSpacing

                Repeater {
                    model: [
                        { label: i18n("−1 d"), seconds: -86400 },
                        { label: i18n("−1 h"), seconds: -3600 },
                        { label: i18n("−1 min"), seconds: -60 }
                    ]
                    QQC2.Button {
                        required property var modelData
                        text: modelData.label
                        onClicked: root.adjustTarget(modelData.seconds)
                    }
                }
                Item { Layout.preferredWidth: Kirigami.Units.largeSpacing }
                Repeater {
                    model: [
                        { label: i18n("+1 min"), seconds: 60 },
                        { label: i18n("+1 h"), seconds: 3600 },
                        { label: i18n("+1 d"), seconds: 86400 }
                    ]
                    QQC2.Button {
                        required property var modelData
                        text: modelData.label
                        onClicked: root.adjustTarget(modelData.seconds)
                    }
                }
            }

            ColumnLayout {
                visible: root.selectedMode === "duration"
                Kirigami.FormData.label: i18n("Duration:")
                Kirigami.FormData.buddyFor: durationField
                spacing: Kirigami.Units.smallSpacing

                QQC2.TextField {
                    id: durationField
                    readonly property int parsedSeconds: Utils.parseDurationInput(text)
                    readonly property bool valid: root.isValidDuration(parsedSeconds)
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                    placeholderText: "00:05:00"
                    onTextEdited: root.commitTypedDuration()
                    onEditingFinished: {
                        root.commitTypedDuration()
                        var t = Utils.parseDurationInput(text)
                        if (!root.isValidDuration(t)) return
                        text = Utils.formatDurationInput(Math.floor(t / 3600), Math.floor(t % 3600 / 60), t % 60)
                    }
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    text: durationField.valid ? root.humanDuration(durationField.parsedSeconds)
                        : (durationField.parsedSeconds === 0 ? i18n("The duration must be longer than zero")
                                                             : i18n("Try 00:05:00, 5:00, 90m or 1h 30m"))
                    color: durationField.valid ? Kirigami.Theme.textColor : Kirigami.Theme.negativeTextColor
                    opacity: durationField.valid ? 0.7 : 1
                    font: Kirigami.Theme.smallFont
                    wrapMode: Text.WordWrap
                }
            }
        }
    }

    Component.onCompleted: {
        var timers = Utils.parseTimers(cfg_timers)
        for (var i = 0; i < timers.length; ++i) appendTimer(timers[i])
        var start = 0
        for (var j = 0; j < timers.length; ++j) if (timers[j].id === cfg_pinnedTimerId) start = j
        timerListView.currentIndex = timers.length > 0 ? start : -1
        loadEditor()
    }
}
