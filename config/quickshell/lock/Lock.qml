// Екран блокування (ext-session-lock + PAM «hyprlock» → common-auth).
//   qs ipc call lock lock   — заблокувати (так робить scripts/lock.sh, коли lock-engine = quickshell)
//   qs ipc call lock test   — ТЕСТ: блокує й сам розблоковує через 20 с, пароль лише перевіряється
// Якщо оболонка впаде під час блокування — після перезапуску блокує знову
// (Hyprland: misc.allow_session_lock_restore = true).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import Quickshell.Services.UPower
import Quickshell.Widgets
import qs.services
import qs.widgets

Scope {
    id: root
    property bool testMode: false
    property string status: ""
    property bool statusError: false
    property bool busy: false
    property bool testPassed: false
    readonly property string user: Quickshell.env("USER")
    // ім'я для привітання (Налаштування → Користувач і час; AccountsService пише його в GECOS)
    property string realName: ""
    Process {
        id: nameP
        command: ["getent", "passwd", root.user]
        stdout: StdioCollector { onStreamFinished: root.realName = (text.split(":")[4] || "").split(",")[0].trim() }
    }

    function lock(test) {
        root.testMode = test
        nameP.running = true
        root.testPassed = false
        root.status = test ? "Тест: введіть пароль — розблокується саме через 20 с" : ""
        root.statusError = false
        if (!test) stateFile.setText("locked")
        sessionLock.locked = true
        if (test) testTimer.restart()
    }
    function unlock() {
        stateFile.setText("")
        sessionLock.locked = false
        testTimer.stop()
    }

    FileView {
        id: stateFile
        path: Quickshell.statePath("lock-state")
        printErrors: false
        blockLoading: true
        blockWrites: true
    }
    // оболонку перезапустили під час блокування → блокуємо знову
    Component.onCompleted: {
        if (Theme.c.wallpaper) blurP.running = true
        if ((stateFile.text() || "").trim() === "locked") root.lock(false)
    }

    // розмита копія шпалер для екрана блокування (QtQuick.Effects не встановлено → PIL)
    readonly property string blurPath: Quickshell.cachePath("lock-wall.jpg")
    property string blurred: ""
    Process {
        id: blurP
        command: ["python3", "-c", "import sys\nfrom PIL import Image, ImageFilter\nim=Image.open(sys.argv[1]).convert('RGB'); im.thumbnail((1920,1920)); im.filter(ImageFilter.GaussianBlur(28)).save(sys.argv[2], quality=90)",
                  Theme.c.wallpaper || "", root.blurPath]
        onExited: code => root.blurred = code === 0 ? "file://" + root.blurPath + "?" + Date.now() : (Theme.c.wallpaper ? "file://" + Theme.c.wallpaper : "")
    }
    Connections { target: Theme; function onCChanged() { if (Theme.c.wallpaper) blurP.running = true } }

    Timer { id: testTimer; interval: 20000; onTriggered: root.unlock() }

    IpcHandler {
        target: "lock"
        function lock(): void { root.lock(false) }
        function test(): void { root.lock(true) }
        function isLocked(): bool { return sessionLock.locked }
    }

    PamContext {
        id: pam
        config: "hyprlock"
        user: root.user
        onPamMessage: {
            if (responseRequired && root.pending !== "") { respond(root.pending); root.pending = "" }
            else if (message && !responseRequired) { root.status = message; root.statusError = messageIsError }
        }
        onCompleted: result => {
            root.busy = false
            if (result === PamResult.Success) {
                if (root.testMode) { root.testPassed = true; root.status = "Пароль правильний ✓ — PAM працює"; root.statusError = false }
                else root.unlock()
            } else {
                root.status = result === PamResult.MaxTries ? "Забагато спроб, зачекайте" : "Неправильний пароль"
                root.statusError = true
                root.shake()
            }
        }
        onError: e => { root.busy = false; root.status = "Помилка PAM: " + e; root.statusError = true }
    }
    property string pending: ""
    signal shake()
    function tryPassword(pw) {
        if (root.busy || pw === "") return
        root.busy = true
        root.status = "Перевірка…"; root.statusError = false
        root.pending = pw
        if (pam.active) pam.abort()
        pam.start()
    }

    WlSessionLock {
        id: sessionLock

        WlSessionLockSurface {
            id: surf
            color: Theme.surface

            Image {   // розмиті шпалери (готуються заздалегідь, див. blurP)
                anchors.fill: parent
                source: root.blurred
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
            }
            Rectangle { anchors.fill: parent; color: Theme.alpha(Theme.surface, 0.45) }

            SystemClock { id: clock; precision: SystemClock.Seconds }

            ColumnLayout {
                id: clockCol
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height * 0.08
                spacing: 0
                // M3 Expressive: години над хвилинами, величезні цифри змінного шрифту, два кольори
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Qt.formatTime(clock.date, Config.clock24 ? "HH" : "hh")
                    color: Theme.primary
                    font: Qt.font({ family: Theme.font, pixelSize: 150, variableAxes: { "wght": 900, "wdth": 118 } })
                    renderType: Text.NativeRendering
                    lineHeight: 0.78
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Qt.formatTime(clock.date, "mm") + (Config.clock24 ? "" : " " + Qt.formatTime(clock.date, "AP"))
                    color: Theme.tertiary
                    font: Qt.font({ family: Theme.font, pixelSize: 150, variableAxes: { "wght": 900, "wdth": 118 } })
                    renderType: Text.NativeRendering
                    lineHeight: 0.78
                }
                Item { implicitHeight: 14 }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: { const s = Qt.locale("uk_UA").toString(clock.date, "dddd, d MMMM"); return s[0].toUpperCase() + s.slice(1) }
                    color: Theme.surfaceFg
                    font: Qt.font({ family: Theme.font, pixelSize: 22, weight: Font.DemiBold })
                }
            }

            ColumnLayout {
                id: form
                anchors.horizontalCenter: parent.horizontalCenter
                // під годинником (великі цифри не повинні налазити на аватарку)
                y: Math.max(parent.height * 0.52, clockCol.y + clockCol.height + 28)
                spacing: 14

                Item {   // аватарка на фігурі «печиво»; неправильний пароль — фігура обертається на пружині
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 124; implicitHeight: 124
                    Cookie {
                        id: cookie
                        anchors.fill: parent
                        color: root.statusError ? Theme.errorContainer : Theme.primaryContainer
                        property real spin: 0
                        rotation: spin
                        Behavior on spin { SpringDefault {} }
                        Connections { target: root; function onShake() { cookie.spin += 40 } }
                    }
                    ClippingRectangle {
                        anchors.centerIn: parent
                        implicitWidth: 96; implicitHeight: 96; radius: 48
                        color: Theme.primaryContainer
                        Image { anchors.fill: parent; source: "file:///var/lib/AccountsService/icons/" + root.user; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                    }
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.realName || root.user
                    color: Theme.surfaceFg
                    font: Qt.font({ family: Theme.font, pixelSize: Theme.titleLg, variableAxes: { "wght": 750 } })
                    renderType: Text.NativeRendering
                }

                Rectangle {
                    id: field
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 340; implicitHeight: 56; radius: 28
                    color: Theme.alpha(Theme.surfaceContainerHigh, 0.92)
                    border.width: 2
                    border.color: root.statusError ? Theme.error : input.activeFocus ? Theme.primary : Theme.alpha(Theme.outlineVariant, 0.6)
                    Behavior on border.color { ColorAnimation { duration: Theme.anim } }
                    transform: Translate { id: shakeT; x: 0 }
                    SequentialAnimation {
                        id: shakeAnim
                        NumberAnimation { target: shakeT; property: "x"; to: -14; duration: 50 }
                        NumberAnimation { target: shakeT; property: "x"; to: 14; duration: 80 }
                        NumberAnimation { target: shakeT; property: "x"; to: -8; duration: 70 }
                        NumberAnimation { target: shakeT; property: "x"; to: 0; duration: 60 }
                    }
                    Connections { target: root; function onShake() { shakeAnim.restart(); input.text = "" } }

                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 20; anchors.rightMargin: 8
                        spacing: 10
                        Symbol { name: "lock"; fill: 1; color: Theme.primary; size: 20 }
                        TextInput {
                            id: input
                            Layout.fillWidth: true
                            echoMode: TextInput.Password
                            passwordCharacter: "•"
                            color: Theme.surfaceFg
                            font.family: Theme.font; font.pixelSize: 18; font.letterSpacing: 2
                            focus: true
                            enabled: !root.busy
                            clip: true
                            Component.onCompleted: forceActiveFocus()
                            onAccepted: root.tryPassword(text)
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !input.text
                                text: "Пароль"
                                color: Theme.outline; font.family: Theme.font; font.pixelSize: 16; font.letterSpacing: 0
                            }
                        }
                        Rectangle {
                            implicitWidth: 42; implicitHeight: 42; radius: 21
                            color: Theme.primary
                            opacity: input.text ? 1 : 0.4
                            Symbol { anchors.centerIn: parent; name: root.busy ? "hourglass_empty" : "arrow_forward"; color: Theme.primaryFg; size: 22; weight: 600 }
                            MouseArea { anchors.fill: parent; onClicked: root.tryPassword(input.text) }
                        }
                    }
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.status
                    visible: text !== ""
                    color: root.statusError ? Theme.error : root.testPassed ? Theme.tertiary : Theme.surfaceVariantFg
                    font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Medium
                }
            }

            // батарея і розкладка внизу
            RowLayout {
                anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: 36 }
                spacing: 18
                Row {
                    visible: UPower.displayDevice?.isLaptopBattery ?? false
                    spacing: 4
                    Symbol { name: UPower.onBattery ? "battery_full" : "battery_charging_full"; fill: 1; size: 16; color: Theme.surfaceVariantFg; anchors.verticalCenter: parent.verticalCenter }
                    Text {
                        text: Math.round((UPower.displayDevice?.percentage ?? 0) * 100) + "%"
                        color: Theme.surfaceVariantFg; font.family: Theme.font; font.pixelSize: 14
                    }
                }
                Text {
                    visible: root.testMode
                    text: "ТЕСТОВИЙ РЕЖИМ"
                    color: Theme.tertiary; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Bold
                }
            }
        }
    }
}
