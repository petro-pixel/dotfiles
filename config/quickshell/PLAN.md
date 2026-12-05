# Перехід на Quickshell — план

Мета: одна оболонка на QML замість waybar + swaync/mako + swayosd + fuzzel-меню + wlogout,
у тій самій дизайн-системі (`~/.config/hypr/DESIGN.md`), без опитування скриптів там, де можна події.
Принцип: **старе не видаляємо, поки нове не пройшло тест**. Перемикач у будь-який момент повертає waybar.

## Етап 0 — інфраструктура
- [x] quickshell 0.3.0 — поки розпакований з .deb у `~/.local/opt/quickshell` (обгортка `~/.local/bin/qs`);
      пізніше краще `sudo apt install quickshell` і прибрати обгортку
- [x] Конфіг: `~/.config/quickshell/shell.qml` (+ модулі в `bar/`, `services/`, `widgets/`)
- [x] Перемикач `~/.config/hypr/scripts/shell.sh quickshell|waybar|toggle|status`
      — стан у `~/.config/hypr/shell.conf`, autostart.lua запускає те, що там записано
- [x] Страховка: якщо quickshell падає 3 рази за хвилину → автоматично waybar + сповіщення
- [ ] `scripts/bar-refresh.sh <модуль>` замість `pkill -RTMIN+N waybar` у скриптах
      (оновлює і waybar, і quickshell; ліміт сигналів 8–12 більше не важливий)

## Етап 1 — бар ✅ (у тесті з 2026-12-04)
Нюанс: `Hyprland.workspaces/monitors` у qs 0.3 + Lua-конфіг 0.56 порожні → `services/HyprState.qml`
(події socket2 + `hyprctl -j` з дебаунсом). Колір `onX` у QML = обробник сигналу → імена `xFg`.
Повна відповідність теперішньому waybar:
- ліво: лаунчер, робочі столи (1–5 постійні, прокрутка), submap, заголовок вікна
- центр: годинник (+ попап-календар), погода, MPRIS (обкладинка, кнопки в попапі)
- право: privacy, запис, мова, статуси (мережа, Bluetooth, гучність, яскравість, батарея),
  трей, ігри, сповіщення (поки що swaync), налаштування, живлення
- Тема: `Theme.qml` читає `~/.config/hypr/colors.json` і стежить за ним → зміна шпалер
  перефарбовує бар плавною анімацією (без SIGUSR2 і чорного спалаху)
- Дані: Hyprland IPC, PipeWire, UPower, MPRIS, SystemTray, Bluetooth — нативно;
  власні JSON (`privacy`, `gamecenter`) — через FileView зі стеженням, без `interval`
- Кліки ведуть туди ж, що й зараз (hyprsettings.py, gamecenter, power-menu…)

## Етап 2 — OSD, сповіщення, живлення ✅ (2026-12-04)
- OSD гучності/яскравості/мови в стилі бару; `osd.sh` викликає `qs ipc call osd show …`
- Сервер сповіщень + центр сповіщень (історія, DND, дії, правила як у swaync:
  приховування дзвінків KDE Connect, звуки через `sound.sh`)
- Переписати виклики `swaync-client` у скриптах на `qs ipc call notifications …`
- Меню живлення замість wlogout / power-menu.sh

## Етап 3 — меню ✅ (2026-12-04)
Усі `fuzzel --dmenu` ідуть через `~/.config/hypr/shim/fuzzel` → menu/Menu.qml (скрипти не змінювались).
Лаунчер — menu/Launcher.qml; game center — gamecenter/GameCenter.qml (daemon лишився в gamecenter.py).
- Лаунчер програм, Copilot quick menu, буфер обміну, телефон, проєктор — замість fuzzel
- Панель game center (зараз GTK layer-shell) — як бічна панель Quickshell, дані з того ж daemon

## Етап 4 — необов'язково
- [x] Екран блокування: lock/Lock.qml (PAM «hyprlock»). Вмикається файлом `~/.config/hypr/lock-engine` = quickshell
      ПІСЛЯ перевірки пароля: `qs ipc call lock test`. До того — hyprlock.
- Overview/Alt+Tab лишаються в Hyprland (плагін hyprtasking + conf/alttab.lua) — це не частина оболонки.
- Екран блокування замість hyprlock
- Overview / Alt+Tab з живими мініатюрами вікон
- findcursor і оверлей дошки

## Етап 5 — прибирання
- Програма налаштувань: сторінки, що правлять waybar/swaync, → налаштування quickshell
- matyou.py: прибрати генерацію для того, що більше не використовується
- `~/dotfiles/sync.sh`, DESIGN.md, видалити waybar/swaync/swayosd/wlogout з автостарту

## Що НЕ переносимо
Програма налаштувань, Soundpad, дошка (GTK-програми) — лишаються, відкриваються з бару.
