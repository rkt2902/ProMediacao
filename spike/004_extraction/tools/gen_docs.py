"""Gera 10 variacoes de carta de conducao (frente+verso) e 10 de DUA/certificado de matricula. Sinteticos, dados ficticios."""
import os, json, sys
sys.path.insert(0, os.path.dirname(__file__))
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import gen_cc as g

OUT = os.path.join(os.path.dirname(__file__), "..", "data", "docs"); os.makedirs(OUT, exist_ok=True)
PH = (4032, 3024)
P = [  # pessoa i alinhada com gen_cc.PEOPLE (nome/data nasc iguais ao CC)
  dict(sur="SOUSA", giv="MARIA EXEMPLO", dob="14.05.1980", dobiso="1980-05-14", num="L-1234567 8", issue="03.02.2021", exp="03.02.2036", b="12.06.1999", mat="12-AB-34", marca="TOYOTA", modelo="COROLLA", data="15.03.2018", vin="JTDKBRFU000123456"),
  dict(sur="FERREIRA", giv="JOAO PEDRO TESTE", dob="01.12.1975", dobiso="1975-12-01", num="C-2345678 1", issue="11.09.2019", exp="11.09.2034", b="20.03.1994", mat="45-XY-12", marca="RENAULT", modelo="CLIO", data="02.07.2015", vin="VF15RJL0H12345678"),
  dict(sur="GONCALVES", giv="ANA", dob="30.07.1995", dobiso="1995-07-30", num="P-3456789 4", issue="22.01.2023", exp="22.01.2038", b="05.10.2013", mat="AB-12-CD", marca="VOLKSWAGEN", modelo="GOLF", data="19.11.2022", vin="WVWZZZAUZNP123456"),
  dict(sur="PEREIRA", giv="RUI MIGUEL", dob="29.02.1988", dobiso="1988-02-29", num="L-4567891 2", issue="14.06.2020", exp="14.06.2035", b="30.08.2006", mat="78-12-ZZ", marca="PEUGEOT", modelo="208", data="01.04.2020", vin="VR3UPHNKSLT123456"),
]
F = lambda sz, b=False: ImageFont.truetype(g.SANSB if b else g.SANS, sz)

def carta_front(p, W=1600):
    s = W / 1011; H = int(W * .631); im = Image.new("RGB", (W, H), (205, 222, 235)); d = ImageDraw.Draw(im)
    d.text((40 * s, 20 * s), "CARTA DE CONDUÇÃO / DRIVING LICENCE   PT", font=F(int(24 * s), True), fill=(20, 40, 90))
    rows = [("1.", p["sur"], 40, 80), ("2.", p["giv"], 40, 140), ("3.", p["dob"] + "  LISBOA", 40, 200), ("4a.", p["issue"], 40, 260), ("4b.", p["exp"], 330, 260), ("4c.", "IMT, I.P.", 600, 260),
            ("5.", p["num"], 40, 320), ("8.", "LISBOA", 40, 380), ("9.", "AM A1 B", 40, 440)]
    for k, v, x, y in rows:
        d.text((x * s, y * s), k, font=F(int(24 * s)), fill=(70, 70, 120)); d.text(((x + 45) * s, y * s - 2), v, font=F(int(32 * s), True), fill=(10, 10, 10))
    return im

def carta_back(p, W=1600):
    s = W / 1011; H = int(W * .631); im = Image.new("RGB", (W, H), (205, 222, 235)); d = ImageDraw.Draw(im)
    d.text((40 * s, 20 * s), "9.    10.            11.            12.", font=F(int(24 * s), True), fill=(20, 40, 90))
    cats = [("AM", "03.02.2021", p["exp"]), ("A1", "03.02.2021", p["exp"]), ("B", p["b"], p["exp"])]
    for n, (c, i, e) in enumerate(cats):
        y = (90 + n * 60) * s; d.text((40 * s, y), c, font=F(int(32 * s), True), fill=(10, 10, 10)); d.text((150 * s, y), i, font=F(int(32 * s), True), fill=(10, 10, 10)); d.text((420 * s, y), e, font=F(int(32 * s), True), fill=(10, 10, 10))
    return im

def dua(p, W=1500):
    H = int(W * .70); s = W / 1500; im = Image.new("RGB", (W, H), (246, 246, 238)); d = ImageDraw.Draw(im)
    d.text((50 * s, 30 * s), "CERTIFICADO DE MATRÍCULA / DOCUMENTO ÚNICO AUTOMÓVEL", font=F(int(34 * s), True), fill=(30, 30, 30))
    rows = [("(A) Matrícula", p["mat"]), ("(B) Data da 1.ª matrícula", p["data"]), ("(D.1) Marca", p["marca"]), ("(D.3) Modelo", p["modelo"]), ("(E) N.º de identificação (VIN)", p["vin"]), ("(C.1.1) Titular", p["sur"] + " " + p["giv"])]
    for n, (k, v) in enumerate(rows):
        y = (140 + n * 100) * s; d.text((50 * s, y), k, font=F(int(24 * s)), fill=(90, 90, 90)); d.text((50 * s, y + 32 * s), v, font=F(int(40 * s), True), fill=(10, 10, 10))
    return im

VARS = [  # nome, funcao(im)->imagem final, jpeg q, ficheiro e "foto"?
 ("v01_scan", lambda im: im, 90), ("v02_foto", lambda im: g.place(im, PH, .6, 0, seed=101), 88), ("v03_rot+6", lambda im: g.place(im, PH, .6, 6, seed=102), 88),
 ("v04_rot-12", lambda im: g.place(im, PH, .6, -12, seed=103), 88), ("v05_rot90", lambda im: g.place(im, PH, .6, 90, seed=104), 88), ("v06_rot180", lambda im: g.place(im, PH, .6, 180, seed=105), 88),
 ("v07_desfoque2", lambda im: g.place(im, PH, .6, 3, seed=106).filter(ImageFilter.GaussianBlur(2)), 88), ("v08_ruido20_q35", lambda im: g.noise(g.place(im, PH, .6, -4, seed=107), 20), 35),
 ("v09_baixares", lambda im: g.place(im, (1000, 750), .8, 4, seed=108), 80), ("v10_combo", lambda im: g.perspective(g.place(im, PH, .6, 9, seed=109)).filter(ImageFilter.GaussianBlur(1.5)), 55)]
items = []
for k, (name, fn, q) in enumerate(VARS):
    p = P[k % 4]; pid = k % 4
    for side, im in (("front", carta_front(p)), ("back", carta_back(p))):
        f = f"carta_{name}_{side}.jpg"; fn(im).save(os.path.join(OUT, f), "JPEG", quality=q); items.append(dict(file=f, kind="carta_" + side, p=pid, **p))
    f = f"dua_{name}.jpg"; fn(dua(p)).save(os.path.join(OUT, f), "JPEG", quality=q); items.append(dict(file=f, kind="dua", p=pid, **p))
json.dump(items, open(os.path.join(OUT, "truth.json"), "w"), indent=1); print(len(items), "imagens")
