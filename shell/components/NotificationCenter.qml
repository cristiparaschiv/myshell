import QtQuick
import Quickshell
import Quickshell.Wayland

// Notification center: opens from the clock. Calendar + notification history.
PopupWindow {
    id: nc

    property var theme
    property var service                  // Notifications

    function toggle(item) {
        if (visible) { visible = false; return; }
        anchor.item = item;
        shownMonth = new Date();
        visible = true;
    }

    anchor.edges: Edges.Bottom | Edges.Right
    anchor.gravity: Edges.Bottom | Edges.Left
    anchor.margins.top: 6
    grabFocus: true
    color: "transparent"
    implicitWidth: 384
    implicitHeight: Math.min(640, col.implicitHeight + 24)

    BackgroundEffect.blurRegion: Region { item: bg; radius: 20 }

    property date shownMonth: new Date()

    // Notifications grouped by app, newest group first (history is newest first).
    readonly property var groups: {
        const map = {}, order = [];
        for (const n of service.history) {
            const app = n.appName || "Notifications";
            if (!map[app]) { map[app] = { app, items: [] }; order.push(app); }
            map[app].items.push(n);
        }
        return order.map(a => map[a]);
    }
    property var expanded: ({})
    function toggleGroup(app) {
        const e = Object.assign({}, expanded);
        e[app] = !e[app];
        expanded = e;
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: 20
        color: nc.theme.glassStrong
        border.color: nc.theme.glassBorder
        border.width: 1

        Column {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 12

            // ---- calendar ------------------------------------------------
            Rectangle {
                width: parent.width
                height: cal.implicitHeight + 20
                radius: 14
                color: Qt.rgba(1, 1, 1, 0.06)

                Column {
                    id: cal
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                    spacing: 6

                    Item {
                        width: parent.width; height: 22
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Qt.formatDate(nc.shownMonth, "MMMM yyyy")
                            color: nc.theme.text
                            font { family: nc.theme.font; pixelSize: 14; weight: Font.DemiBold }
                        }
                        Row {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            Repeater {
                                model: [-1, 1]
                                Text {
                                    required property int modelData
                                    width: 24
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData < 0 ? "chevron_left" : "chevron_right"
                                    color: nc.theme.textDim
                                    font { family: nc.theme.iconFont; pixelSize: 18 }
                                    TapHandler {
                                        onTapped: {
                                            const d = new Date(nc.shownMonth);
                                            d.setDate(1);
                                            d.setMonth(d.getMonth() + modelData);
                                            nc.shownMonth = d;
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Grid {
                        id: grid
                        columns: 7
                        width: parent.width
                        readonly property real cell: width / 7
                        // Monday-first weeks.
                        readonly property var days: {
                            const first = new Date(nc.shownMonth.getFullYear(), nc.shownMonth.getMonth(), 1);
                            const offset = (first.getDay() + 6) % 7;
                            const start = new Date(first);
                            start.setDate(1 - offset);
                            const list = [];
                            for (let i = 0; i < 42; i++) {
                                const d = new Date(start);
                                d.setDate(start.getDate() + i);
                                list.push(d);
                            }
                            return list;
                        }

                        Repeater {
                            model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                            Text {
                                required property string modelData
                                width: grid.cell; height: 20
                                horizontalAlignment: Text.AlignHCenter
                                text: modelData
                                color: nc.theme.textDim
                                font { family: nc.theme.font; pixelSize: 11; weight: Font.DemiBold }
                            }
                        }
                        Repeater {
                            model: grid.days
                            Item {
                                required property var modelData
                                readonly property bool inMonth: modelData.getMonth() === nc.shownMonth.getMonth()
                                readonly property bool today: modelData.toDateString() === new Date().toDateString()
                                width: grid.cell; height: 28
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 26; height: 26; radius: 13
                                    color: parent.today ? nc.theme.accent : "transparent"
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.getDate()
                                    color: parent.today ? "#0b0e1c" : nc.theme.text
                                    opacity: parent.inMonth ? 1 : 0.3
                                    font { family: nc.theme.font; pixelSize: 12; weight: parent.today ? Font.DemiBold : Font.Normal }
                                }
                            }
                        }
                    }
                }
            }

            // ---- notifications -------------------------------------------------
            Item {
                width: parent.width; height: 22
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Notifications"
                    color: nc.theme.text
                    font { family: nc.theme.font; pixelSize: 14; weight: Font.DemiBold }
                }
                Text {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    visible: nc.service.history.length > 0
                    text: "Clear all"
                    color: clearHover.hovered ? nc.theme.text : nc.theme.textDim
                    font { family: nc.theme.font; pixelSize: 12; weight: Font.Medium }
                    HoverHandler { id: clearHover }
                    TapHandler { onTapped: nc.service.clearAll() }
                }
            }

            Text {
                visible: nc.service.history.length === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                topPadding: 8; bottomPadding: 16
                text: "No notifications"
                color: nc.theme.textDim
                font { family: nc.theme.font; pixelSize: 13 }
            }

            // Grouped by app: newest group first; each shows its newest card,
            // with a stacked edge hinting at more; click the header to expand.
            Flickable {
                visible: nc.service.history.length > 0
                width: parent.width
                height: Math.min(groupsCol.implicitHeight, 380)
                contentHeight: groupsCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: groupsCol
                    width: parent.width
                    spacing: 12
                    Repeater {
                        model: nc.groups
                        Column {
                            id: grp
                            required property var modelData
                            readonly property bool expanded: !!nc.expanded[modelData.app]
                            width: groupsCol.width
                            spacing: 6

                            Item {
                                width: parent.width; height: 22
                                Text {
                                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                    text: grp.modelData.app + (grp.modelData.items.length > 1 ? "  ·  " + grp.modelData.items.length : "")
                                    color: nc.theme.textDim
                                    font { family: nc.theme.font; pixelSize: 12; weight: Font.DemiBold }
                                }
                                Row {
                                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                    spacing: 10
                                    Text {
                                        visible: grp.modelData.items.length > 1
                                        text: grp.expanded ? "Show less" : "Show all"
                                        color: sl.hovered ? nc.theme.text : nc.theme.accent
                                        font { family: nc.theme.font; pixelSize: 11; weight: Font.Medium }
                                        HoverHandler { id: sl }
                                        TapHandler { onTapped: nc.toggleGroup(grp.modelData.app) }
                                    }
                                    Text {
                                        text: "close"
                                        color: cg.hovered ? nc.theme.text : nc.theme.textDim
                                        font { family: nc.theme.iconFont; pixelSize: 15 }
                                        HoverHandler { id: cg }
                                        TapHandler { onTapped: { for (const n of grp.modelData.items.slice()) n.dismiss(); } }
                                    }
                                }
                            }

                            Item {
                                width: parent.width
                                height: stack.implicitHeight + (!grp.expanded && grp.modelData.items.length > 1 ? 8 : 0)
                                // Card edges peeking out below the newest card (collapsed).
                                Repeater {
                                    model: !grp.expanded ? Math.min(2, grp.modelData.items.length - 1) : 0
                                    Rectangle {
                                        required property int index
                                        x: 10 * (index + 1); width: parent.width - 20 * (index + 1)
                                        y: stack.implicitHeight - 12 + 4 * (index + 1)
                                        height: 14; radius: 10
                                        color: Qt.rgba(1, 1, 1, 0.05 - 0.015 * index)
                                        border.color: Qt.rgba(1, 1, 1, 0.06)
                                        z: -1 - index
                                    }
                                }
                                Column {
                                    id: stack
                                    width: parent.width
                                    spacing: 8
                                    Repeater {
                                        model: grp.expanded ? grp.modelData.items : grp.modelData.items.slice(0, 1)
                                        NotificationCard {
                                            required property var modelData
                                            width: stack.width
                                            notification: modelData
                                            theme: nc.theme
                                            service: nc.service
                                            color: Qt.rgba(0.12, 0.13, 0.21, 1)
                                        }
                                    }
                                }
                                TapHandler {
                                    enabled: !grp.expanded && grp.modelData.items.length > 1
                                    gesturePolicy: TapHandler.ReleaseWithinBounds
                                    onTapped: nc.toggleGroup(grp.modelData.app)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
