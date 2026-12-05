// Заміна `fuzzel --dmenu` для всіх скриптів (Copilot-меню, телефон, буфер, проєктор…).
// Викликає ~/.config/hypr/shim/fuzzel:  qs ipc call menu open '<json>'
//   json: {in, out, prompt, placeholder, lines, width, withNth, acceptNth, search, index}
// Результат: рядок у <out>, код у <out>.done (0 — вибрано, 1 — скасовано).
import QtQuick
import Quickshell
import Quickshell.Io
import qs.widgets

Scope {
    id: root
    property var opts: ({})
    property var raw: []      // [{line, cols, icon}]

    function finish(code, text) {
        if (!opts.out) return
        outFile.path = opts.out
        outFile.setText(text)
        doneFile.path = opts.out + ".done"
        doneFile.setText(String(code))
        picker.open = false
    }

    FileView { id: inFile; blockLoading: true; printErrors: false }
    FileView { id: outFile; printErrors: false; blockWrites: true }
    FileView { id: doneFile; printErrors: false; blockWrites: true }

    IpcHandler {
        target: "menu"
        function open(json: string): void {
            if (picker.open) root.finish(1, "")      // попереднє меню вважається скасованим
            let o = {}
            try { o = JSON.parse(json) } catch (e) { return }
            root.opts = o
            inFile.path = o.in
            inFile.reload()
            const lines = (inFile.text() || "").split("\n").filter(l => l !== "")
            root.raw = lines.map(l => {
                const [main, meta] = l.split("\0")
                const icon = meta && meta.startsWith("icon\x1f") ? meta.slice(5) : ""
                return { line: main, cols: main.split("\t"), icon: icon }
            })
            const nth = (o.withNth || 0) - 1
            picker.items = root.raw.map((r, i) => ({ text: nth >= 0 ? (r.cols[nth] ?? r.line) : r.line, icon: r.icon, idx: i }))
            picker.prompt = o.prompt || ""
            picker.placeholder = o.placeholder || "Пошук…"
            picker.lines = Math.max(1, Math.min(14, o.lines || 10))
            picker.cardWidth = Math.max(380, Math.min(900, (o.width || 40) * 13))
            picker.open = true
            if (o.search) picker.query = o.search
        }
        function close(): void { if (picker.open) root.finish(1, "") }
        function isOpen(): bool { return picker.open }
    }

    Picker {
        id: picker
        onCanceled: root.finish(1, "")
        onAccepted: (item, query) => {
            if (!item) {                       // нічого не збіглося — як fuzzel: повертаємо введений текст
                if (query.trim()) root.finish(0, query); else root.finish(1, "")
                return
            }
            const r = root.raw[item.idx]
            if (root.opts.index) { root.finish(0, String(item.idx)); return }
            const acc = (root.opts.acceptNth || 0) - 1
            root.finish(0, acc >= 0 ? (r.cols[acc] ?? r.line) : r.line)
        }
    }
}
