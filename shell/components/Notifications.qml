import QtQuick
import Quickshell
import Quickshell.Services.Notifications

// Notification daemon (org.freedesktop.Notifications) + popup queue.
// `history` is everything not yet dismissed (newest first); `popups` is the
// subset currently shown as banners.
Item {
    id: root

    property bool dnd: false
    property var popups: []
    property var receivedAt: ({})           // notification id -> ms
    readonly property var history: server.trackedNotifications.values.slice().reverse()
    // Popups still alive (dismissed notifications are destroyed by the server).
    readonly property var activePopups: popups.filter(p => p && server.trackedNotifications.values.includes(p))

    function showPopup(n) {
        if (dnd && n.urgency !== NotificationUrgency.Critical) return;
        popups = popups.filter(p => p && p !== n).concat([n]);
    }
    function hidePopup(n) { popups = popups.filter(p => p && p !== n); }
    function clearAll() {
        for (const n of server.trackedNotifications.values.slice()) n.dismiss();
        popups = [];
    }
    function timeLabel(n) {
        const t = receivedAt[n.id];
        if (!t) return "";
        const m = Math.floor((Date.now() - t) / 60000);
        if (m < 1) return "now";
        if (m < 60) return m + "m";
        const h = Math.floor(m / 60);
        return h < 24 ? h + "h" : Math.floor(h / 24) + "d";
    }

    NotificationServer {
        id: server
        actionsSupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        imageSupported: true
        persistenceSupported: true
        onNotification: n => {
            // niri's own screenshot notice duplicates ours (Screenshots.qml,
            // which adds a thumbnail and actions): drop it.
            if (n.appName === "niri" && n.summary === "Screenshot captured") return;
            n.tracked = true;
            root.receivedAt[n.id] = Date.now();
            root.showPopup(n);
        }
    }
}
