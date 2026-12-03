import QtQuick

// Pop-up button. options: [{ value, label }]; opens a Menu below itself.
Rectangle {
    id: root
    property var theme
    property var options: []
    property var value
    property var window                      // the window hosting this control
    signal picked(var value)

    readonly property var current: options.find(o => o.value === value)

    implicitWidth: Math.max(160, label.implicitWidth + 44)
    implicitHeight: 30
    radius: 8
    color: h.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)

    Text {
        id: label
        anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
        text: root.current ? root.current.label : "—"
        color: root.theme.text
        font { family: root.theme.font; pixelSize: 13 }
    }
    Text {
        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
        text: "unfold_more"
        color: root.theme.textDim
        font { family: root.theme.iconFont; pixelSize: 16 }
    }
    HoverHandler { id: h }
    TapHandler {
        onTapped: {
            menu.items = root.options.map(o => ({ text: (o.value === root.value ? "✓  " : "     ") + o.label,
                                                  action: () => root.picked(o.value) }));
            menu.open(root, "below");
        }
    }
    Menu {
        id: menu
        theme: root.theme
        anchor.window: root.window
        menuWidth: Math.max(root.width, 180)
    }
}
