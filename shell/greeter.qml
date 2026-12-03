//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Greetd
import "components"

// Full greeter: used after logout / "Other user…". Runs as the greetd user
// inside a minimal niri. (At boot the primary user is auto-logged in to a
// locked session instead; see shell.qml.)
ShellRoot {
    id: root

    readonly property var sessionCommand: ["niri-session"]
    // MYSHELL_UNLOCKED tells the session it was authenticated here, so it
    // must not show its own lock screen.
    readonly property var sessionEnv: ["XDG_SESSION_TYPE=wayland", "XDG_CURRENT_DESKTOP=niri", "MYSHELL_UNLOCKED=1"]
    readonly property int unlockDuration: 1800

    Accounts { id: accounts }
    property int selectedIndex: 0
    readonly property var user: accounts.users[selectedIndex] || { name: "", realName: "" }

    property string pendingPassword: ""
    property bool busy: false
    property bool unlocking: false
    property string errorText: ""
    property real progress: 0          // wallpaper: 0 login -> 1 session
    property real blackout: 0          // fade to black before the handoff

    signal failed()

    function submit(password) {
        if (busy || unlocking) return;
        busy = true;
        errorText = "";
        pendingPassword = password;
        if (Greetd.state !== GreetdState.Inactive) Greetd.cancelSession();
        Greetd.createSession(user.name);
    }

    function fail(message) {
        busy = false;
        pendingPassword = "";
        errorText = message;
        failed();
    }

    Connections {
        target: Greetd
        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (responseRequired) {
                Greetd.respond(root.pendingPassword);
                root.pendingPassword = "";
            } else if (error) {
                root.errorText = message;
            }
        }
        function onAuthFailure(message) { root.fail("Wrong password"); }
        function onError(error) { root.fail(error); }
        function onReadyToLaunch() {
            root.unlocking = true;
            unlockAnim.start();
        }
    }

    SequentialAnimation {
        id: unlockAnim
        NumberAnimation { target: root; property: "progress"; to: 1; duration: root.unlockDuration; easing.type: Easing.InOutCubic }
        PauseAnimation { duration: 150 }
        NumberAnimation { target: root; property: "blackout"; to: 1; duration: 380; easing.type: Easing.InQuad }
        ScriptAction { script: Greetd.launch(root.sessionCommand, root.sessionEnv, true) }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            readonly property bool primary: modelData === Quickshell.screens[0]

            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "black"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "myshell-greeter"
            WlrLayershell.keyboardFocus: primary ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Wallpaper { anchors.fill: parent; progress: root.progress }

            LoginPanel {
                id: panel
                anchors.fill: parent
                visible: win.primary
                userName: root.user.name
                realName: root.user.realName
                busy: root.busy
                unlocking: root.unlocking
                errorText: root.errorText
                users: accounts.users
                selectedIndex: root.selectedIndex
                onSubmitted: password => root.submit(password)
                onUserPicked: index => { root.selectedIndex = index; root.errorText = ""; panel.clear(); }
                onErrorTextChanged: root.errorText = errorText
                Component.onCompleted: if (win.primary) focusInput()
                Connections { target: root; function onFailed() { panel.fail(); } }
            }

            Rectangle {
                anchors.fill: parent
                color: "black"
                opacity: root.blackout
                visible: opacity > 0
            }
        }
    }
}
