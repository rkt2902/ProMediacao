"""Gera PDFs sinteticos (caderneta predial e condicoes particulares) com texto portugues. Sem dados reais."""
import os, random, io, json
from reportlab.lib.pagesizes import A4
from reportlab.pdfgen import canvas
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "data", "pdf")
os.makedirs(OUT, exist_ok=True)
pdfmetrics.registerFont(TTFont("LS", "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf"))
pdfmetrics.registerFont(TTFont("LSB", "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"))

CADERNETA = [
    ("Serviço de Finanças", "Lisboa 3 (Código 1117)"),
    ("Tipo de prédio", "Urbano - Habitação"),
    ("Artigo matricial", "U-4521"),
    ("Morada", "Rua das Flores, n.º 27, 3.º Esq., 1200-195 Lisboa"),
    ("Freguesia", "Santa Maria Maior"),
    ("Área bruta de construção", "112,50 m²"),
    ("Ano de construção", "1987"),
    ("Valor patrimonial tributário", "187.340,00 €"),
    ("Titular (fictício)", "Maria Exemplo Teste"),
    ("NIF do titular", "123 456 789"),
]
CP = [
    ("Seguradora", "Seguradora Exemplo, S.A. (NIF 500 000 000)"),
    ("Apólice n.º", "0012345678-ZX"),
    ("Tomador do seguro", "Maria Exemplo Teste"),
    ("Data de início", "01/03/2026"),
    ("Data de fim", "28/02/2027"),
    ("Capital Edifício", "185.000,00 €"),
    ("Capital Recheio", "32.500,50 €"),
    ("Franquia (danos por água)", "250,00 €"),
    ("Prémio Total", "412,37 €"),
    ("Morada do risco", "Rua das Flores, n.º 27, 3.º Esq., 1200-195 Lisboa"),
    ("Coberturas", "Incêndio, Raio e Explosão; Tempestades; Danos por Água; Roubo ou Furto Qualificado"),
]

LOREM = ("Cláusula {n}. A presente apólice rege-se pelas Condições Gerais e Particulares, "
         "pela legislação portuguesa aplicável e pelo disposto no Decreto-Lei n.º 72/2008. "
         "Em caso de sinistro o tomador deve comunicar no prazo de 8 dias; a indemnização é paga em euros (€). ")

def page_fields(c, title, fields, y0=780):
    c.setFont("LSB", 16); c.drawString(50, y0, title)
    y = y0 - 40
    for k, v in fields:
        c.setFont("LS", 10); c.setFillGray(0.35); c.drawString(50, y, k)
        c.setFont("LSB", 11); c.setFillGray(0); c.drawString(230, y, v)
        y -= 24
    return y

def noise_png(w, h, seed):
    r = random.Random(seed)
    img = Image.frombytes("RGB", (w, h), bytes(r.getrandbits(8) for _ in range(w * h * 3)))
    b = io.BytesIO(); img.save(b, "PNG"); b.seek(0); return b

def make(name, title, fields, filler_pages=0, noise_pages=0):
    path = os.path.join(OUT, name)
    c = canvas.Canvas(path, pagesize=A4, pageCompression=0)
    y = page_fields(c, title, fields)
    c.setFont("LS", 9)
    for i in range(12):
        c.drawString(50, y - 14 * i, (LOREM.format(n=i + 1))[:120])
    c.showPage()
    for p in range(filler_pages):
        c.setFont("LS", 9)
        for i in range(55):
            c.drawString(50, 800 - 14 * i, (LOREM.format(n=p * 55 + i))[:125])
        c.showPage()
    from reportlab.lib.utils import ImageReader
    for p in range(noise_pages):
        c.drawImage(ImageReader(noise_png(1500, 1500, p)), 20, 20, 550, 550)
        c.setFont("LS", 9); c.drawString(50, 800, f"Anexo digitalizado {p+1} - Prémio (€) 1.234,56")
        c.showPage()
    c.save()
    print(name, round(os.path.getsize(path) / 1e6, 2), "MB")

make("caderneta.pdf", "Caderneta Predial Urbana (SINTÉTICA)", CADERNETA)
make("cp_small.pdf", "Condições Particulares - Multirriscos Habitação (SINTÉTICA)", CP)
make("cp_1mb.pdf", "Condições Particulares - Multirriscos Habitação (SINTÉTICA)", CP, filler_pages=40, noise_pages=0)
make("cp_10mb.pdf", "Condições Particulares - Multirriscos Habitação (SINTÉTICA)", CP, filler_pages=60, noise_pages=2)
json.dump({"caderneta": CADERNETA, "cp": CP}, open(os.path.join(OUT, "expected.json"), "w"), ensure_ascii=False, indent=1)
