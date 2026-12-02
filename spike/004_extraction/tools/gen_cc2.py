"""Casos extra: frente+verso numa imagem, so frente, validade passada, em branco, escuro, outro documento, PDF digitalizado, docx. Dados ficticios."""
import os, json, io, zipfile, sys
sys.path.insert(0, os.path.dirname(__file__))
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import gen_cc as g

OUT = os.path.join(os.path.dirname(__file__), "..", "data", "cc2"); os.makedirs(OUT, exist_ok=True)
PEOPLE_FRONT = {0: ("SOUSA", "MARIA EXEMPLO", "F", "14 05 1980", "22 03 2031"), 1: ("FERREIRA", "JOAO PEDRO TESTE", "M", "01 12 1975", "30 08 2029"),
                2: ("GONCALVES", "ANA", "F", "30 07 1995", "15 01 2033"), 3: ("PEREIRA", "RUI MIGUEL", "M", "29 02 1988", "18 06 2032")}

def front(i, W=1011, expiry=None):
    sur, giv, sex, dob, exp = PEOPLE_FRONT[i % 4]; exp = expiry or exp
    H = int(W * .631); s = W / 1011; im = Image.new("RGB", (W, H), (214, 226, 220)); d = ImageDraw.Draw(im)
    F = lambda sz, b=False: ImageFont.truetype(g.SANSB if b else g.SANS, max(8, int(sz * s)))
    d.text((40 * s, 22 * s), "REPÚBLICA PORTUGUESA", font=F(24, True), fill=(30, 60, 40)); d.text((40 * s, 56 * s), "CARTÃO DE CIDADÃO", font=F(30, True), fill=(30, 60, 40))
    rows = [("Apelido(s) / Surname", sur, 40, 120), ("Nome(s) / Given Name(s)", giv, 40, 200), ("Sexo / Sex", sex, 40, 280), ("Nacionalidade", "PRT", 200, 280),
            ("Data de nascimento", dob, 380, 280), ("Documento n.º", g.person(i)["lines"][0][5:14] + " ZZ", 40, 370), ("Validade", exp, 380, 370)]
    for k, v, x, y in rows:
        d.text((x * s, y * s), k, font=F(16), fill=(80, 80, 80)); d.text((x * s, (y + 22) * s), v, font=F(32, True), fill=(10, 10, 10))
    return im

def expiry_card(i, exp_yymmdd):
    p = g.person(i); l2 = list(p["lines"][1]); l2[8:14] = list(exp_yymmdd); l2[14] = g.chk(exp_yymmdd)
    l2s = "".join(l2); body = l2s[:29]; l2s = body + g.chk(p["lines"][0][5:30] + l2s[0:7] + l2s[8:15] + l2s[18:29]); p["lines"][1] = l2s; return p

PH = (4032, 3024); items = []
def save(name, im, kind, q=88, **kw):
    path = os.path.join(OUT, name + ".jpg"); im.save(path, "JPEG", quality=q); items.append(dict(file=name + ".jpg", kind=kind, size=im.size, **kw)); print(name, im.size)

def both_stack(i, W=2022):
    a, b = front(i, W), g.card(g.person(i), W); im = Image.new("RGB", (W + 80, a.height * 2 + 120), (235, 235, 235)); im.paste(a, (40, 40)); im.paste(b, (40, a.height + 80)); return im
def both_photo(i, angle=0, seed=0, gap=0):
    W, H = PH; bg = g.place(Image.new("RGB", (10, 10)), PH, .01, 0, seed=seed)  # fundo texturizado
    cw = int(W * .42); fa = front(i, 1600).resize((cw, int(cw * .631))).rotate(angle, expand=True, fillcolor=(120, 90, 60)); va = g.card(g.person(i), 1600).resize((cw, int(cw * .631))).rotate(angle, expand=True, fillcolor=(120, 90, 60))
    bg.paste(fa, (int(W * .04), int(H * .12))); bg.paste(va, (int(W * .54), int(H * .45))); return bg

def meta(i, **k):
    p = g.person(i); return dict(mrz=p["lines"], nif=p["nif"], front=PEOPLE_FRONT[i % 4], **k)
save("both_01_stack_scan", both_stack(0), "both", **meta(0))
save("both_02_stack_scan_rot3", both_stack(1).rotate(3, expand=True, fillcolor=(235, 235, 235)), "both", **meta(1))
save("both_03_photo", both_photo(2, 0, 31), "both", **meta(2))
save("both_04_photo_rot8", both_photo(3, 8, 32), "both", **meta(3))
save("both_05_photo_blur1", both_photo(0, -5, 33).filter(ImageFilter.GaussianBlur(1.5)), "both", **meta(0))
save("both_06_stack_jpeg30", both_stack(2, 1400), "both", q=30, **meta(2))
# fronte e verso individuais (para "so um lado")
save("front_01", g.place(front(1, 2022), PH, .55, 4, seed=41), "front_only", **meta(1))
save("front_02", g.place(front(2, 2022), PH, .55, -7, seed=42), "front_only", **meta(2))
save("front_03_scan", front(3, 1011), "front_only", **meta(3))
save("verso_01", g.place(g.card(g.person(0), 2022), PH, .55, 6, seed=43), "verso_only", **meta(0))
save("verso_02_scan", g.card(g.person(3), 1011), "verso_only", **meta(3))
# validade passada (digitos de controlo corretos)
for k, (i, e) in enumerate([(0, "231105"), (1, "250228"), (2, "260930")]):
    p = expiry_card(i, e); im = g.card(p, 2022); save(f"expired_0{k+1}", g.place(im, PH, .55, (k - 1) * 4, seed=50 + k), "expired", mrz=p["lines"], nif=p["nif"], expiry=e)
# validade futura muito proxima (nao deve dar expirado)
p = expiry_card(3, "270115"); save("expiring_01", g.place(g.card(p, 2022), PH, .55, 2, seed=55), "valid_close", mrz=p["lines"], nif=p["nif"], expiry="270115")
# em branco, escuro, claro, fora de foco total, minimo de resolucao
rs = np.random.RandomState(5)
save("blank_01_white", Image.new("RGB", PH, (250, 250, 250)), "blank"); save("blank_02_grey_noise", Image.fromarray(np.clip(rs.normal(128, 3, (3024, 4032, 3)), 0, 255).astype("uint8")), "blank")
dark = g.place(g.card(g.person(1), 2022), PH, .55, 3, seed=60); a = np.array(dark).astype(np.float32) * 0.07; save("dark_01", Image.fromarray(a.astype("uint8")), "dark")
light = g.place(g.card(g.person(1), 2022), PH, .55, 3, seed=61); a = np.clip(np.array(light).astype(np.float32) * 0.5 + 170, 0, 255); save("bright_01", Image.fromarray(a.astype("uint8")), "bright")
# outro tipo de documento (pagina de texto, imagem)
def textpage(title, lines, W=1700, H=2200):
    im = Image.new("RGB", (W, H), (250, 250, 247)); d = ImageDraw.Draw(im); d.text((120, 100), title, font=ImageFont.truetype(g.SANSB, 54), fill=(10, 10, 10))
    for n, l in enumerate(lines): d.text((120, 240 + n * 52), l, font=ImageFont.truetype(g.SANS, 34), fill=(20, 20, 20))
    return im
save("other_01_recibo", textpage("Recibo de vencimento (sintético)", [f"Rubrica {n}   Vencimento base   1.234,56 €   Descontos 12,00 €" for n in range(30)]), "other")
save("other_02_carta", g.place(textpage("Carta de condução (sintética)", ["Categoria B", "Validade 2030-01-01", "Nome Fictício Teste"] * 6, 1200, 800), PH, .6, 5, seed=70), "other")
json.dump(items, open(os.path.join(OUT, "truth.json"), "w"), indent=1)
