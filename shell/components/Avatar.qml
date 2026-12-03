import QtQuick
import QtQuick.Effects

// Round user avatar: AccountsService icon if present, else the initial.
Item {
    id: root

    property string userName: ""
    property string realName: ""
    property int size: 104
    // Bump to reload the picture after it changed on disk.
    property int revision: 0
    onRevisionChanged: { img.source = ""; img.source = Qt.binding(() => root.userName ? "file://" + root.avatarDir + root.userName : ""); }
    readonly property string avatarDir: "/var/lib/AccountsService/icons/"

    width: size
    height: size

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Qt.rgba(1, 1, 1, 0.10)
        border.color: Qt.rgba(1, 1, 1, 0.22)
        border.width: 1
        visible: img.status !== Image.Ready
        Text {
            anchors.centerIn: parent
            text: (root.realName || root.userName).charAt(0).toUpperCase()
            color: "#f2f4ff"
            font { family: "Inter"; pixelSize: Math.round(root.size * 0.4); weight: Font.Light }
        }
    }
    Image {
        id: img
        anchors.fill: parent
        source: root.userName ? "file://" + root.avatarDir + root.userName : ""
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        fillMode: Image.PreserveAspectCrop
        visible: false
        cache: false
    }
    Rectangle {
        id: mask
        anchors.fill: parent
        radius: width / 2
        visible: false
        layer.enabled: true
    }
    MultiEffect {
        anchors.fill: parent
        source: img
        visible: img.status === Image.Ready
        maskEnabled: true
        maskSource: mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }
}
