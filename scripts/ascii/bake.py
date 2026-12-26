#!/usr/bin/env python3
"""Grava as animações em ASCII do app a partir de scenes.html.

Uso: python3 -I scripts/ascii/bake.py [cleanup ...]
Precisa do Google Chrome (as cenas usam o three.js de um CDN, só aqui: o app leva apenas os quadros prontos).

Formato .asciimovie (inteiros little-endian): "CYMA", versão u8, colunas u8, linhas u8, quadros/s u8, nº de cores u8, nº de clipes u8;
por clipe: tamanho do nome u8, nome, quadros u16; cores RGB; e um zlib cru com, por quadro, o plano de caracteres
(índice a partir do espaço) e o plano de cor (cor << 3 | brilho), cada byte menos o do quadro anterior do clipe.
"""
import base64, collections, json, pathlib, re, struct, subprocess, sys, tempfile, zlib

ROOT = pathlib.Path(__file__).resolve().parents[2]
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
MODULES = {"cleanup": "limpeza", "performance": "desempenho", "applications": "aplicativos",
           "clutter": "acumulos", "agents": "agentes", "spaceLens": "espaco"}
COLS, COLORS = 100, 32


def record(scene):
    page = (ROOT / "scripts/ascii/scenes.html").as_uri() + f"?bake={scene}&cols={COLS}"
    with tempfile.TemporaryDirectory() as profile:
        dom = subprocess.run([CHROME, "--headless=new", f"--user-data-dir={profile}", "--no-first-run", "--use-angle=metal",
                              "--window-size=1200,800", "--dump-dom", page], capture_output=True, text=True, timeout=110).stdout
    found = re.search(r'<pre id="baked">(.*?)</pre>', dom, re.S)
    if not found:
        sys.exit(f"{scene}: a página não gravou nada")
    return json.loads(found[1])


def pack(movie):
    data, size = base64.b64decode(movie["data"]), movie["cols"] * movie["rows"]
    hues = collections.Counter()
    cells = []
    for i in range(0, len(data), 4):
        r, g, b, glyph = data[i:i + 4]
        top = max(r, g, b)
        if glyph == 0 or top == 0:
            cells.append((0, None, 0))
            continue
        hue = tuple(min(255, round(v * 255 / top / 12) * 12) for v in (r, g, b))
        hues[hue] += 1
        cells.append((glyph, hue, max(0, min(7, round((top / 255 - 0.42) / 0.58 * 7)))))
    palette = [h for h, _ in hues.most_common(COLORS)]
    near = {h: min(range(len(palette)), key=lambda k: sum((a - b) ** 2 for a, b in zip(h, palette[k]))) for h in hues}
    body, at = bytearray(), 0
    for clip in movie["clips"]:
        last_g, last_c = bytes(size), bytes(size)
        for _ in range(clip["frames"]):
            frame = cells[at:at + size]
            at += size
            g = bytes(c[0] for c in frame)
            c = bytes(near[c[1]] << 3 | c[2] if c[0] else 0 for c in frame)
            body += bytes((a - b) & 255 for a, b in zip(g, last_g)) + bytes((a - b) & 255 for a, b in zip(c, last_c))
            last_g, last_c = g, c
    head = b"CYMA" + bytes([1, movie["cols"], movie["rows"], movie["fps"], len(palette), len(movie["clips"])])
    for clip in movie["clips"]:
        name = clip["name"].encode()
        head += bytes([len(name)]) + name + struct.pack("<H", clip["frames"])
    z = zlib.compressobj(9, zlib.DEFLATED, -15)
    return head + b"".join(bytes(h) for h in palette) + z.compress(bytes(body)) + z.flush()


for name in sys.argv[1:] or ["cleanup"]:
    out = ROOT / f"App/Resources/Ascii/{name}.asciimovie"
    out.write_bytes(pack(record(MODULES[name])))
    print(out.name, out.stat().st_size, "bytes")
