pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Widgets
import qs.Modules.DDash
import qs.Modules.Plugins
import "DateOnly.js" as DateOnly

DashCardComponent {
    id: root

    property bool showEventDetails: false
    property date selectedDate: systemClock.date
    property var selectedDateEvents: []
    readonly property bool hasEvents: selectedDateEvents && selectedDateEvents.length > 0
    readonly property bool canCreate: CalendarService.canCreateEvents

    property int eventsRevision: 0

    signal detailRequested(var eventData)
    signal editorRequested(var eventData, var initialDate)

    focusTarget: root
    blocksTabNavigation: showEventDetails
    activeFocusOnTab: interactive

    pad: Theme.spacingS

    readonly property bool holidaysEnabled: root.options.holidays === true
    readonly property bool localeIsRussian: root._detectRussianLocale()
    property var _xmlData: ({})
    property var _namesData: ({})
    property var _holidayRequested: ({})
    property var _nameRequested: ({})
    property var _xmlQueue: []
    property var _nameQueue: []
    property int _xmlActiveYear: 0
    property int _nameActiveYear: 0
    property int holidayRevision: 0

    onHolidaysEnabledChanged: {
        root.holidayRevision++;
        if (root.holidaysEnabled)
            Qt.callLater(root.syncHolidayYears);
    }

    function _detectRussianLocale() {
        const candidates = [];
        if (SessionData.timeLocale)
            candidates.push(SessionData.timeLocale);
        const lcTime = Quickshell.env("LC_TIME") || "";
        if (lcTime !== "")
            candidates.push(lcTime);
        const lcAll = Quickshell.env("LC_ALL") || "";
        if (lcAll !== "")
            candidates.push(lcAll);
        if (SessionData.locale)
            candidates.push(SessionData.locale);
        const lang = Quickshell.env("LANG") || "";
        if (lang !== "")
            candidates.push(lang);
        try {
            const loc = I18n.locale();
            if (loc && loc.name)
                candidates.push(loc.name);
        } catch (e) {}
        if (Qt.locale() && Qt.locale().name)
            candidates.push(Qt.locale().name);
        for (const candidate of candidates) {
            const normalized = String(candidate).toLowerCase();
            if (normalized.startsWith("ru_") || normalized.startsWith("ru-") || normalized === "ru" || normalized.includes("_ru"))
                return true;
        }
        return false;
    }

    function _ymd(date) {
        const y = date.getFullYear();
        const m = String(date.getMonth() + 1).padStart(2, "0");
        const d = String(date.getDate()).padStart(2, "0");
        return y + "-" + m + "-" + d;
    }

    function _dateFromYmd(ymd) {
        const parts = String(ymd || "").split("-");
        if (parts.length !== 3)
            return null;
        return new Date(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1, parseInt(parts[2], 10), 12);
    }

    function _formatMonthDay(ymd) {
        const date = root._dateFromYmd(ymd);
        if (!date)
            return ymd;
        return date.toLocaleDateString(I18n.locale(), "d MMMM");
    }

    function isLocaleWeekend(date) {
        const qtDay = ((date.getDay() + 6) % 7) + 1;
        return !Qt.locale().weekDays.includes(qtDay);
    }

    function syncHolidayYears() {
        if (!root.holidaysEnabled || !root.localeIsRussian || !calendarGrid)
            return;
        const firstDate = calendarGrid.dateAt(0);
        const lastDate = calendarGrid.dateAt(calendarGrid.columns * calendarGrid.rows - 1);
        const firstYear = firstDate.getFullYear();
        const lastYear = lastDate.getFullYear();
        for (let year = firstYear; year <= lastYear; year++)
            root.requestHolidayYear(year);
    }

    function requestHolidayYear(year) {
        if (!root.holidaysEnabled || !root.localeIsRussian)
            return;
        if (!root._xmlData[year] && !root._holidayRequested[year]) {
            root._holidayRequested[year] = true;
            root._xmlQueue.push(year);
            if (root._xmlActiveYear === 0)
                root._startNextXml();
        }
        if (!root._namesData[year] && !root._nameRequested[year]) {
            root._nameRequested[year] = true;
            root._nameQueue.push(year);
            if (root._nameActiveYear === 0)
                root._startNextNames();
        }
    }

    function _startNextXml() {
        if (root._xmlQueue.length === 0) {
            root._xmlActiveYear = 0;
            return;
        }
        const year = root._xmlQueue.shift();
        root._xmlActiveYear = year;
        xmlProcess.year = year;
        xmlProcess.output = "";
        xmlProcess.command = ["curl", "-fsSL", "--max-time", "20", "https://xmlcalendar.ru/data/ru/" + year + "/calendar.json"];
        xmlProcess.running = true;
    }

    function _startNextNames() {
        if (root._nameQueue.length === 0) {
            root._nameActiveYear = 0;
            return;
        }
        const year = root._nameQueue.shift();
        root._nameActiveYear = year;
        nagerProcess.year = year;
        nagerProcess.output = "";
        nagerProcess.command = ["curl", "-fsSL", "--max-time", "20", "https://date.nager.at/api/v3/PublicHolidays/" + year + "/RU"];
        nagerProcess.running = true;
    }

    function _yearMonthDay(year, monthDay) {
        const parts = String(monthDay || "").split(".");
        if (parts.length !== 2)
            return "";
        const month = parseInt(parts[0], 10);
        const day = parseInt(parts[1], 10);
        if (!month || !day)
            return "";
        return year + "-" + String(month).padStart(2, "0") + "-" + String(day).padStart(2, "0");
    }

    function _parseXmlCalendar(year, raw) {
        const parsed = JSON.parse(raw);
        const days = {};
        for (const monthInfo of (parsed.months || [])) {
            const month = parseInt(monthInfo.month, 10);
            if (!month)
                continue;
            const mm = String(month).padStart(2, "0");
            const tokens = String(monthInfo.days || "").split(",");
            for (let token of tokens) {
                token = token.trim();
                if (token === "")
                    continue;
                let shortened = false;
                let dayText = token;
                const suffix = token.slice(-1);
                if (suffix === "+") {
                    dayText = token.slice(0, -1);
                } else if (suffix === "*") {
                    shortened = true;
                    dayText = token.slice(0, -1);
                }
                const day = parseInt(dayText, 10);
                if (!day)
                    continue;
                const key = year + "-" + mm + "-" + String(day).padStart(2, "0");
                days[key] = {
                    "nonWorking": !shortened,
                    "shortened": shortened
                };
            }
        }
        const transfers = {};
        for (const transfer of (parsed.transitions || [])) {
            const fromYmd = root._yearMonthDay(year, transfer.from);
            const toYmd = root._yearMonthDay(year, transfer.to);
            if (fromYmd !== "" && toYmd !== "")
                transfers[toYmd] = fromYmd;
        }
        const next = Object.assign({}, root._xmlData);
        next[year] = {
            "days": days,
            "transfers": transfers
        };
        root._xmlData = next;
        root.holidayRevision++;
    }

    function _parseHolidayNames(year, raw) {
        const list = JSON.parse(raw);
        const names = {};
        if (Array.isArray(list)) {
            for (const item of list) {
                if (!item || !item.date)
                    continue;
                const name = item.localName || item.name || "";
                if (!name)
                    continue;
                if (names[item.date]) {
                    if (!names[item.date].includes(name))
                        names[item.date] += ", " + name;
                } else {
                    names[item.date] = name;
                }
            }
        }
        const next = Object.assign({}, root._namesData);
        next[year] = names;
        root._namesData = next;
        root.holidayRevision++;
    }

    function _holidayNameFor(year, ymd) {
        const yearNames = root._namesData[year];
        return yearNames ? (yearNames[ymd] ?? "") : "";
    }

    function dayInfoFor(date) {
        if (!root.holidaysEnabled || !root.localeIsRussian)
            return null;
        const ymd = root._ymd(date);
        const year = date.getFullYear();
        const weekend = root.isLocaleWeekend(date);
        const yearData = root._xmlData[year];
        const holidayName = root._holidayNameFor(year, ymd);

        if (!yearData) {
            return {
                "authoritative": false,
                "nonWorking": weekend || holidayName !== "",
                "shortened": false,
                "weekend": weekend,
                "holidayName": holidayName,
                "transferFrom": "",
                "tooltip": holidayName !== "" ? holidayName : (weekend ? "Выходной" : "")
            };
        }

        const dayEntry = yearData.days[ymd];
        const nonWorking = dayEntry ? dayEntry.nonWorking === true : false;
        const shortened = dayEntry ? dayEntry.shortened === true : false;
        const transferFrom = yearData.transfers[ymd] ?? "";
        let tooltip = "";
        if (nonWorking) {
            if (transferFrom !== "") {
                const sourceDateText = root._formatMonthDay(transferFrom);
                const sourceYear = parseInt(transferFrom.slice(0, 4), 10);
                const sourceName = root._holidayNameFor(sourceYear, transferFrom);
                const detail = sourceName !== ""
                    ? "Перенесённый выходной (за " + sourceDateText + " — " + sourceName + ")"
                    : "Перенесённый выходной (за " + sourceDateText + ")";
                tooltip = holidayName !== "" ? holidayName + "\n" + detail : detail;
            } else if (holidayName !== "") {
                tooltip = holidayName;
            } else if (!weekend) {
                tooltip = "Праздничный нерабочий день";
            } else {
                tooltip = "Выходной";
            }
        } else if (shortened) {
            tooltip = "Сокращённый рабочий день";
        } else if (weekend) {
            tooltip = "Рабочий день (перенос выходного)";
        }

        return {
            "authoritative": true,
            "nonWorking": nonWorking,
            "shortened": shortened,
            "weekend": weekend,
            "holidayName": holidayName,
            "transferFrom": transferFrom,
            "tooltip": tooltip
        };
    }

    function weekStartQt() {
        if (SettingsData.firstDayOfWeek >= 7 || SettingsData.firstDayOfWeek < 0)
            return Qt.locale().firstDayOfWeek;
        return SettingsData.firstDayOfWeek;
    }

    function weekStartJs() {
        return weekStartQt() % 7;
    }

    function startOfWeek(dateOnly) {
        const diff = (dateOnly.dayOfWeek() - weekStartJs() + 7) % 7;
        return dateOnly.addDays(-diff);
    }

    function endOfWeek(dateOnly) {
        const add = (weekStartJs() + 6 - dateOnly.dayOfWeek() + 7) % 7;
        return dateOnly.addDays(add);
    }

    function getWeekNumber(dateObj) {
        const weekStartDay = startOfWeek(DateOnly.fromDate(dateObj));
        const isoWeeks = weekStartJs() === 1;
        const yearTarget = weekStartDay.addDays(isoWeeks ? 3 : 6);
        const week1Start = startOfWeek(DateOnly.of(yearTarget.year, 0, isoWeeks ? 4 : 1));
        const diffDays = week1Start.daysUntil(weekStartDay);
        return Math.floor(diffDays / 7) + 1;
    }

    function eventColorsFor(date) {
        if (!CalendarService.calendarAvailable || !CalendarService.hasEventsForDate(date))
            return [];
        return CalendarService.getEventsForDate(date).map(event => event.color?.length ? event.color : Theme.primary);
    }

    function updateSelectedDateEvents() {
        const events = CalendarService.calendarAvailable ? CalendarService.getEventsForDate(selectedDate) : [];
        if (JSON.stringify(events) === JSON.stringify(selectedDateEvents))
            return;
        selectedDateEvents = events;
    }

    function loadEventsForMonth() {
        if (!CalendarService.calendarAvailable)
            return;
        const year = calendarGrid.displayDate.getFullYear();
        const month = calendarGrid.displayDate.getMonth();
        const startDate = startOfWeek(DateOnly.firstOfMonth(year, month)).addDays(-7);
        const endDate = endOfWeek(DateOnly.lastOfMonth(year, month)).addDays(7);
        CalendarService.loadEvents(startDate.toDate(), endDate.toDate());
    }

    function goToToday() {
        const now = systemClock.date;
        calendarGrid.selectedDate = now;
        calendarGrid.displayDate = now;
        root.selectedDate = now;
        loadEventsForMonth();
        root.syncHolidayYears();
    }

    function selectDay(dayDate) {
        calendarGrid.selectedDate = dayDate;
        root.selectedDate = dayDate;
    }

    function moveSelection(days) {
        const moved = DateOnly.fromDate(calendarGrid.selectedDate).addDays(days);
        const d = moved.toDate();
        selectDay(d);
        if (moved.month === calendarGrid.displayDate.getMonth() && moved.year === calendarGrid.displayDate.getFullYear())
            return;
        calendarGrid.displayDate = d;
        loadEventsForMonth();
        root.syncHolidayYears();
    }

    function shiftMonth(delta) {
        calendarGrid.displayDate = DateOnly.fromDate(calendarGrid.displayDate).addMonths(delta).toDate();
        loadEventsForMonth();
        root.syncHolidayYears();
    }

    function openEditor(eventData) {
        root.editorRequested(eventData, root.selectedDate);
    }

    function handleKeyEvent(event) {
        if (!interactive)
            return false;
        if (showEventDetails) {
            if (event.key !== Qt.Key_Escape)
                return false;
            showEventDetails = false;
            return true;
        }
        switch (event.key) {
        case Qt.Key_Left:
        case Qt.Key_H:
            moveSelection(I18n.isRtl ? 1 : -1);
            return true;
        case Qt.Key_Right:
        case Qt.Key_L:
            moveSelection(I18n.isRtl ? -1 : 1);
            return true;
        case Qt.Key_Up:
        case Qt.Key_K:
            moveSelection(-7);
            return true;
        case Qt.Key_Down:
        case Qt.Key_J:
            moveSelection(7);
            return true;
        case Qt.Key_PageUp:
            shiftMonth(-1);
            return true;
        case Qt.Key_PageDown:
            shiftMonth(1);
            return true;
        case Qt.Key_T:
            goToToday();
            return true;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            root.selectedDate = calendarGrid.selectedDate;
            showEventDetails = true;
            return true;
        }
        return false;
    }

    onSelectedDateChanged: updateSelectedDateEvents()

    onShowEventDetailsChanged: {
        if (showEventDetails) {
            taskInput.forceActiveFocus();
            return;
        }
        navFocusRequested();
    }

    Component.onCompleted: {
        loadEventsForMonth();
        updateSelectedDateEvents();
        root.syncHolidayYears();
    }

    Connections {
        target: CalendarService

        function onEventsByDateChanged() {
            root.eventsRevision++;
            root.updateSelectedDateEvents();
        }

        function onCalendarAvailableChanged() {
            if (CalendarService.calendarAvailable)
                root.loadEventsForMonth();
            root.updateSelectedDateEvents();
        }
    }

    Rectangle {
        id: dankWarning

        readonly property bool showWarning: CalendarService.dankNeedsLaunch ?? false

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        visible: showWarning
        height: showWarning ? Math.max(Theme.buttonHeightXS, warningRow.implicitHeight) + Theme.spacingXS * 2 : 0
        radius: Theme.cornerRadiusS
        color: Theme.foregroundColor(Theme.chipSurface, Theme.isFloatingWindow(root))

        Row {
            id: warningRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Theme.spacingS
            anchors.rightMargin: Theme.spacingS
            spacing: Theme.spacingS

            DIcon {
                name: "warning"
                size: Theme.iconSizeSmall
                color: Theme.warning
                anchors.verticalCenter: parent.verticalCenter
            }

            StyledText {
                width: parent.width - Theme.iconSizeSmall - Theme.spacingS - (launchButton.visible ? launchButton.width + Theme.spacingS : 0)
                anchors.verticalCenter: parent.verticalCenter
                text: CalendarService.dankBinaryExists ? I18n.tr("Dux Calendar isn't running") : I18n.tr("Dux Calendar isn't installed")
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceText
                wrapMode: Text.Wrap
            }

            DButton {
                id: launchButton
                anchors.verticalCenter: parent.verticalCenter
                visible: CalendarService.dankBinaryExists
                text: I18n.tr("Launch")
                buttonHeight: Theme.buttonHeightXS
                onClicked: CalendarService.launchDankCalendar()
            }
        }
    }

    Item {
        id: header

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: dankWarning.bottom
        anchors.topMargin: dankWarning.visible ? Theme.spacingS : 0
        height: DashMetrics.monthNavSize

        Item {
            anchors.fill: parent
            visible: !root.showEventDetails

            NavButton {
                anchors.left: parent.left
                iconName: I18n.isRtl ? "chevron_right" : "chevron_left"
                iconColor: Theme.onSurfaceVariant
                Accessible.name: I18n.tr("Previous")
                onClicked: root.shiftMonth(-1)
            }

            StyledText {
                anchors.centerIn: parent
                width: parent.width - DashMetrics.monthNavSize * 4
                text: calendarGrid.displayDate.toLocaleDateString(I18n.locale(), "MMMM yyyy")
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Theme.fontWeightMedium
                color: Theme.surfaceText
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }

            Row {
                anchors.right: parent.right

                NavButton {
                    readonly property bool isToday: {
                        const now = systemClock.date;
                        const disp = calendarGrid.displayDate;
                        const sel = calendarGrid.selectedDate;
                        return disp.getFullYear() === now.getFullYear() && disp.getMonth() === now.getMonth() && sel.toDateString() === now.toDateString();
                    }

                    iconName: "today"
                    enabled: !isToday
                    Accessible.name: I18n.tr("Today")
                    onClicked: root.goToToday()
                }

                NavButton {
                    iconName: I18n.isRtl ? "chevron_left" : "chevron_right"
                    iconColor: Theme.onSurfaceVariant
                    Accessible.name: I18n.tr("Next")
                    onClicked: root.shiftMonth(1)
                }
            }
        }

        Item {
            anchors.fill: parent
            visible: root.showEventDetails

            NavButton {
                anchors.left: parent.left
                iconName: I18n.isRtl ? "arrow_forward" : "arrow_back"
                onClicked: root.showEventDetails = false
            }

            StyledText {
                anchors.centerIn: parent
                width: parent.width - DashMetrics.monthNavSize * 2 - Theme.spacingS * 2
                text: {
                    const dateStr = Qt.formatDate(root.selectedDate, "MMM d");
                    if (!root.hasEvents)
                        return dateStr;
                    const count = root.selectedDateEvents.length;
                    const eventCount = count === 1 ? I18n.tr("1 task", "task count next to a date") : I18n.tr("%1 tasks", "task count next to a date, %1 is the number of tasks").arg(count);
                    return dateStr + " • " + eventCount;
                }
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Theme.fontWeightMedium
                color: Theme.surfaceText
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }

            NavButton {
                anchors.right: parent.right
                iconName: "add"
                visible: root.canCreate
                Accessible.name: I18n.tr("New event")
                onClicked: root.openEditor(null)
            }
        }
    }

    Item {
        id: body

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.topMargin: Theme.spacingS
        anchors.bottom: parent.bottom

        HolidayMonthGrid {
            id: calendarGrid

            anchors.fill: parent
            visible: !root.showEventDetails
            displayDate: systemClock.date
            selectedDate: systemClock.date
            today: systemClock.date
            firstDayOfWeek: root.weekStartJs()
            dayNames: {
                const days = [];
                const qtFirst = root.weekStartQt();
                for (let i = 0; i < 7; ++i)
                    days.push(I18n.locale().dayName(((qtFirst - 1 + i) % 7) + 1, Locale.ShortFormat));
                return days;
            }
            showWeekNumbers: SettingsData.showWeekNumber
            highlightWeekends: root.options.weekends === true
            holidayColor: Theme.error
            dayInfoFor: date => root.dayInfoFor(date)
            dataRevision: root.holidayRevision
            weekColumnWidth: DashMetrics.weekColumnWidth
            weekNumberFor: date => root.getWeekNumber(date)
            dotColorsFor: date => root.eventColorsFor(date)
            revision: root.eventsRevision
            interactive: root.interactive
            onDisplayDateChanged: root.syncHolidayYears()
            onDayClicked: date => {
                root.forceActiveFocus(Qt.MouseFocusReason);
                root.selectDay(date);
                root.showEventDetails = true;
            }
        }

        Column {
            anchors.fill: parent
            visible: root.showEventDetails
            spacing: Theme.spacingS

            DFlickable {
                id: flickableArea
                showScrollBar: false
                width: parent.width
                height: parent.height - taskInput.height - parent.spacing
                clip: true
                contentWidth: width
                contentHeight: listViewContainer.height
                interactive: listViewContainer.draggedItem === null

                Item {
                    id: listViewContainer

                    property var draggedItem: null
                    property bool orderChanged: false

                    width: parent.width
                    height: 0

                    function sortedItems() {
                        const items = [];
                        for (let i = 0; i < repeater.count; i++) {
                            const item = repeater.itemAt(i);
                            if (item)
                                items.push(item);
                        }
                        items.sort((a, b) => a.visualIndex - b.visualIndex);
                        return items;
                    }

                    function resetAndLayout() {
                        for (let i = 0; i < repeater.count; i++) {
                            const item = repeater.itemAt(i);
                            if (!item)
                                continue;
                            item.visualIndex = i;
                            item.isDragging = false;
                            item.isEditing = false;
                        }
                        updateLayout();
                    }

                    function updateLayout() {
                        const items = sortedItems();
                        let currentY = 0;
                        for (let i = 0; i < items.length; i++) {
                            if (!items[i].isDragging)
                                items[i].y = currentY;
                            currentY += items[i].height + Theme.groupedListGap;
                        }
                        listViewContainer.height = Math.max(0, currentY - Theme.groupedListGap);
                    }

                    function checkAndReorder(dragged) {
                        const items = sortedItems();
                        let swapped = false;

                        const targetY = index => {
                            let y = 0;
                            for (let i = 0; i < index; i++)
                                y += items[i].height + Theme.groupedListGap;
                            return y;
                        };

                        for (; ; ) {
                            const draggedIdx = items.indexOf(dragged);
                            if (draggedIdx < 0)
                                break;
                            let neighbour = null;
                            let neighbourIdx = -1;
                            if (draggedIdx > 0 && dragged.y < targetY(draggedIdx - 1) + items[draggedIdx - 1].height / 2)
                                neighbourIdx = draggedIdx - 1;
                            else if (draggedIdx < items.length - 1 && dragged.y + dragged.height > targetY(draggedIdx + 1) + items[draggedIdx + 1].height / 2)
                                neighbourIdx = draggedIdx + 1;
                            if (neighbourIdx < 0)
                                break;
                            neighbour = items[neighbourIdx];
                            const temp = dragged.visualIndex;
                            dragged.visualIndex = neighbour.visualIndex;
                            neighbour.visualIndex = temp;
                            items[draggedIdx] = neighbour;
                            items[neighbourIdx] = dragged;
                            listViewContainer.orderChanged = true;
                            swapped = true;
                        }

                        if (swapped)
                            updateLayout();
                    }

                    function saveNewOrder() {
                        if (!orderChanged)
                            return;
                        const orderedIds = sortedItems().map(item => item.taskId).filter(id => id.startsWith("task_")).map(id => id.replace("task_", ""));
                        if (orderedIds.length > 0)
                            CalendarService.reorderTasksForDate(root.selectedDate, orderedIds);
                        orderChanged = false;
                    }

                    Repeater {
                        id: repeater
                        model: root.selectedDateEvents

                        onModelChanged: Qt.callLater(listViewContainer.resetAndLayout)

                        delegate: EventRow {}
                    }
                }
            }

            DTextField {
                id: taskInput
                width: parent.width
                height: DashMetrics.taskInputHeight
                cornerRadius: Theme.fullRadius(width, height)
                font.pixelSize: Theme.fontSizeSmall
                leftIconName: "add_task"
                leftIconSize: Theme.iconSizeSmall
                placeholderText: I18n.tr("Add a task...", "placeholder in the new-task input field")
                hidePlaceholderOnFocus: false
                keyForwardTargets: [taskKeyHandler]

                onAccepted: {
                    const txt = text.trim();
                    if (txt === "")
                        return;
                    CalendarService.addTaskForDate(root.selectedDate, txt);
                    text = "";
                }

                Item {
                    id: taskKeyHandler

                    Keys.onEscapePressed: event => {
                        root.showEventDetails = false;
                        event.accepted = true;
                    }
                }
            }
        }
    }

    component NavButton: DActionButton {
        buttonSize: DashMetrics.monthNavSize
        iconSize: DashMetrics.monthNavIconSize
        iconColor: Theme.primary
    }

    component EventRow: Rectangle {
        id: taskItem

        required property int index
        required property var modelData

        property int visualIndex: index
        property bool isDragging: false
        property bool isEditing: false

        readonly property string taskId: modelData?.id ?? ""
        readonly property bool isLocalTask: taskId.startsWith("task_")
        readonly property bool isDankTask: taskId.startsWith("vtodo_")
        readonly property bool isTask: isLocalTask || isDankTask
        readonly property bool completed: isTask && !!modelData?.completed
        readonly property bool canModify: isLocalTask || (isDankTask && !!modelData && !modelData.readOnly)
        readonly property string quickUrl: {
            if (isTask || !modelData)
                return "";
            if (modelData.meetingUrl)
                return modelData.meetingUrl;
            const loc = (modelData.location || "").trim();
            if (/^https?:\/\/\S+$/i.test(loc))
                return loc;
            if (/^www\.\S+$/i.test(loc))
                return "https://" + loc;
            return modelData.url || "";
        }
        readonly property color baseAccent: (isLocalTask || !modelData?.color?.length) ? Theme.primary : modelData.color
        readonly property color accentColor: completed ? Theme.withAlpha(baseAccent, Theme.stateLayerDrag) : baseAccent
        readonly property real leadingWidth: Theme.spacingM + DashMetrics.eventAccentWidth + Theme.spacingM + (isLocalTask ? DashMetrics.eventActionSize + Theme.spacingXS : 0) + (isTask ? DashMetrics.eventActionSize + Theme.spacingXS : 0)
        readonly property real trailingWidth: {
            if (canModify)
                return DashMetrics.eventActionSize * 2 + Theme.spacingXS + Theme.spacingS * 2;
            if (quickUrl !== "")
                return DashMetrics.eventActionSize + Theme.spacingS * 2;
            return Theme.spacingS;
        }

        width: parent ? parent.width : 0
        height: Math.max(DashMetrics.eventRowMinHeight, eventContent.implicitHeight + Theme.spacingS * 2)
        radius: Theme.cornerRadiusS
        color: isDragging ? Theme.withAlpha(Theme.primary, Theme.stateLayerDrag) : Theme.foregroundColor(Theme.chipSurface, Theme.isFloatingWindow(root))
        z: isDragging ? 100 : visualIndex
        activeFocusOnTab: !!modelData && !isEditing && root.interactive

        function activate() {
            if (isTask && canModify) {
                CalendarService.toggleTask(taskId);
                return;
            }
            root.detailRequested(modelData);
        }

        Keys.onPressed: event => {
            if (!activeFocusOnTab)
                return;
            switch (event.key) {
            case Qt.Key_Space:
            case Qt.Key_Return:
            case Qt.Key_Enter:
                activate();
                event.accepted = true;
                break;
            }
        }

        StateLayer {
            cornerRadius: taskItem.radius
            stateColor: taskItem.accentColor
            disabled: !taskItem.modelData || taskItem.isEditing || !root.interactive
            onClicked: taskItem.activate()
        }

        FocusRing {}

        onIndexChanged: visualIndex = index

        onYChanged: {
            if (isDragging)
                listViewContainer.checkAndReorder(taskItem);
        }

        Behavior on y {
            enabled: !taskItem.isDragging && DashMetrics.animationsEnabled
            NumberAnimation {
                duration: Theme.expressiveDurations.expressiveFastSpatial
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.expressiveCurves.standard
            }
        }

        Component.onCompleted: {
            visualIndex = index;
            listViewContainer.updateLayout();
        }

        onHeightChanged: listViewContainer.updateLayout()

        onIsEditingChanged: {
            if (!isEditing)
                return;
            editInput.forceActiveFocus();
            editInput.selectAll();
        }

        function commitEdit() {
            const txt = editInput.text.trim();
            if (txt !== "" && taskItem.taskId !== "")
                CalendarService.editTask(taskItem.taskId, txt);
            taskItem.isEditing = false;
        }

        Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: Theme.spacingM
            anchors.verticalCenter: parent.verticalCenter
            width: DashMetrics.eventAccentWidth
            height: parent.height - Theme.spacingM * 2
            radius: Theme.fullRadius(width, height)
            color: taskItem.accentColor
        }

        DIcon {
            id: dragHandle
            anchors.left: parent.left
            anchors.leftMargin: Theme.spacingM + DashMetrics.eventAccentWidth + Theme.spacingM
            anchors.verticalCenter: parent.verticalCenter
            name: "drag_indicator"
            size: DashMetrics.eventActionIconSize
            color: dragMouseArea.containsMouse ? Theme.primary : Theme.onSurfaceVariant
            visible: taskItem.isLocalTask && !taskItem.isEditing

            MouseArea {
                id: dragMouseArea
                anchors.fill: parent
                anchors.margins: -Theme.spacingS
                hoverEnabled: true
                cursorShape: Qt.SizeAllCursor
                preventStealing: true
                drag.target: taskItem
                drag.axis: Drag.YAxis
                drag.minimumY: 0
                drag.maximumY: listViewContainer.height - taskItem.height

                onPressed: {
                    taskItem.isDragging = true;
                    listViewContainer.orderChanged = false;
                    listViewContainer.draggedItem = taskItem;
                }

                onReleased: {
                    taskItem.isDragging = false;
                    listViewContainer.draggedItem = null;
                    if (listViewContainer.orderChanged)
                        listViewContainer.saveNewOrder();
                    else
                        listViewContainer.updateLayout();
                }

                onCanceled: {
                    taskItem.isDragging = false;
                    listViewContainer.draggedItem = null;
                    listViewContainer.resetAndLayout();
                }
            }
        }

        DActionButton {
            anchors.left: parent.left
            anchors.leftMargin: Theme.spacingM + DashMetrics.eventAccentWidth + Theme.spacingM + (taskItem.isLocalTask && !taskItem.isEditing ? DashMetrics.eventActionSize + Theme.spacingXS : 0)
            anchors.verticalCenter: parent.verticalCenter
            buttonSize: DashMetrics.eventActionSize
            iconSize: DashMetrics.eventActionIconSize
            iconName: taskItem.completed ? "check_box" : "check_box_outline_blank"
            Accessible.name: taskItem.completed ? I18n.tr("Mark incomplete") : I18n.tr("Mark complete")
            iconColor: taskItem.completed ? Theme.primary : Theme.onSurfaceVariant
            visible: taskItem.isTask
            enabled: taskItem.canModify && !taskItem.isEditing
            onClicked: CalendarService.toggleTask(taskItem.taskId)
        }

        Column {
            id: eventContent

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: taskItem.leadingWidth
            anchors.rightMargin: taskItem.trailingWidth
            spacing: Theme.spacingXXS
            visible: !taskItem.isEditing

            StyledText {
                width: parent.width
                text: taskItem.modelData?.title ?? ""
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Theme.fontWeightMedium
                color: taskItem.completed ? Theme.onSurfaceVariant : Theme.surfaceText
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            StyledText {
                width: parent.width
                text: {
                    const data = taskItem.modelData;
                    if (!data)
                        return "";
                    const cal = data.calendar?.length ? " · " + data.calendar : "";
                    if (data.allDay)
                        return I18n.tr("All day", "calendar task with no specific time") + cal;
                    if (!data.start || !data.end)
                        return "";
                    const timeFormat = SettingsData.use24HourClock ? "HH:mm" : "h:mm AP";
                    const startTime = Qt.formatTime(data.start, timeFormat);
                    if (data.start.getTime() !== data.end.getTime())
                        return startTime + " – " + Qt.formatTime(data.end, timeFormat) + cal;
                    return startTime + cal;
                }
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.onSurfaceVariant
                visible: text !== "" && !taskItem.isLocalTask
            }
        }

        DTextField {
            id: editInput
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: taskItem.leadingWidth
            anchors.rightMargin: taskItem.trailingWidth
            anchors.verticalCenter: parent.verticalCenter
            height: DashMetrics.eventActionSize
            visible: taskItem.isEditing
            font.pixelSize: Theme.fontSizeSmall
            backgroundColor: "transparent"
            borderWidth: 0
            focusedBorderWidth: 0
            topPadding: 0
            bottomPadding: 0
            text: taskItem.modelData?.title ?? ""
            keyForwardTargets: [editKeyHandler]
            onAccepted: taskItem.commitEdit()

            Item {
                id: editKeyHandler

                Keys.onEscapePressed: event => {
                    taskItem.isEditing = false;
                    event.accepted = true;
                }
            }
        }

        DActionButton {
            anchors.right: parent.right
            anchors.rightMargin: Theme.spacingS
            anchors.verticalCenter: parent.verticalCenter
            buttonSize: DashMetrics.eventActionSize
            iconSize: DashMetrics.eventActionIconSize
            iconName: taskItem.modelData?.meetingUrl ? "videocam" : "link"
            iconColor: Theme.primary
            visible: taskItem.quickUrl !== "" && !taskItem.canModify
            tooltipText: taskItem.quickUrl
            tooltipSide: "left"
            onClicked: Qt.openUrlExternally(taskItem.quickUrl)
        }

        DActionButton {
            id: deleteButton
            anchors.right: parent.right
            anchors.rightMargin: Theme.spacingS
            anchors.verticalCenter: parent.verticalCenter
            buttonSize: DashMetrics.eventActionSize
            iconSize: DashMetrics.eventActionIconSize
            iconName: taskItem.isEditing ? "close" : "delete"
            Accessible.name: taskItem.isEditing ? I18n.tr("Cancel") : I18n.tr("Delete")
            iconColor: taskItem.isEditing ? Theme.onSurfaceVariant : Theme.error
            visible: taskItem.canModify
            onClicked: {
                if (taskItem.isEditing) {
                    taskItem.isEditing = false;
                    return;
                }
                if (taskItem.taskId !== "")
                    CalendarService.removeTask(taskItem.taskId);
            }
        }

        DActionButton {
            anchors.right: deleteButton.left
            anchors.rightMargin: Theme.spacingXS
            anchors.verticalCenter: parent.verticalCenter
            buttonSize: DashMetrics.eventActionSize
            iconSize: DashMetrics.eventActionIconSize
            iconName: taskItem.isEditing ? "check" : "edit"
            Accessible.name: taskItem.isEditing ? I18n.tr("Save") : I18n.tr("Edit")
            iconColor: taskItem.isEditing ? Theme.primary : Theme.onSurfaceVariant
            visible: taskItem.canModify
            onClicked: {
                if (taskItem.isEditing) {
                    taskItem.commitEdit();
                    return;
                }
                taskItem.isEditing = true;
            }
        }
    }

    Process {
        id: xmlProcess

        running: false
        command: []
        property int year: 0
        property string output: ""

        stdout: StdioCollector {
            onStreamFinished: xmlProcess.output = text || ""
        }
        stderr: StdioCollector {
            onStreamFinished: function() {}
        }
        onExited: exitCode => {
            const year = xmlProcess.year;
            const out = xmlProcess.output;
            xmlProcess.running = false;
            if (exitCode === 0 && out.trim() !== "") {
                try {
                    root._parseXmlCalendar(year, out);
                } catch (e) {}
            }
            root._xmlActiveYear = 0;
            root._startNextXml();
        }
    }

    Process {
        id: nagerProcess

        running: false
        command: []
        property int year: 0
        property string output: ""

        stdout: StdioCollector {
            onStreamFinished: nagerProcess.output = text || ""
        }
        stderr: StdioCollector {
            onStreamFinished: function() {}
        }
        onExited: exitCode => {
            const year = nagerProcess.year;
            const out = nagerProcess.output;
            nagerProcess.running = false;
            if (exitCode === 0 && out.trim() !== "") {
                try {
                    root._parseHolidayNames(year, out);
                } catch (e) {}
            }
            root._nameActiveYear = 0;
            root._startNextNames();
        }
    }

    SystemClock {
        id: systemClock
        enabled: root.live
        precision: SystemClock.Hours
    }

    Connections {
        target: SessionService

        function onSessionResumed() {
            if (!root.live)
                return;
            systemClock.enabled = false;
            systemClock.enabled = true;
        }
    }
}
