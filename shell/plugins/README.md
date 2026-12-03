# myshell plugins

A plugin is a folder with a `manifest.json` and one or two QML files. Put your
own in `~/.local/share/myshell/plugins/<id>/`, then enable them in
**Settings › Plugins** (use **Reload** after adding or editing one). A user
plugin with the same `id` as a built-in one replaces it.

## manifest.json

```json
{
  "id": "hello",
  "name": "Hello",
  "description": "Says hello in the bar.",
  "version": "1.0",
  "author": "You",
  "icon": "waving_hand",
  "bar": "Bar.qml",
  "controlCenter": "ControlCenter.qml"
}
```

- `id`, `name` are required. `icon` is a Material Icons name.
- `bar`: a small widget shown in the top bar, left of the weather.
- `controlCenter`: a section at the bottom of the control center.
  Provide either or both.

## The plugin's root item

The shell sets three properties on your root item, so declare them:

```qml
import QtQuick

Item {
    property var api        // see below
    property var theme      // colours and fonts of the shell
    property var manifest   // your manifest (plus `dir`, the plugin folder)

    implicitWidth: label.implicitWidth + 16
    implicitHeight: 24

    Text {
        id: label
        anchors.centerIn: parent
        text: "Hello"
        color: theme.text
        font { family: theme.font; pixelSize: 13 }
    }
}
```

Bar widgets should be about 24 px tall. Control-center sections get the panel's
width and set their own height.

## `api`

| Member | What it is |
|---|---|
| `api.theme` | `text`, `textDim`, `accent`, `glass`, `hover`, `font`, `iconFont` ("Material Icons"), `barHeight` |
| `api.settings` | the user's settings (read them; e.g. `api.settings.temperatureUnit`) |
| `api.weather` | `current`, `hourly`, `daily`, `sunrise`, `sunset`, `describe(code, isDay)` |
| `api.notifications` | `dnd` (Do Not Disturb on/off) |
| `api.notify(title, body, icon)` | show a notification |
| `api.run([cmd, args…])` | start a program (detached) |
| `api.openUrl(url)` | open a URL or file with the default app |
| `api.dataDir(manifest.id)` | a folder for your plugin's files (created for you) |

Anything QtQuick or Quickshell offers works too (`Process`, `FileView`,
`Timer`, `SystemClock`, `Quickshell.Services.Mpris`, …). The built-in plugins
next to this file are small, complete examples.
