// Лаунчер (кнопка «apps», Win+Space…): програми (часто вживані — вгорі), калькулятор, вебпошук.
//   2+2 або =sqrt(2) → результат одразу, Enter — копіювати
//   ?запит · ?yt · ?w · ?gh · ?tr · ?m · ?ddg · ?c (Claude) · ?gm (Gmail) · ?gd (Диск) → пошук
//   ?cal фраза → подія в Google Календарі · ?task текст → Google Tasks
//   google/gmail/диск · youtube · github · claude → швидкі дії сервісу; назва репозиторію → відкрити на GitHub
//   під будь-яким запитом — пошук у Google, YouTube, GitHub і «Запитати Claude»
// qs ipc call launcher toggle
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.widgets

Scope {
    id: root
    readonly property string home: Quickshell.env("HOME")
    readonly property var engines: ({
        "": ["Google", "https://www.google.com/search?q="], g: ["Google", "https://www.google.com/search?q="],
        ddg: ["DuckDuckGo", "https://duckduckgo.com/?q="], yt: ["YouTube", "https://www.youtube.com/results?search_query="],
        w: ["Вікіпедія", "https://uk.wikipedia.org/w/index.php?search="], gh: ["GitHub", "https://github.com/search?q="],
        tr: ["Перекладач", "https://translate.google.com/?sl=auto&tl=uk&text="], m: ["Карти", "https://www.google.com/maps/search/"],
        c: ["Claude", "https://claude.ai/new?q="], claude: ["Claude", "https://claude.ai/new?q="],
        gm: ["Gmail", "https://mail.google.com/mail/u/0/#search/"], gd: ["Google Диск", "https://drive.google.com/drive/search?q="]
    })

    // ── інтеграції: Google, YouTube, GitHub, Claude ──
    readonly property string ytIcon: home + "/.local/share/icons/hicolor/256x256/apps/chrome-agimnkijcaahngcdmfeangaknmldooml-Default.png"
    readonly property string ghIcon: home + "/.local/share/icons/hicolor/scalable/apps/github-mark-light.svg"
    property var repos: []              // gh repo list (кеш на 10 хв, оновлюється при відкритті меню)
    property int ghNotifs: 0
    property string ghLogin: ""
    property real ghFetched: 0
    function claudeApp(url) { return ["claude-desktop", url] }
    // YouTube — у встановленій веб-програмі Chrome (є лише якщо вона встановлена), решта — у браузері
    readonly property string ytAppId: "agimnkijcaahngcdmfeangaknmldooml"
    function openUrl(url) {
        if (/^https:\/\/(www\.|m\.)?youtube\.com\//.test(url) && DesktopEntries.byId("chrome-" + root.ytAppId + "-Default"))
            Quickshell.execDetached(["/opt/google/chrome/google-chrome", "--profile-directory=Default", "--app-id=" + root.ytAppId,
                                     "--app-launch-url-for-shortcuts-menu-item=" + url])
        else Quickshell.execDetached(["xdg-open", url])
    }
    readonly property var services: [
        { name: "Google", keys: ["google", "гугл", "gmail", "пошта", "mail", "диск", "drive", "календар", "calendar", "карти", "maps", "перекладач", "translate", "фото", "photos"],
          actions: [["Gmail", "mail", "https://mail.google.com/"], ["Календар", "calendar_month", "https://calendar.google.com/"],
                    ["Диск", "add_to_drive", "https://drive.google.com/"], ["Карти", "map", "https://maps.google.com/"],
                    ["Перекладач", "translate", "https://translate.google.com/?sl=auto&tl=uk"], ["Фото", "photo_library", "https://photos.google.com/"],
                    ["Нова подія (або ?cal фраза)", "event", "https://calendar.google.com/calendar/r/eventedit"],
                    ["Завдання (або ?task текст)", "task_alt", "https://calendar.google.com/calendar/r?opentasks=1"]] },
        { name: "YouTube", keys: ["youtube", "ютуб", "відео", "video"],
          actions: [["Головна", "smart_display", "https://www.youtube.com/"], ["Підписки", "subscriptions", "https://www.youtube.com/feed/subscriptions"],
                    ["Переглянути пізніше", "watch_later", "https://www.youtube.com/playlist?list=WL"], ["Історія", "history", "https://www.youtube.com/feed/history"]] },
        { name: "GitHub", keys: ["github", "гітхаб", "gh", "git", "репо", "repo"],
          actions: [["Сповіщення" + (root.ghNotifs ? ` (${root.ghNotifs})` : ""), "notifications", "https://github.com/notifications"],
                    ["Мої репозиторії", "folder_open", "https://github.com/" + (root.ghLogin || "") + "?tab=repositories"],
                    ["Pull requests", "merge", "https://github.com/pulls"], ["Issues", "adjust", "https://github.com/issues"],
                    ["Новий репозиторій", "add", "https://github.com/new"]] },
        { name: "Claude", keys: ["claude", "клод", "ші", "ai", "code"],
          actions: [["Новий чат", "chat", root.claudeApp("claude://claude.ai/new?surface=chat&source=desktop_action")],
                    ["Нова сесія Claude Code", "terminal", root.claudeApp("claude://code/new?source=desktop_action")],
                    ["Продовжити останню сесію Claude Code", "history", root.claudeApp("claude://code/continue?session=last&source=desktop_action")],
                    ["Сесії, що чекають на вас", "pending_actions", root.claudeApp("claude://code/needs-input?source=desktop_action")],
                    ["claude.ai у браузері", "open_in_new", "https://claude.ai/new"]] }
    ]
    function serviceItems(lq) {
        if (lq.length < 2) return []
        const out = []
        root.services.forEach(sv => {
            if (!sv.keys.some(k => k.startsWith(lq))) return
            sv.actions.forEach(a => out.push(typeof a[2] === "string"
                ? { text: a[0], sub: sv.name, icon: "sym:" + a[1], kind: "web", url: a[2] }
                : { text: a[0], sub: sv.name, icon: "sym:" + a[1], kind: "cmd", cmd: a[2] }))
        })
        return out
    }
    function searchItems(q) {   // під кожним запитом: шукати всюди одразу
        return [
            { text: `Шукати «${q}»`, sub: "Google", icon: "goa-account-google", kind: "web", url: root.engines[""][1] + encodeURIComponent(q) },
            { text: `Шукати «${q}»`, sub: "YouTube", icon: root.ytIcon, kind: "web", url: root.engines.yt[1] + encodeURIComponent(q) },
            { text: `Шукати «${q}»`, sub: "GitHub", icon: root.ghIcon, kind: "web", url: root.engines.gh[1] + encodeURIComponent(q) },
            { text: `Запитати Claude: «${q}»`, sub: "Claude", icon: "claude-desktop", kind: "web", url: root.engines.c[1] + encodeURIComponent(q) }
        ]
    }

    Process {
        id: reposP
        command: ["gh", "repo", "list", "--limit", "100", "--json", "name,nameWithOwner,description,url"]
        stdout: StdioCollector { onStreamFinished: { try { root.repos = JSON.parse(text) } catch (e) {} } }
    }
    Process {
        id: ghNotifP
        command: ["sh", "-c", "gh api user --jq .login; gh api notifications --jq length"]
        stdout: StdioCollector {
            onStreamFinished: { const l = text.trim().split("\n"); if (l.length === 2) { root.ghLogin = l[0]; root.ghNotifs = parseInt(l[1]) || 0 } }
        }
    }
    function refreshGh() {
        if (Date.now() - root.ghFetched < 600000) return
        root.ghFetched = Date.now(); reposP.running = true; ghNotifP.running = true
    }

    property var counts: ({})
    property string calcResult: ""

    // лічильник запусків спільний зі старим launcher.py
    FileView {
        id: countsFile
        path: root.home + "/.cache/hypr-launcher.json"
        printErrors: false
        blockLoading: true
        onLoaded: { try { root.counts = JSON.parse(text()) } catch (e) {} }
    }
    function bump(id) {
        const c = Object.assign({}, root.counts); c[id] = (c[id] || 0) + 1; root.counts = c
        countsFile.setText(JSON.stringify(c))
    }

    readonly property var apps: DesktopEntries.applications.values
        .filter(a => !a.noDisplay)
        .slice()
        .sort((a, b) => (root.counts[b.id + ".desktop"] || 0) - (root.counts[a.id + ".desktop"] || 0) || a.name.localeCompare(b.name))

    function looksLikeMath(t) {
        t = t.trim()
        return t.startsWith("=") || (/^[\d\s.,+\-*/^%()×÷√]+$/.test(t) && /\d\s*[-+*/^%×÷]\s*[\d(√]|√/.test(t))
    }

    Process {
        id: calcP
        stdout: StdioCollector { onStreamFinished: root.calcResult = text.trim() }
        stderr: StdioCollector { onStreamFinished: if (text.trim()) root.calcResult = "" }
    }
    Timer {
        id: calcT; interval: 120
        onTriggered: { calcP.command = [root.home + "/.config/hypr/scripts/launcher.py", "--calc", picker.query]; calcP.running = true }
    }

    readonly property var results: {
        const q = picker.query.trim()
        const out = []
        // Google: ?cal фраза → подія (Google сам розбирає дату й час), ?task текст → завдання
        const gm = q.match(/^\?(cal|task)\s+(.+)$/)
        if (gm) {
            const g = root.home + "/.config/hypr/scripts/google.py"
            out.push(gm[1] === "cal"
                ? { text: `Додати подію: «${gm[2]}»`, sub: "Google Календар · напр. «Зустріч завтра о 15:00»", icon: "sym:event", kind: "cmd", cmd: [g, "quickadd", gm[2]] }
                : { text: `Додати завдання: «${gm[2]}»`, sub: "Google Tasks", icon: "sym:task_alt", kind: "cmd", cmd: [g, "addtask", gm[2]] })
            return out
        }
        if (q.startsWith("?")) {
            const m = q.match(/^\?(\w*)\s*(.*)$/)
            const key = root.engines[m[1]] !== undefined && m[2] ? m[1] : ""
            const term = key ? m[2] : q.slice(1).trim()
            const e = root.engines[key]
            const ic = e[0] === "Claude" ? "claude-desktop" : e[0] === "YouTube" ? root.ytIcon : e[0] === "GitHub" ? root.ghIcon
                     : e[0] === "Google" ? "goa-account-google" : "sym:travel_explore"
            if (term) out.push({ text: e[0] === "Claude" ? `Запитати Claude: «${term}»` : `Шукати «${term}»`, sub: e[0], icon: ic, kind: "web", url: e[1] + encodeURIComponent(term) })
            return out
        }
        if (q && root.looksLikeMath(q) && root.calcResult)
            out.push({ text: "= " + root.calcResult, sub: "Enter — копіювати", icon: "sym:calculate", kind: "calc" })
        const lq = q.toLowerCase(), words = lq.split(/\s+/).filter(w => w)
        root.serviceItems(lq).forEach(x => out.push(x))
        const matched = root.apps.map((a, i) => {
            if (!q) return { a: a, s: 0, i: i }
            const hay = (a.name + " " + a.genericName + " " + a.keywords + " " + a.id).toLowerCase()
            if (!words.every(w => hay.includes(w))) return null
            const n = a.name.toLowerCase()
            return { a: a, s: n.startsWith(lq) ? 0 : n.includes(lq) ? 1 : 2, i: i }
        }).filter(x => x).sort((x, y) => x.s - y.s || x.i - y.i).slice(0, 40)
        matched.forEach(m => out.push({
            text: m.a.name,
            sub: m.a.genericName && m.a.genericName !== m.a.name ? m.a.genericName : "",
            icon: m.a.icon || "application-x-executable", kind: "app", app: m.a
        }))
        if (lq.length >= 2)   // мої репозиторії GitHub за назвою
            root.repos.filter(r => r.name.toLowerCase().includes(lq)).slice(0, 5).forEach(r => out.push({
                text: r.nameWithOwner, sub: r.description || "Репозиторій GitHub", icon: root.ghIcon, kind: "web", url: r.url }))
        if (q && !root.looksLikeMath(q)) root.searchItems(q).forEach(x => out.push(x))
        return out
    }

    Connections {
        target: picker
        function onQueryChanged() {
            if (root.looksLikeMath(picker.query)) calcT.restart(); else root.calcResult = ""
        }
    }

    function launch(it) {
        if (it.kind === "app") {
            const a = it.app
            root.bump(a.id + ".desktop")
            if (a.runInTerminal) Quickshell.execDetached(["foot", "-e", "sh", "-c", a.command.join(" ")])
            else a.execute()
        } else if (it.kind === "web") {
            root.openUrl(it.url)
        } else if (it.kind === "cmd") {
            Quickshell.execDetached(it.cmd)
        } else if (it.kind === "calc") {
            Quickshell.execDetached(["sh", "-c", `printf %s "$1" | wl-copy && notify-send -a Калькулятор -i accessories-calculator Скопійовано "$1"`, "sh", root.calcResult])
        }
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void { picker.open = !picker.open; if (picker.open) root.refreshGh() }
        function open(): void { picker.open = true; root.refreshGh() }
        function close(): void { picker.open = false }
    }

    Picker {
        id: picker
        prompt: "apps"
        placeholder: "Програма, 2+2, ?пошук, github, youtube, claude…"
        lines: 9
        cardWidth: 600
        filterItems: false
        items: root.results
        onCanceled: open = false
        onAccepted: (item, q) => {
            if (item) root.launch(item)
            open = false
        }
    }
}
