import QtQuick
import Quickshell.Io

// Human accounts from /etc/passwd (uid 1000-59999, real login shell).
Item {
    id: root
    property var users: []   // [{ name, realName }]

    function find(name) {
        for (const u of users) if (u.name === name) return u;
        return null;
    }

    FileView {
        id: passwd
        path: "/etc/passwd"
        blockLoading: true
        Component.onCompleted: {
            const list = [];
            for (const line of passwd.text().split("\n")) {
                const f = line.split(":");
                const uid = parseInt(f[2]);
                if (uid >= 1000 && uid < 60000 && !/(nologin|false)$/.test(f[6] || ""))
                    list.push({ name: f[0], realName: (f[4] || "").split(",")[0] || f[0] });
            }
            root.users = list;
        }
    }
}
