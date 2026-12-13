"""Kontaktní archy výchozích dlaždic CartKit před úpravou (r2) a po úpravě podle loga/zdroje.tsv."""

import argparse
import csv
import re
from collections import Counter
from pathlib import Path
from typing import cast

from PIL import Image, ImageDraw, ImageFont, ImageOps

ROOT = Path(__file__).resolve().parents[1]
CATALOG = Path("shared/src/commonMain/kotlin/cz/cartkit/shared/chain/ChainCatalog.kt")
# StorePlastic, varianta Plastic.Tile. Velikost Boxu před ContentScale.Fit.
WIDTH, HEIGHT = 230, round(230 / 1.586)
LOGO_BOX = round(WIDTH * .74), round(HEIGHT * .68)
RGB = tuple[int, int, int]
RGBA = tuple[int, int, int, int]


def dominant(logo: Image.Image) -> RGB:
    counts: Counter[RGB] = Counter()
    for count, pixel in logo.getcolors(logo.width * logo.height) or []:
        r, g, b, alpha = cast(RGBA, pixel)  # volající předává RGBA
        if alpha > 8:
            counts[r, g, b] += count
    if not counts:
        raise ValueError("logo bez viditelných pixelů")
    return max(counts, key=lambda rgb: (counts[rgb], rgb))


def luminance(rgb: RGB) -> float:
    linear = []
    for value in rgb:
        v = value / 255
        linear.append(v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4)
    return sum(v * weight for v, weight in zip(linear, (.2126, .7152, .0722)))


def contrast(foreground: RGB, background: RGB) -> float:
    low, high = sorted((luminance(foreground), luminance(background)))
    return (high + .05) / (low + .05)


def catalog_colors(app: Path) -> dict[str, RGB]:
    entries = re.findall(r'Chain\("([a-z0-9-]+)",\s*"[^"]+",\s*0xFF([0-9A-Fa-f]{6}),',
                         (app / CATALOG).read_text(encoding="utf-8"))
    return {chain: (int(hexrgb[:2], 16), int(hexrgb[2:4], 16), int(hexrgb[4:], 16))
            for chain, hexrgb in entries}


def draw_sheet(ids: list[str], colors: dict[str, RGB], logos: Path, ratios: list[float],
               title: str, subtitle: str, output: Path, prefix: str = "") -> None:
    cols, gap, header, row_height = 5, 16, 86, HEIGHT + 46
    paper, ink = "#F5F5F3", "#202020"
    sheet = Image.new("RGB", (cols * (WIDTH + gap) + gap,
                              header + ((len(ids) + cols - 1) // cols) * row_height), paper)
    draw = ImageDraw.Draw(sheet)
    regular = ImageFont.truetype("DejaVuSans.ttf", 16)
    bold = ImageFont.truetype("DejaVuSans-Bold.ttf", 16)
    draw.text((gap, 12), title, font=ImageFont.truetype("DejaVuSans-Bold.ttf", 27), fill=ink)
    draw.text((gap, 51), subtitle, font=regular, fill=ink)
    for index, (chain, ratio) in enumerate(zip(ids, ratios, strict=True)):
        x = gap + index % cols * (WIDTH + gap)
        y = header + index // cols * row_height
        draw.rounded_rectangle((x, y, x + WIDTH - 1, y + HEIGHT - 1),
                               radius=round(WIDTH * .037), fill=colors[chain])
        with Image.open(logos / f"{prefix}{chain}.png") as file:
            mark = ImageOps.contain(file.convert("RGBA"), LOGO_BOX, Image.Resampling.LANCZOS)
        sheet.paste(mark, (x + (WIDTH - mark.width) // 2, y + (HEIGHT - mark.height) // 2), mark)
        draw.text((x, y + HEIGHT + 6), chain, font=bold, fill=ink)
        label = f"{ratio:.2f} : 1".replace(".", ",")
        draw.text((x + WIDTH, y + HEIGHT + 6), label, font=regular, anchor="ra", fill=ink)
    sheet.save(output)


def main(app: Path, output: Path) -> None:
    source = ROOT / "loga"
    colors = catalog_colors(app)
    present = {p.stem for p in source.glob("*.png")}
    ids = [chain for chain in colors if chain in present]
    originals = ROOT / "vydani/r2"
    with (source / "zdroje.tsv").open(encoding="utf-8", newline="") as stream:
        plates = {row["id"]: row["podlozka"] for row in csv.DictReader(stream, delimiter="\t")}
    if len(ids) != 39 or set(ids) != present or not present <= plates.keys():
        raise ValueError("nesoulad katalogu, PNG a evidence podložek")

    before, after = [], []
    print("id\tdominantni\tdlazdice\tpred\tpo")
    for chain in ids:
        with Image.open(originals / f"logo-{chain}.png") as original:
            ink = dominant(original.convert("RGBA"))
        bg = colors[chain]
        before.append(contrast(ink, bg))
        if plates[chain]:
            # Vzorek plně krycí plochy již vyrenderované podložky.
            with Image.open(source / f"{chain}.png") as padded:
                r, g, b, alpha = cast(RGBA, padded.convert("RGBA").getpixel((padded.width // 2, 2)))
                if alpha != 255:
                    raise ValueError(f"{chain}: vzorek podložky není krycí")
                bg = (r, g, b)
        after.append(contrast(ink, bg))
        print(f"{chain}\t#{bytes(ink).hex().upper()}\t#{bytes(colors[chain]).hex().upper()}"
              f"\t{before[-1]:.2f}\t{after[-1]:.2f}")
    output.mkdir(exist_ok=True, parents=True)
    draw_sheet(ids, colors, originals, before, "Loga na výchozích dlaždicích",
               "Před úpravou   /   Kontrast převládající barvy loga vůči dlaždici",
               output / "44-arch-pred.png", prefix="logo-")
    draw_sheet(ids, colors, source, after, "Kontrastní podložky · finální výběr",
               "Po úpravě   /   Kontrast původní barvy loga vůči podložce nebo dlaždici",
               output / "44-arch-po.png")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--aplikace", type=Path, required=True, help="místní repo Nakupy")
    parser.add_argument("--vystup", type=Path, default=ROOT / "prace")
    args = parser.parse_args()
    main(args.aplikace, args.vystup)
