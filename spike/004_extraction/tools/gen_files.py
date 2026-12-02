"""PDFs digitalizados e DOCX com imagens de CC sinteticos; PDF digital de CC (texto)."""
import os, sys
sys.path.insert(0, os.path.dirname(__file__))
from PIL import Image
import gen_cc as g, gen_cc2 as g2  # gen_cc2 gera tambem os jpg (idempotente)
from docx import Document
from docx.shared import Cm
from reportlab.pdfgen import canvas as rl
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont

OUT = os.path.join(os.path.dirname(__file__), "..", "data", "files"); os.makedirs(OUT, exist_ok=True)
A4 = (1654, 2339)  # 200 dpi
def page(cards, rot=0, noise=False):
    im = Image.new("RGB", A4, (236, 236, 232)); y = 150
    for c in cards:
        c = c.resize((1200, int(1200 * c.height / c.width))); im.paste(c, (227, y)); y += c.height + 120
    if rot: im = im.rotate(rot, expand=True, fillcolor=(236, 236, 232))
    if noise: im = g.noise(im, 10)
    return im
F, V = g2.front(0, 1600), g.card(g.person(0), 1600)
page([F, V]).save(os.path.join(OUT, "scan_1pag_frente_verso.pdf"), "PDF", resolution=200)
page([F]).save(os.path.join(OUT, "tmp1.pdf"), "PDF", resolution=200)
a, b = page([F]), page([V]); a.save(os.path.join(OUT, "scan_2pag.pdf"), "PDF", resolution=200, save_all=True, append_images=[b])
page([F, V], rot=4, noise=True).save(os.path.join(OUT, "scan_1pag_rot4_ruido.pdf"), "PDF", resolution=200)
page([V]).rotate(180).save(os.path.join(OUT, "scan_so_verso_180.pdf"), "PDF", resolution=200)
os.remove(os.path.join(OUT, "tmp1.pdf"))
# docx com 2 imagens (PNG e JPEG) e texto
F.save(os.path.join(OUT, "_f.png")); V.save(os.path.join(OUT, "_v.jpg"), quality=90)
d = Document(); d.add_paragraph("Anexo: cartão de cidadão do cliente (sintético, dados fictícios)")
d.add_picture(os.path.join(OUT, "_f.png"), width=Cm(14)); d.add_paragraph("Verso:"); d.add_picture(os.path.join(OUT, "_v.jpg"), width=Cm(14)); d.save(os.path.join(OUT, "cc_2imagens.docx"))
d = Document(); d.add_paragraph("Relatório sem imagens do CC (sintético)."); d.save(os.path.join(OUT, "so_texto.docx"))
os.remove(os.path.join(OUT, "_f.png")); os.remove(os.path.join(OUT, "_v.jpg"))
# CC digital (PDF com texto, tipo autenticacao.gov) - ficticio
pdfmetrics.registerFont(TTFont("LS", "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf"))
c = rl.Canvas(os.path.join(OUT, "cc_digital.pdf")); c.setFont("LS", 14); c.drawString(60, 780, "REPÚBLICA PORTUGUESA - CARTÃO DE CIDADÃO (cópia digital, FICTÍCIA)")
for n, (k, v) in enumerate([("Apelido(s)", "SOUSA"), ("Nome(s)", "MARIA EXEMPLO"), ("Sexo", "F"), ("Nacionalidade", "PRT"), ("Data de nascimento", "14 05 1980"), ("Número de Identificação Fiscal", g.person(0)["nif"]), ("Validade", "22 03 2031")]):
    c.setFont("LS", 10); c.drawString(60, 740 - n * 24, k); c.setFont("LS", 11); c.drawString(260, 740 - n * 24, v)
c.save()
print(os.listdir(OUT))
