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
    property bool syncingTargetControls: false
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
    function setField(role, value) {
        if (loadingEditor || !hasSelection) return
        timerModel.setProperty(timerListView.currentIndex, role, value)
        serialize()
    }

    // ---- Formatting ---------------------------------------------------------

    function twoDigits(value) { return Utils.twoDigits(value) }
    function daysInMonth(year, month) { return new Date(year, month, 0).getDate() }
    function parseDateOrNow(value) {
        var ms = Utils.parseDateTime(value)
        return ms > 0 ? new Date(ms) : new Date()
    }
    function displayName(name) {
        var trimmed = String(name || "").trim()
        return trimmed !== "" ? trimmed : i18n("Timer")
    }
    function summary(mode, targetDateTime, h, m, s) {
        if (mode === "datetime") return targetDateTime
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
            durationHours.value = it.durationHours
            durationMinutes.value = it.durationMinutes
            durationSeconds.value = it.durationSeconds
            targetDateTime.text = it.targetDateTime
            syncControlsFromTarget()
        } else {
            selectedId = ""
        }
        loadingEditor = false
    }
    function setTarget(date) {
        targetDateTime.text = Utils.formatDateTime(date)
        setField("targetDateTime", targetDateTime.text)
    }
    function syncControlsFromTarget() {
        var date = parseDateOrNow(targetDateTime.text)
        syncingTargetControls = true
        yearSpin.value = date.getFullYear()
        monthSpin.value = date.getMonth() + 1
        daySpin.to = daysInMonth(yearSpin.value, monthSpin.value)
        daySpin.value = Math.min(date.getDate(), daySpin.to)
        hourSpin.value = date.getHours()
        minuteSpin.value = date.getMinutes()
        secondSpin.value = date.getSeconds()
        syncingTargetControls = false
    }
    function syncTargetFromControls() {
        if (syncingTargetControls) return
        var maxDay = daysInMonth(yearSpin.value, monthSpin.value)
        daySpin.to = maxDay
        if (daySpin.value > maxDay) daySpin.value = maxDay
        setTarget(new Date(yearSpin.value, monthSpin.value - 1, daySpin.value, hourSpin.value, minuteSpin.value, secondSpin.value))
    }
    function adjustTarget(seconds) {
        var date = parseDateOrNow(targetDateTime.text)
        setTarget(new Date(date.getTime() + seconds * 1000))
        syncControlsFromTarget()
    }
    function ensureTargetDateTimeValue() {
        if (Utils.parseDateTime(targetDateTime.text) > 0) return
        var inOneHour = new Date(Date.now() + 3600 * 1000)
        inOneHour.setMinutes(0, 0, 0)
        setTarget(inOneHour)
        syncControlsFromTarget()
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

            QQC2.TextField {
                id: targetDateTime
                visible: root.selectedMode === "datetime"
                Kirigami.FormData.label: i18n("Target:")
                readOnly: true
                placeholderText: "2026-12-31 23:59:00"
            }

            RowLayout {
                visible: root.selectedMode === "datetime"
                Kirigami.FormData.label: i18n("Date:")
                QQC2.SpinBox {
                    id: yearSpin
                    Accessible.name: i18n("Year")
                    from: 1970
                    to: 9999
                    textFromValue: (value, locale) => String(value)
                    onValueModified: root.syncTargetFromControls()
                }
                QQC2.SpinBox {
                    id: monthSpin
                    Accessible.name: i18n("Month")
                    from: 1
                    to: 12
                    onValueModified: root.syncTargetFromControls()
                }
                QQC2.SpinBox {
                    id: daySpin
                    Accessible.name: i18n("Day")
                    from: 1
                    to: 31
                    onValueModified: root.syncTargetFromControls()
                }
            }

            RowLayout {
                visible: root.selectedMode === "datetime"
                Kirigami.FormData.label: i18n("Time:")
                QQC2.SpinBox {
                    id: hourSpin
                    Accessible.name: i18n("Hour")
                    from: 0
                    to: 23
                    onValueModified: root.syncTargetFromControls()
                }
                QQC2.SpinBox {
                    id: minuteSpin
                    Accessible.name: i18n("Minute")
                    from: 0
                    to: 59
                    onValueModified: root.syncTargetFromControls()
                }
                QQC2.SpinBox {
                    id: secondSpin
                    Accessible.name: i18n("Second")
                    from: 0
                    to: 59
                    onValueModified: root.syncTargetFromControls()
                }
            }

            RowLayout {
                visible: root.selectedMode === "datetime"
                Kirigami.FormData.label: i18n("Adjust:")
                QQC2.Button {
                    text: i18n("Now")
                    onClicked: {
                        root.setTarget(new Date())
                        root.syncControlsFromTarget()
                    }
                }
                QQC2.Button {
                    text: i18n("-1 hour")
                    onClicked: root.adjustTarget(-3600)
                }
                QQC2.Button {
                    text: i18n("+1 hour")
                    onClicked: root.adjustTarget(3600)
                }
                QQC2.Button {
                    text: i18n("-1 min")
                    onClicked: root.adjustTarget(-60)
                }
                QQC2.Button {
                    text: i18n("+1 min")
                    onClicked: root.adjustTarget(60)
                }
            }

            QQC2.SpinBox {
                id: durationHours
                visible: root.selectedMode === "duration"
                Kirigami.FormData.label: i18n("Hours:")
                from: 0
                to: 999999
                onValueModified: root.setField("durationHours", value)
            }
            QQC2.SpinBox {
                id: durationMinutes
                visible: root.selectedMode === "duration"
                Kirigami.FormData.label: i18n("Minutes:")
                from: 0
                to: 59
                onValueModified: root.setField("durationMinutes", value)
            }
            QQC2.SpinBox {
                id: durationSeconds
                visible: root.selectedMode === "duration"
                Kirigami.FormData.label: i18n("Seconds:")
                from: 0
                to: 59
                onValueModified: root.setField("durationSeconds", value)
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
