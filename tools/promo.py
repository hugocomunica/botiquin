import subprocess, os
import os, sys
S = os.environ.get("SHOTS", "shots")
D = os.environ.get("OUT", "docs")
B = "/Applications/Brave Browser.app/Contents/MacOS/Brave Browser"

T = {
 "en": dict(name="Medic", tag="for Mac", sub="Check, understand and fix your Mac,<br>without the scary stuff.",
            foot="Free · open source · beta", foot2="Nothing leaves your Mac",
            feat_title="Everything your Mac needs, in plain words",
            f=[("Diagnosis in one look", "Six checks and what to do about each one."),
               ("Disk health from the drive itself", "Life left, temperature, errors and speed."),
               ("Free up space, safely", "Everything goes to the Trash first. You choose."),
               ("First aid that tells you how", "Step-by-step guides for your Mac's own chip.")],
            ld="Light or dark: it follows your Mac.",
            shots=dict(diag="diagnosis", disks="disks", space="space", aid="firstaid")),
 "es": dict(name="Botiquín", tag="para Mac", sub="Revisa, entiende y arregla tu Mac,<br>sin sustos.",
            foot="Gratis · código abierto · beta", foot2="Nada sale de tu Mac",
            feat_title="Todo lo que tu Mac necesita, en palabras claras",
            f=[("Diagnóstico de un vistazo", "Seis comprobaciones y qué hacer con cada una."),
               ("La salud del disco, del propio disco", "Vida restante, temperatura, errores y velocidad."),
               ("Libera espacio sin miedo", "Todo pasa antes por la Papelera. Eliges tú."),
               ("Primeros auxilios paso a paso", "Guías para el chip de tu propio Mac.")],
            ld="Claro u oscuro: sigue a tu Mac.",
            shots=dict(diag="diagnostico-es", disks="disks-es", space="space-es", aid="firstaid-es")),
}

CSS = """
*{margin:0;box-sizing:border-box}
body{font-family:-apple-system,'SF Pro Display',sans-serif;-webkit-font-smoothing:antialiased;overflow:hidden}
.dark{background:radial-gradient(1200px 700px at 75% 30%,#1f2a3d 0%,#121620 55%,#0b0e14 100%);color:#f2f3f7}
.win{position:absolute;border-radius:12px;overflow:hidden;box-shadow:0 30px 80px rgba(0,0,0,.55),0 0 0 1px rgba(255,255,255,.08)}
.win.lightw{box-shadow:0 30px 80px rgba(0,0,0,.35),0 0 0 1px rgba(0,0,0,.08)}
.win img{display:block;width:100%}
.dots{position:absolute;left:1.6%;top:1.4%;display:flex;gap:.65%;width:100%}
.dots i{display:block;width:1%;aspect-ratio:1;border-radius:50%}
.icon{width:84px;height:84px;border-radius:20px;background:linear-gradient(160deg,#3ee06d,#22b14c);display:flex;align-items:center;justify-content:center;box-shadow:0 10px 30px rgba(48,209,88,.35)}
.icon b{font:900 60px/1 -apple-system;color:#0c2614;margin-top:-6px}
h1{white-space:nowrap;font-size:72px;font-weight:800;letter-spacing:-1.5px;margin-top:26px}
h1 span{font-size:34px;font-weight:600;color:#9ba0ad;letter-spacing:0;margin-left:10px}
.sub{font-size:28px;line-height:1.3;color:#c7cad3;margin-top:18px}
.foot{font-size:22px;font-weight:700;color:#30d158;margin-top:30px}
.foot2{font-size:18px;color:#9ba0ad;margin-top:8px}
.beta{display:inline-block;font-family:-apple-system,sans-serif;font-style:normal;font-size:15px;font-weight:800;line-height:1;letter-spacing:1px;color:#ffc069;background:#3a2e14;padding:6px 9px;border-radius:99px;vertical-align:middle;margin-left:12px;position:relative;top:-14px}
"""

def win(src, left, top, width, light=False, crop=None, z=1):
    h = f"height:{crop}px;" if crop else ""
    return (f'<div class="win {"lightw" if light else ""}" style="left:{left}px;top:{top}px;width:{width}px;{h}z-index:{z}">'
            f'<img src="file://{S}/{src}.png" style="object-fit:cover;object-position:top">'
            f'<div class="dots"><i style="background:#ff5f57"></i><i style="background:#febc2e"></i><i style="background:#28c840"></i></div></div>')

def render(name, html, w, h):
    p = f"{D}/{name}.html"
    open(p, "w").write(f"<html><head><meta charset=utf-8><style>{CSS}</style></head><body class=dark style='width:{w}px;height:{h}px;position:relative'>{html}</body></html>")
    subprocess.run([B, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=2",
                    f"--window-size={w},{h}", f"--screenshot={D}/{name}.png", f"file://{p}"], capture_output=True)

for lang, t in T.items():
    s = t["shots"]
    text = (f'<div style="position:absolute;left:70px;top:150px;width:470px">'
            f'<div style="display:flex;align-items:center;gap:18px"><div class="icon"><b>+</b></div><i class="beta" style="top:0;margin:0">BETA</i></div>'
            f'<h1>{t["name"]}<span>{t["tag"]}</span></h1>'
            f'<div class="sub">{t["sub"]}</div><div class="foot">{t["foot"]}</div><div class="foot2">{t["foot2"]}</div></div>')
    # Hero: dark window in front, light window behind
    hero = text + win(f'{s["disks"]}-light', 720, 40, 640, light=True, z=1) + win(f'{s["diag"]}-dark', 560, 190, 700, z=2)
    render(f"hero-{lang}", hero, 1400, 760)

    # Social preview 1280x640 (GitHub)
    soc = (text.replace("top:150px", "top:110px")) + win(f'{s["diag"]}-dark', 600, 70, 640, z=2)
    render(f"social-preview-{lang}", soc, 1280, 640)

    # Features grid
    cards = ""
    pos = [(60, 170), (720, 170), (60, 760), (720, 760)]
    keys = ["diag", "disks", "space", "aid"]
    for (x, y), k, (ti, de) in zip(pos, keys, t["f"]):
        cards += (f'<div style="position:absolute;left:{x}px;top:{y}px;width:620px">'
                  f'<div style="font-size:26px;font-weight:800">{ti}</div>'
                  f'<div style="font-size:18px;color:#9ba0ad;margin:6px 0 18px">{de}</div></div>')
        cards += win(f'{s[k]}-dark', x, y + 80, 620, crop=375 if k == "space" else 430)
    feat = (f'<div style="position:absolute;left:60px;top:60px;font-size:44px;font-weight:800;letter-spacing:-.8px">{t["feat_title"]}</div>'
            + cards)
    render(f"features-{lang}", feat, 1400, 1300)

    # Light and dark, side by side, overlapping
    ld = (f'<div style="position:absolute;left:0;right:0;top:46px;text-align:center;font-size:40px;font-weight:800">{t["ld"]}</div>'
          + win(f'{s["diag"]}-light', 60, 140, 700, light=True, z=1) + win(f'{s["diag"]}-dark', 640, 230, 700, z=2))
    render(f"light-dark-{lang}", ld, 1400, 820)
print("done")
