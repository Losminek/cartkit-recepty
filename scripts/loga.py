"""Příprava a kontrola souborů log podle BundleChains, BundleFormat a BundleLogo."""

import argparse
import json
import re
import struct
import sys
from pathlib import Path


MAX_BYTES = 64 * 1024
MAX_FILES = 48
MAX_TOTAL = 3 * 1024 * 1024
MAX_EDGE = 1024
ID = re.compile(r"[a-z0-9-]{1,40}")
NAME = re.compile(r"logo-[a-z0-9-]{1,40}\.(?:png|webp)")


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def little(data: bytes, start: int, size: int) -> int:
    return int.from_bytes(data[start:start + size], "little")


def check_dimensions(width: int, height: int) -> None:
    require(1 <= width <= MAX_EDGE and 1 <= height <= MAX_EDGE,
            f"rozměry {width} × {height} mimo 1–{MAX_EDGE} px")


def check_webp(data: bytes, frame: tuple[int, int] | None = None) -> None:
    """Kontroluje hlavičky plátna i skutečného obrazu uvnitř každého ANMF."""
    pos = 0
    canvas = frame
    still = animation = has_frame = False
    while pos < len(data):
        require(pos + 8 <= len(data), "neúplná hlavička bloku WebP")
        tag = data[pos:pos + 4]
        size = little(data, pos + 4, 4)
        start = pos + 8
        pos = start + size + size % 2
        require(pos <= len(data), "neúplný blok WebP")
        chunk = data[start:start + size]
        if tag == b"VP8X":
            require(frame is None and start == 8 and size == 10, "neplatný VP8X")
            canvas = (1 + little(chunk, 4, 3), 1 + little(chunk, 7, 3))
            check_dimensions(*canvas)
        elif tag == b"ANIM":
            require(frame is None and canvas is not None and not still and not animation
                    and size == 6, "neplatný ANIM")
            animation = True
        elif tag == b"ANMF":
            if not animation or canvas is None or size < 16:
                raise ValueError("neplatný ANMF")
            width, height = 1 + little(chunk, 6, 3), 1 + little(chunk, 9, 3)
            x, y = 2 * little(chunk, 0, 3), 2 * little(chunk, 3, 3)
            if x + width > canvas[0] or y + height > canvas[1]:
                raise ValueError("snímek přesahuje plátno WebP")
            check_webp(chunk[16:], (width, height))
            has_frame = True
        elif tag in (b"VP8 ", b"VP8L"):
            require(not animation and not still, "nadbytečný obraz WebP")
            if tag == b"VP8 ":
                require(size >= 10 and chunk[0] & 1 == 0 and chunk[3:6] == b"\x9d\x01*",
                        "neplatná hlavička VP8")
                dims = little(chunk, 6, 2) & 0x3fff, little(chunk, 8, 2) & 0x3fff
            else:
                require(size >= 5 and chunk[0] == 0x2f, "neplatná hlavička VP8L")
                bits = little(chunk, 1, 4)
                dims = 1 + (bits & 0x3fff), 1 + ((bits >> 14) & 0x3fff)
            check_dimensions(*dims)
            require(canvas is None or canvas == dims, "rozměry WebP se neshodují")
            still = True
    require(still or has_frame, "chybí obraz WebP")


def read_logo(path: Path, max_bytes: int) -> bytes:
    require(not path.is_symlink() and path.is_file(), f"{path} není obyčejný soubor")
    with path.open("rb") as stream:
        data = stream.read(max_bytes + 1)
    try:
        require(0 < len(data) <= max_bytes, f"velikost mimo 1–{max_bytes} B")
        if path.suffix == ".png":
            require(len(data) >= 33 and data[:16] == b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR",
                    "neplatná signatura PNG nebo IHDR")
            check_dimensions(*struct.unpack_from(">II", data, 16))
        else:
            require(data[:4] == b"RIFF" and data[8:12] == b"WEBP"
                    and little(data, 4, 4) == len(data) - 8, "neplatná hlavička RIFF/WebP")
            check_webp(data[12:])
    except ValueError as exc:
        raise ValueError(f"{path.name}: {exc}") from exc
    return data


def unique_fields(pairs: list) -> dict:
    obj = dict(pairs)
    require(len(obj) == len(pairs), "duplicitní klíč v chains.json")
    return obj


def process(directory: Path, source: Path | None, max_bytes: int, max_files: int, max_total: int) -> None:
    catalog = directory / "chains.json"
    chains = json.loads(catalog.read_text(encoding="utf-8"), object_pairs_hook=unique_fields)
    require(isinstance(chains, list), "chains.json musí obsahovat pole")
    logos = {}
    references = set()
    for chain in chains:
        require(isinstance(chain, dict), "neplatná položka chains.json")
        if source is not None:
            chain_id = chain.get("chainId")
            require(isinstance(chain_id, str) and ID.fullmatch(chain_id) is not None,
                    f"neplatné chainId: {chain_id!r}")
            png = source / f"{chain_id}.png"
            chain.pop("logoUrl", None)
            chain.pop("logo", None)
            if png.is_symlink() or png.exists():
                name = f"logo-{chain_id}.png"
                chain["logo"] = name
                logos[name] = png
            else:
                print(f"řetězec bez loga: {chain_id}", file=sys.stderr)
        logo = chain.get("logo")
        if logo is not None:
            require(isinstance(logo, str) and NAME.fullmatch(logo) is not None,
                    f"neplatný odkaz logo: {logo!r}")
            references.add(logo)

    if source is None:
        logos = {p.name: p for p in directory.iterdir() if NAME.fullmatch(p.name)}
        require(references == logos.keys(), "odkazy logo v chains.json neodpovídají souborům")
    else:
        used = set(logos.values())
        for png in sorted(source.glob("*.png")):
            if png not in used and png.is_file():
                print(f"nepoužitý soubor PNG: {png.name}", file=sys.stderr)
    require(len(logos) <= max_files, f"více než {max_files} log")
    total = 0
    for name, path in sorted(logos.items()):
        data = read_logo(path, max_bytes)
        total += len(data)
        require(total <= max_total, f"loga přesahují {max_total} B")
        if source is not None:
            (directory / name).write_bytes(data)
    if source is not None:
        catalog.write_text(json.dumps(chains, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sada", type=Path)
    parser.add_argument("--zdroj", type=Path, help="doplnit PNG z tohoto adresáře do pracovní sady")
    parser.add_argument("--max-bytes", type=int, default=MAX_BYTES, help="nejvyšší velikost jednoho loga v B")
    parser.add_argument("--max-files", type=int, default=MAX_FILES, help="nejvyšší počet log")
    parser.add_argument("--max-total", type=int, default=MAX_TOTAL, help="nejvyšší celková velikost log v B")
    args = parser.parse_args()
    try:
        process(args.sada, args.zdroj, args.max_bytes, args.max_files, args.max_total)
    except (OSError, ValueError) as error:
        sys.exit(f"chyba: {error}")
