# Дизайн-система робочого столу (Material You / Material 3, темна)

Кольори генерує `~/.config/hypr/scripts/matyou.py` зі шпалер (Win+W) у файли:
`waybar/colors.css`, `swaync/colors.css`, `wlogout/colors.css` (GTK @define-color),
`fuzzel/colors.ini`, `foot/colors.ini`, `hypr/conf/colors.lua`, `hypr/hyprlock-colors.conf`.
У стилях використовуються ЛИШЕ ролі кольорів (жодних hex, крім чорних тіней/transparent).

## Ролі
| Роль | Де |
|---|---|
| `surface` | тло робочого столу/терміналу |
| `alpha(surface_container, .85)` | панелі, острівці, попапи (під ними розмиття Hyprland) |
| `surface_container_high` | кнопки, чіпи, картки сповіщень, меню |
| `surface_container_highest` | hover |
| `primary` / `on_primary` | головний акцент: активний робочий стіл, кнопка лаунчера, повзунки, рамка активного вікна, фокус |
| `primary_container` / `on_primary_container` | увімкнені перемикачі, виділення, сесійні кнопки |
| `secondary_container` / `on_secondary_container` | другорядні чіпи (статуси) |
| `tertiary_container` / `on_tertiary_container` | увага: попередження, ігровий режим, режим resize |
| `error_container` / `on_error_container` | критичне: батарея < 10 %, вимкнення |
| `outline_variant` | тонкі рамки 1px, роздільники |
| `on_surface` / `on_surface_variant` | основний / другорядний текст |

## Форма
- Радіуси: **вікна 16px**, **картки/меню 16px**, **великі панелі (swaync, fuzzel, wlogout-кнопки, hyprlock-поле) 24px**, **кнопки/чіпи/острівці — пігулки** (радіус = половина висоти).
- Рамка панелей: `1px solid alpha(@outline_variant, .6)`; активне вікно — градієнт primary→tertiary 2px.
- Тінь плаваючих панелей: `0 4px 16px rgba(0,0,0,.35)`.
- Відступи кратні 4: між острівцями 8, усередині 6–12, відступи вікон 5/10, панель — 8 зверху, 10 з боків.

## Типографіка
- Текст: **Roboto** 13–14px, вага 500, заголовки 700. Годинник 15px 700.
- Іконки: **JetBrainsMono Nerd Font Propo** (nf-md-*), 16–18px у панелі, 20–22px на кнопках.
- Моноширинний (термінал, Neovim): JetBrainsMono Nerd Font.

## Рух
- Переходи 150–200ms `ease-out`; hover — зміна тла + трохи більший радіус.
- Hyprland: криві Material 3 (emphasizedDecel), вікна popin 80%, робочі столи slide.
