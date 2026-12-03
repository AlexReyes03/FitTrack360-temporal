#!/usr/bin/env python3
"""Gráficos de la ficha de tiendas de FitTrack360 (REL-01, #343).

Genera, de forma reproducible y a partir del arte de marca y de las capturas
originales del emulador:

- docs/distribucion/graficos/icono-512.png          ícono de alta resolución de Play (512×512, PNG de 32 bits)
- docs/distribucion/graficos/grafico-funciones.png  gráfico de funciones de Play (1024×500, PNG de 24 bits sin alfa)
- docs/distribucion/capturas/play/NN-*.png          capturas de teléfono 1080×1920 (9:16) con un título

Requisitos: python3 con Pillow (`python3 -m pip install Pillow`) y Flutter
(la tipografía es Roboto, la misma que usa la app en Android, y se toma de la
caché del SDK). Uso, desde la raíz del repositorio:

    python3 scripts/store-assets.py

Las capturas originales (1080×2400) están en docs/distribucion/capturas/originales/
y se toman con el procedimiento de docs/distribucion/capturas/README.md.
"""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
BRAND = ROOT / "fit_track_360" / "assets" / "brand"
DIST = ROOT / "docs" / "distribucion"
ORIGINALS = DIST / "capturas" / "originales"
PLAY_SHOTS = DIST / "capturas" / "play"
GRAPHICS = DIST / "graficos"

# Tokens de fit_track_360/docs/design-system.md (Liquid Glass oscuro).
BG_DEEP = (7, 8, 12)
BG_MID = (13, 16, 23)
TEXT_PRIMARY = (248, 250, 252)
TEXT_SECONDARY = (161, 161, 170)
ACCENT_SILVER = (212, 212, 216)
GLASS_BORDER = (255, 255, 255, 31)  # glass.border: blanco 12 %

# Título y subtítulo de cada captura (mismo orden que los archivos originales).
CAPTIONS = {
    "01-inicio": ("Tu día en un vistazo", "Calorías, macros y tu último entrenamiento."),
    "02-entrenos": ("Registra cada entrenamiento", "Historial con series, duración y notas."),
    "03-tracker": ("Entrena con guía", "Rutinas, cronómetro y descanso entre series."),
    "04-comidas": ("Controla lo que comes", "Calorías y macros de cada comida."),
    "05-progreso": ("Mide tu progreso", "Peso, medidas y fotos a lo largo del tiempo."),
    "06-ejercicio": ("Técnica de cada ejercicio", "Más de 1,300 ejercicios con imagen y pasos."),
    "07-perfil": ("Tus metas, a tu medida", "Metas diarias, unidades y privacidad."),
    "08-login": ("Tu cuenta, protegida", "Inicio de sesión seguro y datos solo tuyos."),
}


def roboto(weight: str, size: int) -> ImageFont.FreeTypeFont:
    out = subprocess.run(
        ["mise", "exec", "--", "flutter", "--version", "--machine"],
        cwd=ROOT / "fit_track_360",
        capture_output=True,
        text=True,
        check=False,
    )
    if out.returncode != 0:
        out = subprocess.run(
            ["flutter", "--version", "--machine"], capture_output=True, text=True, check=True
        )
    flutter_root = Path(json.loads(out.stdout)["flutterRoot"])
    font = flutter_root / "bin" / "cache" / "artifacts" / "material_fonts" / f"Roboto-{weight}.ttf"
    return ImageFont.truetype(str(font), size)


_FONTS: dict[tuple[str, int], ImageFont.FreeTypeFont] = {}


def font(weight: str, size: int) -> ImageFont.FreeTypeFont:
    key = (weight, size)
    if key not in _FONTS:
        _FONTS[key] = roboto(weight, size)
    return _FONTS[key]


def backdrop(width: int, height: int) -> Image.Image:
    """Fondo vertical bg.deep → bg.mid → bg.deep con viñeta suave."""
    img = Image.new("RGB", (width, height), BG_DEEP)
    px = img.load()
    for y in range(height):
        t = y / max(1, height - 1)
        k = 1 - abs(t - 0.45) / 0.55
        k = max(0.0, min(1.0, k))
        color = tuple(round(BG_DEEP[i] + (BG_MID[i] - BG_DEEP[i]) * k) for i in range(3))
        for x in range(width):
            px[x, y] = color
    glow = Image.new("L", (width, height), 0)
    ImageDraw.Draw(glow).ellipse(
        (width * 0.1, -height * 0.25, width * 0.9, height * 0.45), fill=26
    )
    glow = glow.filter(ImageFilter.GaussianBlur(radius=max(width, height) // 8))
    img.paste(Image.new("RGB", (width, height), (255, 255, 255)), (0, 0), glow)
    return img


def rounded_mask(size: tuple[int, int], radius: int) -> Image.Image:
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size[0] - 1, size[1] - 1), radius, fill=255)
    return mask


def draw_centered(draw: ImageDraw.ImageDraw, y: int, text: str, fnt, fill, width: int) -> int:
    box = draw.textbbox((0, 0), text, font=fnt)
    draw.text(((width - (box[2] - box[0])) / 2 - box[0], y), text, font=fnt, fill=fill)
    return y + (box[3] - box[1])


def phone_screenshot(src: Path, title: str, subtitle: str) -> Image.Image:
    width, height = 1080, 1920
    canvas = backdrop(width, height).convert("RGBA")
    draw = ImageDraw.Draw(canvas)
    y = draw_centered(draw, 96, title, font("Bold", 68), TEXT_PRIMARY, width)
    draw_centered(draw, y + 34, subtitle, font("Regular", 38), TEXT_SECONDARY, width)

    shot = Image.open(src).convert("RGB")
    target_h = 1560
    target_w = round(shot.width * target_h / shot.height)
    shot = shot.resize((target_w, target_h), Image.LANCZOS)
    x = (width - target_w) // 2
    top = height - target_h - 60
    radius = 56

    shadow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        (x - 6, top + 18, x + target_w + 6, top + target_h + 30), radius, fill=(0, 0, 0, 200)
    )
    canvas = Image.alpha_composite(canvas, shadow.filter(ImageFilter.GaussianBlur(28)))
    canvas.paste(shot, (x, top), rounded_mask(shot.size, radius))
    ImageDraw.Draw(canvas).rounded_rectangle(
        (x - 1, top - 1, x + target_w, top + target_h), radius, outline=GLASS_BORDER, width=3
    )
    return canvas.convert("RGB")


def feature_graphic() -> Image.Image:
    width, height = 1024, 500
    canvas = backdrop(width, height)
    # Solo el emblema: logo-no-bg.png trae debajo el texto «FIT TRACK 360»,
    # que se recorta porque el nombre ya va al lado con la grafía oficial.
    logo = Image.open(BRAND / "logo-no-bg.png").convert("RGBA")
    emblem = logo.crop(logo.getchannel("A").crop((0, 0, logo.width, 420)).getbbox())
    size = 300
    emblem = emblem.resize((size, size), Image.LANCZOS)
    canvas.paste(emblem, (84, (height - size) // 2), emblem)

    draw = ImageDraw.Draw(canvas)
    x = 430
    draw.text((x, 150), "FitTrack360", font=font("Bold", 76), fill=TEXT_PRIMARY)
    lines = ["Entrenamientos, alimentación", "y progreso en un solo lugar."]
    y = 262
    for line in lines:
        draw.text((x, y), line, font=font("Regular", 34), fill=ACCENT_SILVER)
        y += 46
    draw.line((x, 252, x + 120, 252), fill=(255, 255, 255), width=3)
    return canvas


def store_icon() -> Image.Image:
    # Mismo arte que el ícono de la app (flutter_launcher_icons, icon-ios.png).
    # Play aplica su propia máscara redondeada: se entrega cuadrado y sin transparencia.
    icon = Image.open(BRAND / "icon-ios.png").convert("RGBA")
    flat = Image.new("RGBA", icon.size, BG_DEEP + (255,))
    flat.alpha_composite(icon)
    return flat.resize((512, 512), Image.LANCZOS)


def main() -> int:
    GRAPHICS.mkdir(parents=True, exist_ok=True)
    PLAY_SHOTS.mkdir(parents=True, exist_ok=True)

    store_icon().save(GRAPHICS / "icono-512.png", optimize=True)
    feature_graphic().save(GRAPHICS / "grafico-funciones.png", optimize=True)

    originals = sorted(ORIGINALS.glob("*.png"))
    if not originals:
        print(f"No hay capturas en {ORIGINALS.relative_to(ROOT)}", file=sys.stderr)
        return 1
    for src in originals:
        if src.stem not in CAPTIONS:
            print(f"Sin título para {src.name}; agrega una entrada en CAPTIONS.", file=sys.stderr)
            return 1
        title, subtitle = CAPTIONS[src.stem]
        phone_screenshot(src, title, subtitle).save(PLAY_SHOTS / src.name, optimize=True)

    for path in [GRAPHICS / "icono-512.png", GRAPHICS / "grafico-funciones.png", *sorted(PLAY_SHOTS.glob("*.png"))]:
        with Image.open(path) as im:
            print(f"{path.relative_to(ROOT)}  {im.size[0]}×{im.size[1]}  {im.mode}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
