import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Polkit

// Polkit authentication agent + dialog ("an app wants admin rights").
Scope {
    id: root
    property var theme

    PolkitAgent { id: agent }

    readonly property var flow: agent.flow
    readonly property bool active: !!flow && !flow.isCompleted && !flow.isCancelled

    PanelWindow {
        id: win
        screen: Quickshell.screens[0]
        visible: root.active
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "myshell-polkit"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        BackgroundEffect.blurRegion: Region { item: card; radius: 22 }

        onVisibleChanged: if (visible) { password.text = ""; password.forceActiveFocus(); }

        Rectangle {
            anchors.fill: parent
            color: "black"
            opacity: 0.35
        }

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: 380
            height: col.implicitHeight + 40
            radius: 22
            color: root.theme.glassSolid
            border.color: root.theme.glassBorder
            border.width: 1

            Column {
                id: col
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 20 }
                spacing: 12

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 52; height: 52; radius: 26
                    color: Qt.rgba(1, 1, 1, 0.10)
                    Text {
                        anchors.centerIn: parent
                        text: "lock"
                        color: root.theme.text
                        font { family: root.theme.iconFont; pixelSize: 26 }
                    }
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: "Authentication Required"
                    color: root.theme.text
                    font { family: root.theme.font; pixelSize: 16; weight: Font.DemiBold }
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: root.flow ? root.flow.message : ""
                    color: root.theme.textDim
                    font { family: root.theme.font; pixelSize: 13 }
                }

                // Who is authenticating (cycle if several admins).
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !!(root.flow && root.flow.selectedIdentity)
                    width: idRow.implicitWidth + 24
                    height: 30
                    radius: 15
                    color: Qt.rgba(1, 1, 1, 0.08)
                    Row {
                        id: idRow
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "person"
                            color: root.theme.textDim
                            font { family: root.theme.iconFont; pixelSize: 16 }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.flow && root.flow.selectedIdentity ? root.flow.selectedIdentity.displayName.split(",")[0] : ""
                            color: root.theme.text
                            font { family: root.theme.font; pixelSize: 13; weight: Font.Medium }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !!(root.flow && root.flow.identities.length > 1)
                            text: "unfold_more"
                            color: root.theme.textDim
                            font { family: root.theme.iconFont; pixelSize: 16 }
                        }
                    }
                    TapHandler {
                        enabled: !!(root.flow && root.flow.identities.length > 1)
                        onTapped: {
                            const ids = root.flow.identities;
                            const i = ids.indexOf(root.flow.selectedIdentity);
                            root.flow.selectedIdentity = ids[(i + 1) % ids.length];
                        }
                    }
                }

                Rectangle {
                    id: pill
                    width: parent.width
                    height: 42
                    radius: 12
                    color: Qt.rgba(1, 1, 1, 0.08)
                    border.color: root.flow && root.flow.failed ? Qt.rgba(1, 0.45, 0.45, 0.6) : Qt.rgba(1, 1, 1, 0.16)
                    border.width: 1

                    Text {
                        anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                        visible: password.text === ""
                        text: root.flow && root.flow.inputPrompt ? root.flow.inputPrompt.replace(/:\s*$/, "") : "Password"
                        color: root.theme.textDim
                        font { family: root.theme.font; pixelSize: 14 }
                    }
                    TextInput {
                        id: password
                        anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: root.flow && root.flow.responseVisible ? TextInput.Normal : TextInput.Password
                        passwordCharacter: "●"
                        color: root.theme.text
                        font { family: root.theme.font; pixelSize: 14 }
                        enabled: !!(root.flow && root.flow.isResponseRequired)
                        onAccepted: if (root.flow) { root.flow.submit(text); text = ""; }
                        Keys.onEscapePressed: if (root.flow) root.flow.cancelAuthenticationRequest()
                    }
                }

                Text {
                    width: parent.width
                    visible: text !== ""
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: !root.flow ? ""
                        : root.flow.supplementaryMessage ? root.flow.supplementaryMessage
                        : root.flow.failed ? "Wrong password, try again" : ""
                    color: root.flow && (root.flow.supplementaryIsError || root.flow.failed) ? "#ffb3b3" : root.theme.textDim
                    font { family: root.theme.font; pixelSize: 12 }
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10
                    Repeater {
                        model: [
                            { text: "Cancel", primary: false },
                            { text: "Authenticate", primary: true },
                        ]
                        Rectangle {
                            required property var modelData
                            width: 150; height: 36; radius: 10
                            color: modelData.primary ? root.theme.accent : Qt.rgba(1, 1, 1, btnHover.hovered ? 0.16 : 0.10)
                            opacity: modelData.primary && btnHover.hovered ? 0.9 : 1
                            Text {
                                anchors.centerIn: parent
                                text: modelData.text
                                color: modelData.primary ? "#0b0e1c" : root.theme.text
                                font { family: root.theme.font; pixelSize: 13; weight: Font.DemiBold }
                            }
                            HoverHandler { id: btnHover }
                            TapHandler {
                                onTapped: {
                                    if (!root.flow) return;
                                    if (modelData.primary) { root.flow.submit(password.text); password.text = ""; }
                                    else root.flow.cancelAuthenticationRequest();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
