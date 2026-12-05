// JSON-файл зі стеженням (daemon-и пишуть атомарно через rename) + рідкий резервний перечит.
import QtQuick
import Quickshell.Io

Item {
    id: root
    property alias path: fv.path
    property var data: ({})
    property int fallbackMs: 5000

    FileView {
        id: fv
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.data = JSON.parse(text()) } catch (e) {} }
        onLoadFailed: root.data = ({})
    }
    Timer { interval: root.fallbackMs; running: true; repeat: true; onTriggered: fv.reload() }
}
