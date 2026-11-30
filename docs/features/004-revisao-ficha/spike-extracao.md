# Spike 004a: leitura dos documentos no navegador

Data: 30/11/2026. Código descartável em `spike/004_extraction/` (README de 5 linhas; resultados brutos em `spike/004_extraction/results/`). Tudo medido, nada estimado, exceto onde está escrito. **Todas as imagens e PDFs são sintéticos, com dados fictícios. Nenhum dado real.**

## Veredictos

| Pergunta | Veredicto | Número que decide |
|---|---|---|
| CC no mediador (MRZ validada em ≥ 85% de 20 imagens, < 20 s) | **PASSA** (sobre dados sintéticos; ver limitações) | 18/20 = 90%; máximo 3,5 s (MRZ + NIF) |
| Texto de PDF no navegador | **PASSA** com pdf.js (pdfrx também funciona) | 12 MB lidos em 0,28 s (pdf.js) |
| Cliente no telemóvel, 1. tempo (limiar ~8 s) | **PASSA por pouco** | MRZ média 3,9 s, máx 7,7 s a 4x |
| Cliente, 2. qualidade barata (desfoque, brilho, resolução) | **PASSA** | 0 falsos avisos em 66 boas; 0,2 s a 4x |
| Cliente, 3. "é um CC?" por MRZ na faixa de baixo | **PASSA como aviso, FALHA como bloqueio** | 29/33 versos detetados; 0 falsos "é CC" |
| Bloqueio: em branco | PASSA | 0/13 falsos positivos, 3/3 apanhados |
| Bloqueio: resolução mínima absoluta | PASSA | 0/66 falsos positivos |
| Bloqueio: CC fora da validade pela MRZ validada | PASSA | 0/31 falsos positivos, 3/3 apanhados |
| Bloqueio: só um lado presente | **FALHA** | 3/6 falsos positivos (50%) |
| Bloqueio: PDF de outro tipo de documento | PASSA para PDF com texto; não provado para digitalizados | 0/5 falsos positivos, n pequeno |
| Carta de condução | **PASSA** (sintético) | nascimento 8/10, validade 10/10, cat. B 10/10, 0 errados |
| DUA / certificado de matrícula | **PASSA** (sintético) | matrícula 8/10, data 9/10, 0 errados; VIN só 4/10 |
| .docx | Funciona | zip 27 ms, JPG 78 ms, 2 imagens lidas |
| PDF digitalizado | Funciona | 2,8 a 3,8 s por página a 1x |

Se o CC falhasse, a decisão já tomada seria ficar manual. Não falhou, mas ver "Limitações" antes de contar com 90% em fotos reais.

## 1. Texto de PDF (opção A pdf.js, opção B pdfrx)

PDFs sintéticos (ReportLab, Liberation Sans): caderneta predial e condições particulares multirriscos, com rótulos e valores portugueses (acentos, "185.000,00 €", datas dd/mm/aaaa, "Prémio Total"). Variantes de 1,1 MB (96 páginas) e 12,2 MB (62 páginas + 1 imagem de ruído). Chromium headless, sem throttling, 3 corridas.

| | pdf.js 4.10.38 (JS interop) | pdfrx 3.2.0 (pdfium wasm) |
|---|---|---|
| Licença | Apache-2.0 | MIT (pdfium: BSD-3/Apache-2.0) |
| Acrescenta ao bundle | 1,73 MB bruto, **0,50 MB gzip** (`pdf.min.mjs` 0,35 + worker 1,38) | 5,37 MB bruto, **2,4 MB gzip** (`pdfium.wasm` 5,23 + worker 0,14) + código Dart |
| Caderneta/CP (70 KB) | 75 a 85 ms | 12 a 27 ms depois do arranque |
| 1,1 MB, 96 páginas | 460 a 480 ms | 1,4 s |
| 12,2 MB, 62 páginas | 270 a 300 ms | 0,85 a 1,0 s |
| Com CPU 4x (só thread principal; o pdf.js lê num worker não abrandado, por isso o número quase não mede) | 390 a 640 ms | 2,8 a 4,8 s |
| Bloqueia a interface? | Não: maior tarefa longa 0 ms (1x), 148 ms (4x) | Não: corre em worker |
| Posições | Sim: `transform` e `width` por item (página, x, y, largura, altura) | Sim: `fragments[].bounds` por página (esq., topo, dir., fundo) |
| Acentos, €, vírgula decimal | Certo | Certo |
| Pedidos externos | 0 | 0 com `--no-web-resources-cdn` (sem essa flag o Flutter pede o CanvasKit ao `gstatic.com`) |

Extração de rótulo para valor (mini-dicionário de 12 rótulos, por linha e coordenada x): na caderneta 4 de 4 campos (morada, área, ano, artigo); nas CP 9 de 9 (apólice, tomador, datas, capital edifício, capital recheio, franquia, prémio, morada). "185.000,00 €" para 185000 e "412,37 €" para 412,37 normalizados corretamente. A caixa do valor (página, x, y, w, h) sai diretamente.

Os dois cumprem o critério 4.6 (< 10 s para 10 MB) com folga de 10x. **Recomendação:** pdf.js, mais rápido (3x), 5x mais leve e dá a mesma caixa. pdfrx só compensa se a revisão também precisar de **mostrar** o PDF ao lado da ficha dentro do Flutter (o mesmo pacote dá visualizador e texto); nesse caso decidir a favor do pdfrx e aceitar +2,4 MB gzip. Nota: o 12 MB gerado é texto + 1 imagem; PDFs de 10 MB digitalizados não têm texto e caem no caminho OCR (secção 4).

## 2. OCR do CC no navegador do mediador

Pilha: tesseract.js 5.1.1 (Apache-2.0), core wasm SIMD+LSTM, modelo `por` "best_int" do pacote `@tesseract.js-data/por` (1,39 MB), tudo em `web/vendor/` e servido do mesmo servidor. O tesseract.js corre sempre num Web Worker. Pedidos de rede de uma corrida completa: **0 externos**; só `worker.min.js`, `tesseract-core-simd-lstm.wasm.js` e `por.traineddata.gz`, todos locais. Chromium headless, desktop, 1x.

Pipeline medido: decodificar e reduzir para 1600 px (`createImageBitmap` + canvas); qualidade; orientação por projeção de pixels escuros (0/180 contra 90/270) e inclinação por maximização da variância das linhas (de -20 a 20°, passo 1° e refinamento 0,2°); rodar; OCR com `psm 6` e lista de caracteres `A-Z0-9<` para a MRZ; se não validar, tenta 180°; análise TD1 com correção de confusões por posição (O/0, I/1, T/7...) e dígitos de controlo (7-3-1); depois, opcionalmente, 2.ª passagem de texto livre (`psm 3`) para o NIF (checksum mod 11).

Conjunto: 20 imagens sintéticas do verso (cartão desenhado com Pillow, 4 pessoas fictícias, MRZ TD1 com dígitos de controlo corretos, NIF com checksum válido), 15 fotos de 12 MP (4032x3024) com o cartão a 55% da largura sobre fundo texturizado.

| # | Imagem | Variação | MRZ validada | Strict (4 CD) | Nome MRZ | NIF | Rot./inclin. detetada | Passagens | Total x1 (ms) | MRZ x1 (ms) | MRZ x4 (ms) | Faixa x1 (ms) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 01_scan_300dpi.jpg | scan limpo 1011px | sim | sim | certo | certo | 0° | 1 | 1735 | 992 | 4226 | 609 |
| 2 | 02_scan_600dpi.jpg | scan limpo 2022px | sim | sim | certo | certo | 0° | 1 | 2062 | 1047 | 4397 | NÃO (1184) |
| 3 | 03_foto_limpa.jpg | foto 12MP limpa, cartao 55% | sim | não | certo | certo | 0° | 1 | 1640 | 919 | 3012 | 631 |
| 4 | 04_rot+5.jpg | foto 12MP rot +5 | sim | não | certo | vazio | -5° | 1 | 1754 | 970 | 3209 | 653 |
| 5 | 05_rot-8.jpg | foto 12MP rot -8 | sim | sim | certo | certo | 8° | 1 | 1853 | 986 | 2932 | 723 |
| 6 | 06_rot+12.jpg | foto 12MP rot +12 | sim | sim | certo | certo | -12° | 1 | 2150 | 1210 | 3446 | 707 |
| 7 | 07_rot-15.jpg | foto 12MP rot -15 | sim | não | certo | vazio | 15° | 1 | 2104 | 1169 | 3816 | 686 |
| 8 | 08_rot90.jpg | foto 12MP rot 90 | sim | sim | certo | certo | 90/270, 0° | 1 | 1803 | 1052 | 3292 | 654 |
| 9 | 09_rot180.jpg | foto 12MP rot 180 | sim | sim | certo | certo | 0° | 2 | 2962 | 2120 | 6871 | 1116 |
| 10 | 10_rot270.jpg | foto 12MP rot 270 | sim | sim | certo | certo | 90/270, 0° | 2 | 2332 | 1599 | 5638 | 1032 |
| 11 | 11_desfoque_leve.jpg | desfoque gauss r=2 | sim | não | certo | certo | -3° | 1 | 1671 | 890 | 2982 | 683 |
| 12 | 12_desfoque_forte.jpg | desfoque gauss r=8 | NÃO | não | — | vazio | 4° | 2 | 2339 | 1660 | 6515 | NÃO (794) |
| 13 | 13_ruido_12.jpg | ruido sigma 12 | sim | sim | certo | certo | -2° | 1 | 2119 | 1010 | 2924 | 716 |
| 14 | 14_ruido_30.jpg | ruido sigma 30 | sim | sim | certo | certo | 6° | 1 | 1951 | 1003 | 3012 | 749 |
| 15 | 15_jpeg_q40.jpg | JPEG q40 | sim | não | certo | certo | -7° | 1 | 1798 | 980 | 3554 | 613 |
| 16 | 16_jpeg_q15_pequeno.jpg | JPEG q15, 1600px | sim | sim | certo | certo | 5° | 1 | 1441 | 716 | 2765 | 572 |
| 17 | 17_baixa_res_800.jpg | baixa res 800x600 | sim | não | certo | vazio | -4° | 1 | 1016 | 587 | 1684 | 354 |
| 18 | 18_baixa_res_480.jpg | muito baixa res 480x360 | NÃO | não | — | vazio | 0° | 2 | 909 | 638 | 2268 | NÃO (329) |
| 19 | 19_combo_persp.jpg | rot 10 + persp + desfoque 2 + JPEG q50 | sim | não | certo | certo | -9.8° | 1 | 1664 | 855 | 3076 | 719 |
| 20 | 20_combo_180_sombra.jpg | rot 188 + ruido 15 + sombra | sim | não | certo | certo | -8° | 2 | 3484 | 2407 | 7692 | 1459 |

"MRZ validada" = os dígitos de controlo do n.º do documento, da data de nascimento e da validade batem (são estes que protegem os campos extraídos). "Strict" acrescenta o dígito composto; falha em 10 das 18 porque o OCR erra um carácter no campo opcional da linha 1 (que não alimenta nenhum campo). Em todas as 18 validadas, n.º do documento, nascimento e validade coincidem com o valor gerado e o **nome da linha 3 também** (18/18); o nome não tem dígito de controlo, por isso o cruzamento com a frente (4.18) continua necessário. **0 falsos positivos de validação** (nenhuma MRZ validada com campos errados). Os 2 falhanços são as 2 imagens que nenhum humano leria bem: desfoque gaussiano de 8 px a 12 MP e 480x360.

Resultado: **18/20 = 90%** (critério 85%). Tempo por imagem, 1x: total com passagem do NIF média 1,94 s, mediana 1,85 s, **máximo 3,48 s** (critério 20 s); só MRZ média 1,14 s, máximo 2,41 s. NIF lido e certo em 15/20, errado 0, vazio 5 (o verso rodado ou pequeno perde as etiquetas; vazio é aceitável, errado não houve). Orientação: texto vertical (90/270) detetado nas 2 imagens; 180 resolvido pela 2.ª tentativa (o dobro do tempo: imagens 9 e 20); inclinações estimadas a menos de 1° do valor real em 0 a 15°. Pré-processamento (orientação 13 ms, qualidade 30 ms médias).

**Endireitar pela MRZ ou por deteção de orientação:** funciona o que se testou, a deteção de orientação por projeção (barata, 13 ms) mais a MRZ como confirmação de 180°. Não foi preciso o OSD do Tesseract (teria outro ficheiro de 10 MB). A MRZ como "prova" de que a rotação está certa é exatamente a 4.20.

**Carregamento e origem do modelo:** worker mais modelo `por` carregados em 273 a 322 ms (ficheiro local, sem cache). O modelo `eng` best_int tem 2,95 MB e não é necessário (a MRZ usa a lista `A-Z0-9<`). Tudo vem dos assets da app; **nada de CDN em runtime** (confirmado pelo registo de pedidos: 0 externos). Para isso o tesseract.js recebe `workerPath`, `corePath`, `langPath` próprios e `cacheMethod: 'none'` (ou deixar a cache do navegador tratar dos ficheiros estáticos).

**Memória** (RSS do Chromium): 400 MB sem nada, 469 MB com o worker e o modelo, +25 a 60 MB por foto lida (o coletor de lixo atrasa), 595 MB depois de 3 fotos de 12 MP; ao fazer `worker.terminate()` desce para 494 MB (liberta cerca de 100 MB). Cumpre 4.22 desde que o worker se termine ao fechar a revisão; não se grava nada em disco (`cacheMethod: 'none'` e sem IndexedDB).

## 3. Mesma leitura no telemóvel do cliente

**Medição honesta:** o `Emulation.setCPUThrottlingRate` do CDP **não abranda Web Workers** (medido: um ciclo num worker 536 ms sem throttling e 516 ms a 4x, na thread principal 449 para 2243 ms). O tesseract.js corre num worker, por isso o throttling do Chrome não mede o OCR. Fiz assim: a thread principal (decodificação, qualidade, orientação) com o throttling do CDP a 4x e viewport Pixel 5; o OCR (mesmo wasm, mesmas vistas que o pipeline entrega ao Tesseract, exportadas) em Node com o CPU limitado a 1 núcleo partilhado, calibrado para 4,3x (benchmark de 508 para 2202 ms). Não é um Chrome num telemóvel real: é um proxy, a confirmar num Android de gama média.

1. **Tempo no telemóvel (limiar ~8 s): PASSA por pouco.**
   - OCR da MRZ, imagem inteira, 4x: média 3,87 s, mediana 3,29 s, **máximo 7,69 s**, 0 acima de 8 s, 4 acima de 5 s (as rodadas 180/270 e os scans grandes que precisam de 2 passagens). Carregar o modelo: 1,1 a 1,3 s.
   - Só a faixa de baixo (45% inferiores): média 2,65 s, mediana 2,35 s, máx. 5,22 s; 17/20 em vez de 18/20 (a 02, scan de 2022 px, falha com a faixa).
   - Antes disso, decodificar mais qualidade a 4x: mediana 195 ms, máx. 307 ms (a 1x: 96 e 163 ms).
   - **Não cabe** acrescentar a passagem do NIF ou da frente no cliente: nas 6 imagens com frente e verso juntos, só a passagem de texto custa 3,5 a 7,9 s a 4x, mais 3,5 a 6,1 s da MRZ (total 7 a 14 s). No cliente: só MRZ na faixa.
2. **Qualidade barata sem OCR: PASSA.** Em canvas, imagem reduzida a 800 px: média e desvio da luminância, fração escura e clara, e a variância do Laplaciano por blocos de 32x32 (percentil 90, porque o cartão tem blocos com texto e o fundo não). Tempo 30 ms médios a 1x.

   | Verificação | Limiar proposto | Apanha | Falsos avisos |
   |---|---|---|---|
   | Desfoque forte | variância do Laplaciano p90 < 150 | desfoque de 8 px a 12 MP (valor 20) | 0/66 imagens legíveis (o mínimo legível é 269, desfoque de 2 px) |
   | Muito escura | luminância média < 35 | 1/1 (média 7,6) | 0/66 (mínimo legível 94,5, com sombra) |
   | Em branco / sem conteúdo | desvio padrão < 12 | 3/3 (branco, cinza com ruído, escuro) | 0/66 (mínimo legível 25) |
   | Resolução mínima | lado maior < 700 px ou menor < 480 px | 480x360 | 0/66 (mínimo legível 800x600) |

   "Brilho excessivo" **não** se propõe: um scan de página branca tem média 210 a 240 e uma foto sobre-exposta ainda leu a MRZ (bright_01). Desfoque leve (2 px) não é avisado e a MRZ lê-se na mesma. Os limiares vêm de imagens geradas por mim: têm de ser recalibrados com fotos reais antes de bloquear.
3. **"É um CC?" com uma passagem na faixa de baixo: PASSA como aviso, FALHA como bloqueio.** Faixa de 45% a 100% da altura, `psm 6`, MRZ validada. Em versos (20 do conjunto principal e 13 do segundo conjunto: verso, validade passada, sobre-exposto, ou frente e verso na mesma imagem): **29/33 = 88%** detetados, tempo médio 0,75 s a 1x (mediana 0,71 s, máx. 1,46 s) contra 1,14 s da leitura completa; a 4x média 2,65 s. Sem MRZ validada em imagens que **não** são o verso (3 frentes, 2 páginas de texto, 3 em branco/escuras): **0 falsos "é um CC"**. Mas 12% dos versos seriam dados como "não é um CC" por erro: serve para avisar ("não conseguimos confirmar o documento, quer enviar na mesma?"), não para impedir.
   - Armadilha medida: uma página de texto corrido (recibo) demora 9,5 s a 1x e **34,6 s a 4x** a tentar ler uma MRZ, e uma imagem de ruído cinzento 47 s. Obrigatório: fazer as verificações baratas (em branco, escuro) **antes** do OCR e pôr um limite de tempo (10 s no cliente) que termina o worker e devolve "não foi possível verificar", sem bloquear nada.

## 4. Mais formatos

**Uma só imagem com frente e verso (6 imagens: 3 em scan empilhado, 3 em foto com os dois cartões):** MRZ validada em 5/6 (a falhada é um JPEG de qualidade 30 a 1400 px); frente reconhecida (≥ 3 de 9 palavras: "CARTÃO DE CIDADÃO", "NACIONALIDADE", "APELIDO", "DATA DE NASCIMENTO"...) em 4/6 a 1600 px; os dois lados detetados em **3/6**. Em 5/5 das imagens com MRZ validada, o nome e a data de nascimento da MRZ aparecem no texto lido da frente (cruzamento). A 2400 px a frente sobe para 5/6 mas a MRZ falha em mais duas (02 e 06): é preciso tentar várias escalas, o que dobra o tempo. Tempo a 1x: 1,9 a 3,5 s (MRZ + texto). A 4x: MRZ 3,5 a 6,1 s mais texto 3,5 a 7,9 s: ver secção 3.

**PDF digitalizado (pdf.js renderiza a página, depois a mesma leitura):** 1 página frente+verso, 2 páginas (frente, verso), 1 página rodada 4° com ruído, 1 página só verso a 180°: **4/4 com a MRZ validada e o NIF certo** na(s) página(s) do verso; a página só com a frente é reconhecida como frente (9 palavras), sem MRZ. Render 63 a 100 ms por página a 200 dpi; total 2,8 a 3,8 s por página a 1x (inclui a passagem de texto). Um PDF digital de CC (texto) é reconhecido como CC (8 de 9 palavras, NIF válido) em 85 ms sem OCR.

**.docx:** é um zip. Extrair `word/media/*` e `word/document.xml` com **fflate** (MIT, 90 KB bruto, 20 KB gzip) demorou 27 ms; converter PNG para JPG por canvas (qualidade 0,92) 78 ms para 2 imagens (PNG 80 KB, JPG 221 KB); cada imagem leu-se em 2,1 s; total 4,3 s. O `.docx` com o CC (PNG da frente e JPEG do verso) deu frente reconhecida (9 palavras) e verso com MRZ validada e NIF certo; o `.docx` sem imagens devolveu só texto em 3 ms. Proposta: fflate por JS interop, porque a conversão para JPG tem de ser feita por canvas (JS) de qualquer forma e evita passar bytes grandes entre Dart e JS. Em Dart puro serve o pacote `archive` (MIT); **não o medi**. Fora de âmbito (vão para manual): imagens EMF/WMF, `.doc` antigo, documentos protegidos por palavra-passe.

**Falsos positivos dos detetores de bloqueio (imagens boas):**

| Detetor | Falsos positivos | Verdadeiros positivos |
|---|---|---|
| Em branco | 0/13 boas do 2.º conjunto (0/66 no conjunto de qualidade) | 3/3 |
| Resolução mínima absoluta | 0/66 | 1/1 (480x360) |
| CC fora da validade pela MRZ validada | 0/31 (18 legíveis do 1.º conjunto + 13 do 2.º; inclui um CC que expira em 15/01/2027, não marcado) | 3/3 |
| Só um lado presente | **3/6 (50%)** em imagens com os dois lados | 3/3 frentes sem MRZ, 2/2 versos sem frente |
| PDF de outro tipo de documento (CC em PDF classificado como "não é CC") | 0/5 (4 digitalizados e 1 digital) | caderneta e CP (digitais) 2/2 classificadas como não CC |

"Só um lado presente" não pode bloquear: depende de reconhecer palavras da frente num cartão pequeno dentro de uma foto. Pode servir de aviso. "PDF de outro tipo" está provado só para PDF com texto; para digitalizados de outro documento só testei páginas de texto como imagem (0 falsos "é CC").

## 5. Carta de condução e DUA / certificado de matrícula (desktop, sem bloqueios)

10 variações de cada, as mesmas do CC (digitalização, foto, rotações de 6, -12, 90 e 180°, desfoque 2 px, ruído com JPEG q35, baixa resolução 1000x750, combinado com perspetiva). Carta: frente e verso separados (20 imagens). Âncoras: "1." a "5." com datas validadas (4a antes de 4b, 4b até 15 anos depois da emissão, nascimento com 16 a 110 anos); verso: linha que começa por "B" e primeira data (coluna 10), rejeitada se a idade for inferior a 17 anos. DUA: rótulos "(A) Matrícula", "(B) Data da 1.ª matrícula", "(D.1) Marca", "(D.3) Modelo", "(E) VIN"; matrícula com os 4 formatos portugueses; marca confirmada contra lista de 33 marcas; VIN com 17 caracteres sem I, O, Q (sem dígito de controlo ISO 3779, que na Europa não é obrigatório). O OCR repete com outra segmentação (`psm` 3, 4, 6) e rotação a 180° se faltarem campos-chave; leituras em conflito ficam vazias. Tempo por imagem: média 1,17 s, máximo 3,26 s.

| Campo | Certo | Errado | Vazio |
|---|---|---|---|
| Carta 1 apelido | 10/10 | 0 | 0 |
| Carta 2 nome | 10/10 | 0 | 0 |
| **Carta 3 data de nascimento** | **8/10** | **0** | 2 |
| Carta 4a emissão | 9/10 | 0 | 1 |
| **Carta 4b validade** | **10/10** | **0** | 0 |
| Carta 5 n.º da carta | 10/10 | 0 | 0 |
| **Carta categoria B, 1.ª emissão (coluna 10, verso)** | **10/10** | **0** | 0 |
| **DUA matrícula** | **8/10** | **0** | 2 |
| DUA marca | 9/10 | 0 | 1 |
| DUA modelo | 10/10 | 0 | 0 |
| DUA data da 1.ª matrícula | 9/10 | 0 | 1 |
| DUA VIN | 4/10 | 0 | 6 |

Cruzamento com o CC: apelido, nome e data de nascimento iguais aos da MRZ em 8/10 cartas (os 2 restantes eram leituras vazias, não conflitos); essa coincidência sobe a confiança, e o contrário (conflito) deve mostrar os dois valores e nunca escolher. Como não houve nenhum campo errado nesta amostra, **não ficou provado** que o cruzamento apanha erros: não injetei erros de OCR.

- **Carta de condução: PASSA** (nascimento 80%, validade 100%, categoria B 100%, 0% errados). O verso só lê a linha "B" com `psm 6`; com `psm 3` (usado na frente) só 4/10.
- **DUA / certificado de matrícula: PASSA** (matrícula 80%, data 90%, 0% errados). VIN não é campo-chave e falha em 6/10 (sempre vazio, nunca errado, por o OCR inserir ou trocar um carácter).
- 10 imagens por documento não provam "< 5% errados": com 0 erros em 10, o limite superior a 95% é cerca de 26%. Passa o critério mas a evidência é fraca; um 80% no limiar (nascimento e matrícula) com leitura de fotos reais pode cair.
- Os leitores foram afinados depois de ver os primeiros resultados na mesma geração sintética (ancoras sem ponto, ordem 1-2-3 quando o OCR perde os números, `psm 6` no verso). Layouts reais da carta e do DUA/certificado diferem do que desenhei, por isso o 80% a 100% é um teto.

## 6. Recomendação

**Bibliotecas (todas Apache-2.0 ou MIT, sem servidor nem API de terceiros em runtime):**
- PDF com texto: **pdf.js 4.10.x** (pdfjs-dist) por JS interop; pdfrx só se o Flutter precisar de mostrar PDF.
- OCR: **tesseract.js 5.1.1** com modelo `por` best_int (1,39 MB) e lista `A-Z0-9<` na passagem da MRZ. A 7.0.0 existe, não testada.
- .docx: **fflate** por JS interop.
- Validações (dígitos de controlo da MRZ, NIF mod 11, IBAN, matrícula, VIN): em Dart na app, a partir dos valores lidos; o JS só devolve texto e caixas.

**Arquitetura:**
1. Dois workers no navegador: o do pdf.js (já vem) e o do Tesseract, criado **só ao abrir o primeiro item de imagem/CC** e terminado ao fechar a revisão (`worker.terminate()` liberta cerca de 100 MB). Nunca o criar para PDFs com texto.
2. Pipeline por imagem: `createImageBitmap` e redução a 1600 px; verificações baratas (em branco, escuro, resolução, desfoque); orientação por projeção e inclinação; MRZ em `psm 6` com lista de caracteres, na faixa de baixo no cliente e na imagem inteira no mediador, tentando 180° se falhar; passagem de texto (NIF, frente) só no mediador.
3. Resultado em memória; gravar na ficha apenas valores, estado, e a caixa (página, x, y, w, h) para redesenhar o recorte (4.22). Cache do resultado por ficheiro durante a sessão (chave: id do ficheiro e tamanho); sem texto bruto, sem recortes, `cacheMethod: 'none'`. Libertar os canvas e `ImageBitmap` (`close()`) no fim de cada leitura.
4. Limite de tempo de 10 s no cliente e 20 s no mediador: terminar o worker, mostrar "não foi possível ler" e nunca bloquear o envio. Fazer as verificações baratas antes do OCR (uma imagem de ruído demorou 47 s).
5. Assets empacotados em `web/` (`workerPath`, `corePath`, `langPath`, `gzip: true`), servidos com `Cache-Control` longo e `Content-Encoding` quando possível, e carregados a pedido.

**Peso acrescentado (carregado a pedido, não no arranque):**

| Peça | Bruto | Em rede (gzip) |
|---|---|---|
| tesseract: `tesseract-core-simd-lstm.wasm.js` 3,94 MB + `worker.min.js` 0,12 + `tesseract.min.js` 0,07 + modelo `por` 1,39 | 5,52 MB | ~3,0 MB |
| pdf.js (módulo + worker) | 1,73 MB | 0,50 MB |
| fflate | 0,09 MB | 0,02 MB |
| **Total** | **~7,3 MB** | **~3,5 MB** |

No telemóvel do cliente carrega-se só o tesseract e só quando o item é um CC (cerca de 3,0 MB em rede na primeira vez; a seguir vem da cache do navegador). Trocar o `.wasm.js` (wasm em base64) pelo `.wasm` (2,86 MB, 1,06 MB gzip) com o `tesseract-core-simd-lstm.js` pouparia cerca de 1 MB; não medido. Com pdfrx em vez do pdf.js somam-se +5,4 MB brutos e +2,4 MB em rede, e o Flutter obriga a `--no-web-resources-cdn` (o CanvasKit local pesa 37 MB no build).

**Riscos:**
1. **Os dados são sintéticos.** A MRZ gerada usa Liberation Mono Bold, **não OCR-B** (não consegui um ficheiro da fonte nem o espécime do PRADO), sem holograma, sem fundo de segurança, sem reflexos. Um cartão real é mais difícil: os 90% são um limite superior e têm de ser reconfirmados com fotos reais (anonimizadas ou do espécime) antes de fechar o requisito. Conselho: repetir o teste com 20 fotos de CC de espécime/consentidas do Henrique.
2. O tempo no telemóvel (7,7 s no pior caso a 4x) assenta num proxy de CPU, não num Android real; e deixa a margem de 8 s curta nas imagens a 180°.
3. Desfoque, reflexos e dedos sobre a MRZ reais não estão modelados; os limiares de qualidade vêm de 66 imagens minhas.
4. Custo de bateria e memória em telemóveis modestos (+70 MB do worker, +25 a 60 MB por foto de 12 MP): reduzir a 1200 px no cliente se faltar memória.
5. Frente do CC no cliente: "só um lado" não é bloqueável. Frente e verso numa só imagem exige várias escalas.
6. A nomenclatura de rótulos da carta e do DUA depende de modelos reais por seguradora/IMT; o DUA e a carta de teste são desenhos meus.
7. O PRADO (`consilium.europa.eu`) está bloqueado pelo proxy da rede (sem resposta). O `github.com` com o modelo OCR-B e a fonte também (não é problema: não são necessários em runtime).

## 7. Conclusão

**CC (mediador): PASSA** o critério da 004a (90% ≥ 85%, 3,5 s < 20 s) **sobre dados sintéticos**; a decisão de ficar manual não se aplica, mas o requisito deve ficar condicionado a uma confirmação com espécimes reais. **Cliente no telemóvel:** tempo e qualidade PASSAM, "é um CC" só como aviso. Bloqueios seguros: em branco, resolução mínima absoluta, validade pela MRZ. Não bloquear: "só um lado" nem "não é um CC".
