import QtQuick

// Hosts one plugin file (Bar.qml / ControlCenter.qml). The plugin's root item
// receives `api`, `theme` and `manifest`; errors are contained here so a broken
// plugin can't take the shell down with it.
Loader {
    id: slot
    required property var plugin
    required property string file
    required property var api

    active: !!plugin && !!file
    asynchronous: false
    Component.onCompleted: if (active) setSource("file://" + plugin.dir + "/" + file,
        { api: slot.api, theme: slot.api.theme, manifest: slot.plugin })
    onStatusChanged: if (status === Loader.Error) console.warn("plugin failed to load:", plugin.id, file)
    visible: status === Loader.Ready
}
