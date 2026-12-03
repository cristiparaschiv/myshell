import QtQuick
import Quickshell

// Clock, date, avatar, name, password field. Shared by the greeter and the
// lock screen so both look identical. Pure UI: the caller does the auth.
Item {
    id: root

    property string userName: ""
    property string realName: ""
    property bool busy: false
    property bool unlocking: false        // fades the UI away
    property string errorText: ""
    // Greeter: other accounts to pick from (array of {name, realName}).
    property var users: []
    property int selectedIndex: 0
    // Lock screen: offer "Other user…".
    property bool showOtherUser: false
    // Keyboard layout chip (lock screen, when there's more than one layout).
    property string layoutCode: ""
    property string layoutName: ""
    signal layoutClicked()

    signal submitted(string password)
    signal userPicked(int index)
    signal otherUserRequested()

    function fail() {
        input.text = "";
        input.forceActiveFocus();
        shake.restart();
    }
    function focusInput() { input.forceActiveFocus(); }
    function clear() { input.text = ""; }

    // External fade (boot reveal) combined with the unlock fade.
    property real reveal: 1
    opacity: (unlocking ? 0 : 1) * reveal
    scale: unlocking ? 1.04 : 1
    Behavior on opacity { NumberAnimation { duration: 650; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }

    SystemClock { id: clock; precision: SystemClock.Seconds }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.16
        spacing: 4

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "HH:mm")
            color: "#f2f4ff"
            font { family: "Inter Display"; pixelSize: Math.round(root.height * 0.13); weight: Font.Light; letterSpacing: -1 }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "dddd, d MMMM")
            color: "#c9cee8"
            opacity: 0.85
            font { family: "Inter"; pixelSize: Math.round(root.height * 0.024) }
        }
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.58
        spacing: 16

        Avatar {
            anchors.horizontalCenter: parent.horizontalCenter
            userName: root.userName
            realName: root.realName
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.realName || root.userName
            color: "#f2f4ff"
            font { family: "Inter"; pixelSize: 20; weight: Font.Medium }
        }

        Rectangle {
            id: pill
            anchors.horizontalCenter: parent.horizontalCenter
            width: 280; height: 44
            radius: height / 2
            color: Qt.rgba(1, 1, 1, input.activeFocus ? 0.12 : 0.08)
            border.color: root.errorText ? Qt.rgba(1, 0.45, 0.45, 0.6) : Qt.rgba(1, 1, 1, 0.20)
            border.width: 1
            Behavior on color { ColorAnimation { duration: 150 } }
            Behavior on border.color { ColorAnimation { duration: 150 } }

            Text {
                anchors.centerIn: parent
                visible: input.text.length === 0
                text: root.busy ? "Signing in…" : "Password"
                color: Qt.rgba(1, 1, 1, 0.45)
                font { family: "Inter"; pixelSize: 15 }
            }

            TextInput {
                id: input
                anchors.fill: parent
                anchors.leftMargin: 20; anchors.rightMargin: 20
                verticalAlignment: TextInput.AlignVCenter
                horizontalAlignment: TextInput.AlignHCenter
                echoMode: TextInput.Password
                passwordCharacter: "●"
                color: "#f2f4ff"
                font { family: "Inter"; pixelSize: 15; letterSpacing: 3 }
                enabled: !root.busy && !root.unlocking
                focus: true
                cursorDelegate: Rectangle {
                    width: 1.5
                    color: "#f2f4ff"
                    visible: input.text.length > 0 && input.activeFocus
                }
                onAccepted: if (text.length) root.submitted(text)
                onTextChanged: if (text.length) root.errorText = ""
                Keys.onEscapePressed: text = ""
                // Up/Down cycle through accounts when there is a choice.
                Keys.onUpPressed: if (root.users.length > 1) root.userPicked((root.selectedIndex + root.users.length - 1) % root.users.length)
                Keys.onDownPressed: if (root.users.length > 1) root.userPicked((root.selectedIndex + 1) % root.users.length)
            }

            SequentialAnimation {
                id: shake
                NumberAnimation { target: pill; property: "anchors.horizontalCenterOffset"; to: -12; duration: 50 }
                NumberAnimation { target: pill; property: "anchors.horizontalCenterOffset"; to: 10; duration: 70 }
                NumberAnimation { target: pill; property: "anchors.horizontalCenterOffset"; to: -6; duration: 60 }
                NumberAnimation { target: pill; property: "anchors.horizontalCenterOffset"; to: 3; duration: 50 }
                NumberAnimation { target: pill; property: "anchors.horizontalCenterOffset"; to: 0; duration: 40 }
            }
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.layoutCode !== ""
            width: chip.implicitWidth + 20; height: 24; radius: 12
            color: chipHover.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
            Row {
                id: chip
                anchors.centerIn: parent
                spacing: 6
                Text { anchors.verticalCenter: parent.verticalCenter; text: "keyboard"; color: Qt.rgba(1, 1, 1, 0.7); font { family: "Material Icons"; pixelSize: 14 } }
                Text { anchors.verticalCenter: parent.verticalCenter; text: root.layoutName || root.layoutCode; color: Qt.rgba(1, 1, 1, 0.8); font { family: "Inter"; pixelSize: 12 } }
            }
            HoverHandler { id: chipHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: { root.layoutClicked(); root.focusInput(); } }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.errorText
            opacity: root.errorText ? 1 : 0
            color: "#ffb3b3"
            font { family: "Inter"; pixelSize: 13 }
            Behavior on opacity { NumberAnimation { duration: 150 } }
        }
    }

    // ---- bottom: account switcher (greeter) or "Other user…" (lock) -----
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 40
        spacing: 14
        visible: root.users.length > 1

        Repeater {
            model: root.users
            Item {
                required property var modelData
                required property int index
                readonly property bool selected: index === root.selectedIndex
                width: 44; height: 44
                opacity: selected ? 1 : (hover.hovered ? 0.85 : 0.5)
                scale: selected ? 1 : 0.9
                Behavior on opacity { NumberAnimation { duration: 150 } }
                Behavior on scale { NumberAnimation { duration: 150 } }

                Avatar {
                    anchors.fill: parent
                    size: 44
                    userName: modelData.name
                    realName: modelData.realName
                }
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -3
                    radius: width / 2
                    color: "transparent"
                    border.color: Qt.rgba(1, 1, 1, 0.8)
                    border.width: 1.5
                    visible: parent.selected
                }
                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: { root.userPicked(index); input.forceActiveFocus(); } }
            }
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 48
        visible: root.showOtherUser
        text: "Other user…"
        color: otherHover.hovered ? "#f2f4ff" : Qt.rgba(1, 1, 1, 0.55)
        font { family: "Inter"; pixelSize: 14 }
        HoverHandler { id: otherHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: root.otherUserRequested() }
    }
}
