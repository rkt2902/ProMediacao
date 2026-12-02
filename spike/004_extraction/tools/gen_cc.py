"""Gera 20 imagens sinteticas do verso de um CC (dados ficticios) com variacoes. Sem dados reais.
Fonte da MRZ: Liberation Mono Bold (NAO e OCR-B: limitacao documentada no relatorio)."""
import os, json, random, math
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageEnhance

OUT = os.path.join(os.path.dirname(__file__), "..", "data", "cc")
os.makedirs(OUT, exist_ok=True)
FD = "/usr/share/fonts/truetype/liberation/"
MONO = FD + "LiberationMono-Bold.ttf"; SANS = FD + "LiberationSans-Regular.ttf"; SANSB = FD + "LiberationSans-Bold.ttf"

def chk(s):
    w = [7, 3, 1]; t = 0
    for i, ch in enumerate(s):
        v = int(ch) if ch.isdigit() else (ord(ch) - 55 if ch.isalpha() else 0)
        t += v * w[i % 3]
    return str(t % 10)

def nif_valid(base8):
    s = sum(int(d) * (9 - i) for i, d in enumerate(base8)); c = 11 - s % 11
    return base8 + str(0 if c >= 10 else c)

def pad(s, n): return (s + "<" * n)[:n]

PEOPLE = [
    ("SOUSA", ["MARIA", "EXEMPLO"], "800514", "F", "310322", "12345678", "ZZ4", "12345678"),
    ("FERREIRA", ["JOAO", "PEDRO", "TESTE"], "751201", "M", "290830", "23456789", "ZY1", "23456789"),
    ("GONCALVES", ["ANA"], "950730", "F", "330115", "34567891", "ZZ7", "34567891"),
    ("PEREIRA", ["RUI", "MIGUEL"], "880229", "M", "320618", "45678912", "ZX3", "45678912"),
]
def person(i):
    sur, giv, dob, sex, exp, doc, zz, nifbase = PEOPLE[i % 4]
    docn = doc + "0"            # 9 chars
    l1 = "I<PRT" + docn + chk(docn) + pad(zz, 15)
    l2body = dob + chk(dob) + sex + exp + chk(exp) + "PRT" + pad("", 11)
    l2 = l2body + chk(l1[5:30] + l2body[0:7] + l2body[8:15] + l2body[18:29])
    l3 = pad(sur + "<<" + "<".join(giv), 30)
    assert len(l1) == len(l2) == len(l3) == 30, (len(l1), len(l2), len(l3))
    nif = nif_valid(nifbase[:8] if len(nifbase) >= 8 else nifbase)
    return dict(lines=[l1, l2, l3], nif=nif, ss="12" + str(random.Random(i).randrange(10**8, 10**9)).zfill(9)[:9],
                utente=str(random.Random(i + 9).randrange(10**8, 10**9)))

def card(p, W=1011):
    """cartao verso em W x (W*0.631) (85.6x54 mm)"""
    H = int(W * 0.631); s = W / 1011
    im = Image.new("RGB", (W, H), (222, 226, 214)); d = ImageDraw.Draw(im)
    # fundo de seguranca tosco (linhas finas)
    for y in range(0, H, int(7 * s) or 1): d.line([(0, y), (W, y + int(30 * s))], fill=(212, 218, 206), width=1)
    f = lambda sz, b=False: ImageFont.truetype(SANSB if b else SANS, max(8, int(sz * s)))
    d.text((40 * s, 28 * s), "VERSO (SINTÉTICO - DADOS FICTÍCIOS)", font=f(20, True), fill=(60, 60, 60))
    rows = [("Número de Identificação Fiscal", p["nif"]), ("Número de Segurança Social", p["ss"]),
            ("Número de Utente de Saúde", p["utente"]), ("Filiação", "Fictício Pai e Fictícia Mãe"), ("Morada", "Rua Exemplo 1, Lisboa")]
    y = 80 * s
    for k, v in rows:
        d.text((40 * s, y), k, font=f(15), fill=(90, 90, 90)); d.text((40 * s, y + 20 * s), v, font=f(26, True), fill=(20, 20, 20)); y += 64 * s
    mf = ImageFont.truetype(MONO, int(41 * s)); y = H - 190 * s
    for ln in p["lines"]:
        d.text((40 * s, y), ln, font=mf, fill=(15, 15, 15)); y += 56 * s
    return im

def place(cardim, canvas_wh, scale, angle, bg=(120, 90, 60), seed=0):
    W, H = canvas_wh; r = random.Random(seed)
    bgim = Image.new("RGB", (W, H), bg); a = np.array(bgim).astype(np.int16)
    a += np.random.RandomState(seed).randint(-18, 18, a.shape[:2] + (1,)); bgim = Image.fromarray(np.clip(a, 0, 255).astype("uint8"))
    cw = int(W * scale); c2 = cardim.resize((cw, int(cw * cardim.height / cardim.width)), Image.LANCZOS)
    c2 = c2.rotate(angle, expand=True, resample=Image.BICUBIC, fillcolor=bg)
    bgim.paste(c2, ((W - c2.width) // 2, (H - c2.height) // 2)); return bgim

def jpeg(im, q, path):
    im.save(path, "JPEG", quality=q)

def noise(im, sigma, seed=1):
    a = np.array(im).astype(np.float32); a += np.random.RandomState(seed).normal(0, sigma, a.shape)
    return Image.fromarray(np.clip(a, 0, 255).astype("uint8"))

def shadow(im, strength=0.55):
    a = np.array(im).astype(np.float32); h, w = a.shape[:2]
    g = np.linspace(1, strength, w)[None, :, None]; return Image.fromarray(np.clip(a * g, 0, 255).astype("uint8"))

def perspective(im, k=0.08):
    w, h = im.size
    coeffs = (1, k, 0, 0, 1 + k * 0.3, 0, 0, k / w * 0.5)
    return im.transform((w, h), Image.PERSPECTIVE, coeffs, Image.BICUBIC, fillcolor=(120, 90, 60))

PHONE = (4032, 3024)
specs = []  # (nome, descricao, funcao)
def add(name, desc, fn): specs.append((name, desc, fn))

c = lambda i: card(person(i), 2022)
add("01_scan_300dpi", "scan limpo 1011px", lambda: card(person(0), 1011))
add("02_scan_600dpi", "scan limpo 2022px", lambda: card(person(1), 2022))
add("03_foto_limpa", "foto 12MP limpa, cartao 55%", lambda: place(c(2), PHONE, .55, 0, seed=3))
add("04_rot+5", "foto 12MP rot +5", lambda: place(c(3), PHONE, .55, 5, seed=4))
add("05_rot-8", "foto 12MP rot -8", lambda: place(c(0), PHONE, .55, -8, seed=5))
add("06_rot+12", "foto 12MP rot +12", lambda: place(c(1), PHONE, .55, 12, seed=6))
add("07_rot-15", "foto 12MP rot -15", lambda: place(c(2), PHONE, .55, -15, seed=7))
add("08_rot90", "foto 12MP rot 90", lambda: place(c(3), PHONE, .55, 90, seed=8))
add("09_rot180", "foto 12MP rot 180", lambda: place(c(0), PHONE, .55, 180, seed=9))
add("10_rot270", "foto 12MP rot 270", lambda: place(c(1), PHONE, .55, 270, seed=10))
add("11_desfoque_leve", "desfoque gauss r=2", lambda: place(c(2), PHONE, .55, 3, seed=11).filter(ImageFilter.GaussianBlur(2)))
add("12_desfoque_forte", "desfoque gauss r=8", lambda: place(c(3), PHONE, .55, -4, seed=12).filter(ImageFilter.GaussianBlur(8)))
add("13_ruido_12", "ruido sigma 12", lambda: noise(place(c(0), PHONE, .55, 2, seed=13), 12))
add("14_ruido_30", "ruido sigma 30", lambda: noise(place(c(1), PHONE, .55, -6, seed=14), 30))
add("15_jpeg_q40", "JPEG q40", lambda: place(c(2), PHONE, .55, 7, seed=15))
add("16_jpeg_q15_pequeno", "JPEG q15, 1600px", lambda: place(c(3), (1600, 1200), .6, -5, seed=16))
add("17_baixa_res_800", "baixa res 800x600", lambda: place(c(0), (800, 600), .7, 4, seed=17))
add("18_baixa_res_480", "muito baixa res 480x360", lambda: place(c(1), (480, 360), .75, 0, seed=18))
add("19_combo_persp", "rot 10 + persp + desfoque 2 + JPEG q50", lambda: perspective(place(c(2), PHONE, .55, 10, seed=19)).filter(ImageFilter.GaussianBlur(2)))
add("20_combo_180_sombra", "rot 188 + ruido 15 + sombra", lambda: shadow(noise(place(c(3), PHONE, .55, 188, seed=20), 15)))

def main():
    JPQ = {"15_jpeg_q40": 40, "16_jpeg_q15_pequeno": 15, "19_combo_persp": 50}
    meta = []
    for i, (name, desc, fn) in enumerate(specs):
        im = fn(); person_i = {1: 0, 2: 1}.get(i, i % 4)
        # pessoa usada: reconstruir por indice conforme add (ver c(n)); guardamos no JSON a partir do nome
        path = os.path.join(OUT, name + ".jpg"); im.save(path, "JPEG", quality=JPQ.get(name, 88))
        meta.append(dict(file=name + ".jpg", desc=desc, size=im.size, bytes=os.path.getsize(path)))
        print(name, im.size, os.path.getsize(path) // 1024, "KB")
    # qual pessoa em cada imagem (ordem de add)
    who = [0, 1, 2, 3, 0, 1, 2, 3, 0, 1, 2, 3, 0, 1, 2, 3, 0, 1, 2, 3]
    for m, w in zip(meta, who):
        p = person(w); m["mrz"] = p["lines"]; m["nif"] = p["nif"]
    json.dump(meta, open(os.path.join(OUT, "truth.json"), "w"), indent=1)

if __name__ == '__main__':
    main()
