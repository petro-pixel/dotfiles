#!/usr/bin/env python3
"""Generate qt6ct color scheme + config from ~/.config/hypr/colors.json (Material You)."""
import configparser, json, os, glob

HOME = os.path.expanduser("~")
SRC = f"{HOME}/.config/hypr/colors.json"
DIR = f"{HOME}/.config/qt6ct"
SCHEME = f"{DIR}/colors/matyou.conf"
CONF = f"{DIR}/qt6ct.conf"
FONT_TAIL = "-1,5,400,0,0,0,0,0,0,0,0,0,0,1"


def n_roles():
    """Qt >= 6.6 has 22 roles (Accent); detect from a bundled scheme if present."""
    for p in glob.glob("/usr/share/qt6ct/colors/*.conf"):
        try:
            for line in open(p):
                if line.startswith("active_colors="):
                    return len(line.split("=", 1)[1].split(","))
        except OSError:
            pass
    return 22


def mix(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def main():
    c = {k: v for k, v in json.load(open(SRC)).items() if isinstance(v, str) and len(v.lstrip("#")) == 6 and k != "wallpaper"}
    rgb = {k: tuple(int(str(v).lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)) for k, v in c.items()}
    hx = lambda t: "#ff%02x%02x%02x" % t
    g = lambda k: rgb[k]
    black = (0, 0, 0)

    def palette(text, ph, hl, hlt, link, accent):
        win = g("surface_container")
        cols = [
            text,                                    # WindowText
            g("surface_container_high"),             # Button
            g("surface_container_highest"),          # Light
            g("surface_container_high"),             # Midlight
            g("surface_dim"),                        # Dark
            g("surface_container_low"),              # Mid
            text,                                    # Text
            g("on_surface"),                         # BrightText
            text,                                    # ButtonText
            g("surface"),                            # Base
            win,                                     # Window
            black,                                   # Shadow
            hl,                                      # Highlight
            hlt,                                     # HighlightedText
            link,                                    # Link
            g("tertiary"),                           # LinkVisited
            g("surface_container_low"),              # AlternateBase
            black,                                   # NoRole
            g("surface_container_highest"),          # ToolTipBase
            g("on_surface"),                         # ToolTipText
            ph,                                      # PlaceholderText
            accent,                                  # Accent
        ]
        return ",".join(hx(x) for x in cols[:n_roles()])

    act = palette(g("on_surface"), g("outline"), g("primary_container"), g("on_primary_container"), g("primary"), g("primary"))
    ina = act
    dis = palette(g("outline"), g("outline_variant"), g("surface_container_high"), g("outline"), g("outline"), g("outline"))

    os.makedirs(os.path.dirname(SCHEME), exist_ok=True)
    with open(SCHEME, "w") as f:
        f.write(f"[ColorScheme]\nactive_colors={act}\ndisabled_colors={dis}\ninactive_colors={ina}\n")

    cp = configparser.RawConfigParser()
    cp.optionxform = str
    cp.read(CONF)
    for s in ("Appearance", "Fonts"):
        if not cp.has_section(s):
            cp.add_section(s)
    ap = cp["Appearance"]
    ap["custom_palette"] = "true"
    ap["color_scheme_path"] = SCHEME
    ap["style"] = "Fusion"
    ap["icon_theme"] = "Yaru-purple-dark"
    ap["standard_dialogs"] = "xdgdesktopportal"
    cp["Fonts"]["general"] = f'"Roboto,11,{FONT_TAIL}"'
    cp["Fonts"]["fixed"] = f'"JetBrainsMono Nerd Font,11,{FONT_TAIL}"'
    with open(CONF, "w") as f:
        cp.write(f, space_around_delimiters=False)


if __name__ == "__main__":
    main()
