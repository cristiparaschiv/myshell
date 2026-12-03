import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications

// One notification: app icon + name + time, summary, body, optional image,
// action buttons. As a popup it times out (paused while hovered).
Rectangle {
    id: card

    required property var notification
    property var theme
    property var service                  // Notifications
    property bool popup: false
    signal timedOut()

    readonly property var n: notification
    readonly property var actionList: n ? n.actions.filter(a => a.identifier !== "default") : []
    readonly property var defaultAction: n ? n.actions.find(a => a.identifier === "default") : null

    width: 360
    implicitHeight: body.implicitHeight + 24
    radius: 16
    color: theme.glassStrong
    border.color: n && n.urgency === NotificationUrgency.Critical ? Qt.rgba(1, 0.5, 0.5, 0.6) : theme.glassBorder
    border.width: 1

    function iconSource() {
        if (!n) return "";
        const ic = n.appIcon || "";
        if (ic.startsWith("/")) return "file://" + ic;
        if (ic.startsWith("file:") || ic.startsWith("image:")) return ic;
        if (ic) { const p = Quickshell.iconPath(ic, true); if (p) return p; }
        const e = n.desktopEntry ? DesktopEntries.byId(n.desktopEntry) : null;
        if (e) { const p = Quickshell.iconPath(e.icon, true); if (p) return p; }
        return Quickshell.iconPath("dialog-information", true);
    }

    // Popup lifetime: app-provided timeout, else 6 s; critical stays.
    readonly property int timeoutMs: {
        if (!n) return 0;
        if (n.urgency === NotificationUrgency.Critical) return 0;
        const t = n.expireTimeout;
        return t > 0 ? (t < 100 ? t * 1000 : t) : 6000;
    }
    Timer {
        running: card.popup && card.timeoutMs > 0 && !hover.hovered
        interval: card.timeoutMs
        onTriggered: card.timedOut()
    }

    HoverHandler { id: hover }
    TapHandler {
        onTapped: {
            if (card.defaultAction) card.defaultAction.invoke();
            else if (card.popup) card.timedOut();
        }
    }

    Column {
        id: body
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
        spacing: 6

        // Header: icon, app, time, close.
        Item {
            width: parent.width
            height: 20
            IconImage {
                id: appIcon
                implicitSize: 18
                anchors.verticalCenter: parent.verticalCenter
                source: card.iconSource()
            }
            Text {
                anchors { left: appIcon.right; leftMargin: 8; verticalCenter: parent.verticalCenter; right: time.left; rightMargin: 8 }
                text: card.n ? (card.n.appName || "Notification") : ""
                elide: Text.ElideRight
                color: card.theme.textDim
                font { family: card.theme.font; pixelSize: 12; weight: Font.Medium }
            }
            Text {
                id: time
                anchors { right: close.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                text: card.n && card.service ? card.service.timeLabel(card.n) : ""
                color: card.theme.textDim
                font { family: card.theme.font; pixelSize: 11 }
            }
            Rectangle {
                id: close
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                width: 20; height: 20; radius: 10
                color: closeHover.hovered ? card.theme.hover : "transparent"
                opacity: hover.hovered ? 1 : 0
                Text {
                    anchors.centerIn: parent
                    text: "close"
                    color: card.theme.text
                    font { family: card.theme.iconFont; pixelSize: 14 }
                }
                HoverHandler { id: closeHover }
                TapHandler { onTapped: if (card.n) card.n.dismiss() }
            }
        }

        // Summary + body (+ image on the right).
        Item {
            width: parent.width
            implicitHeight: Math.max(texts.implicitHeight, image.visible ? image.height : 0)

            Column {
                id: texts
                anchors { left: parent.left; right: image.visible ? image.left : parent.right; rightMargin: image.visible ? 10 : 0 }
                spacing: 2
                Text {
                    width: parent.width
                    text: card.n ? card.n.summary : ""
                    color: card.theme.text
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    font { family: card.theme.font; pixelSize: 14; weight: Font.DemiBold }
                }
                Text {
                    width: parent.width
                    visible: text !== ""
                    text: card.n ? card.n.body : ""
                    textFormat: Text.StyledText
                    color: Qt.rgba(1, 1, 1, 0.82)
                    wrapMode: Text.Wrap
                    maximumLineCount: card.popup ? 4 : 8
                    elide: Text.ElideRight
                    linkColor: card.theme.accent
                    onLinkActivated: link => Qt.openUrlExternally(link)
                    font { family: card.theme.font; pixelSize: 13 }
                }
            }
            Image {
                id: image
                anchors { right: parent.right; top: parent.top }
                width: 48; height: 48
                visible: !!(card.n && card.n.image) && status === Image.Ready
                source: card.n && card.n.image ? card.n.image : ""
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(96, 96)
                layer.enabled: true
            }
        }

        // Actions.
        Row {
            visible: card.actionList.length > 0
            spacing: 6
            Repeater {
                model: card.actionList
                Rectangle {
                    required property var modelData
                    width: Math.max(80, label.implicitWidth + 24)
                    height: 28
                    radius: 8
                    color: actHover.hovered ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10)
                    Text {
                        id: label
                        anchors.centerIn: parent
                        text: modelData.text
                        color: card.theme.text
                        font { family: card.theme.font; pixelSize: 12; weight: Font.Medium }
                    }
                    HoverHandler { id: actHover }
                    TapHandler { onTapped: modelData.invoke() }
                }
            }
        }
    }
}
