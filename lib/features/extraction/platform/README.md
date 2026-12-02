# Motor de leitura: plataforma (tarefa 2b)

Importar só `lib/features/extraction/extraction.dart` (interface `ExtractionEngine`,
modelos, `ExtractionQueue` e tudo da 2a: `readDocument`, `checkCcSides`, `crossCheck`).
O motor não conhece o Supabase: recebe bytes e devolve valores, caixas e códigos.

## Peças

- `engine.dart`: orquestração em Dart (pré-filtros, passagens do OCR, limites de tempo,
  cache, memória). Testada fora do navegador com um backend falso.
- `backend_web.dart` → `web/extraction/engine.js` (JS interop, carregado a pedido):
  worker de imagem (`image_worker.js` + `imaging.js`: descodificar, qualidade, orientação,
  vistas em PGM), tesseract.js no seu Web Worker, pdf.js no seu worker. Bibliotecas em
  `web/extraction/vendor/` (versões e licenças no README de lá). Nenhum CDN.
- `backend_stub.dart`: fora do navegador tudo indisponível ("não verificado").
- `docx.dart`: unzip do .docx com `archive` (Dart puro); a conversão para JPEG é do navegador.
- `quality.dart`, `geometry.dart`, `ocr_text.dart`, `file_kind.dart`, `work_queue.dart`: puros.

## Cliente (por ficheiro, antes da compressão da 003)

1. `quickCheck(input, expected:)` (< 2 s): bloqueios `em_branco`, `resolucao`, `protegido`,
   `corrompido`, `outro_documento` (PDF com texto, confiança alta), `cc_fora_validade` (PDF
   com texto), `doc_antigo`; avisos `desfocada`, `escura`, `pdf_digitalizado` (só local, sem
   código no servidor). `heavy` diz se falta a verificação pesada.
2. `.docx`: `convertWord` → JPEGs (ou `doc_antigo` / `docx_sem_imagens`); cada JPEG volta
   ao passo 1 como imagem.
3. `heavy != null` → `deepCheck` dentro de `ExtractionQueue` (máx. 2, `estimateCost`).
   Só o CC tem verificação pesada: MRZ na faixa de baixo (0° e 180°) e, se restarem 5 s,
   passagem de texto (frente e NIF). Bloqueia `cc_fora_validade` (MRZ validada); avisa
   `tipo_incerto`. Limite: 15 s de trabalho próprio; expirar = `completed: false`, sem aviso.
4. Por item do CC, depois de todos os ficheiros: `checkCcSides([...readings])` só com os
   ficheiros com `sidesReliable` (sem a passagem de texto a frente não é avaliável).

## Mediador

`read(input, options:)` → `DocumentReading` (`result.toPayload()` é o `p_reading`). PDF com
texto (primeiras 12 páginas: as regras correm na thread da interface), PDF digitalizado (até
6 páginas por OCR), foto (texto; CC: MRZ a 0°/180° e texto no ângulo final; carta e DUA:
outras segmentações, leituras em conflito ficam vazias). Caixas em fração do ficheiro
guardado; `uprightAngles` para endireitar a imagem (4.20). Saúde (`healthItem`) nunca é
lida. Cache por ficheiro na sessão (`refresh` = "Ler de novo"); `dispose` ao fechar a revisão.
Estados: `ilegivel` (`protegido`, `corrompido`, `em_branco`, `escura`, `formato`), `falhou`
(`tempo_esgotado`, `motor_indisponivel`). Limite: 20 s por documento.

## Medição (2b, 01/12/2026, build web, Chrome headless, dados sintéticos do spike)

`test/features/extraction/platform/bench/` (build à parte + Playwright). "~4,9x" = Chrome num
núcleo com 4 processos a competir (abranda também os Web Workers; não é um telemóvel real).

| O quê | Resultado | Spike |
|---|---|---|
| Pedidos a terceiros (todo o percurso) | 0; 0 ficheiros do motor no arranque | 0 |
| PDF com texto, 12 MB / 1 MB | 0,25 s / 0,22 s; maior tarefa longa 95 ms | 0,28 s |
| CC no mediador (20 fotos) | MRZ validada 19/20, 0 errados, NIF 16 certos e 0 errados, máx 3,0 s | 18/20, 3,5 s |
| Cliente, verificação rápida | 0/66 falsos avisos, 5/5 defeitos; mediana 0,6 s, máx 1,0 s a ~4,9x | 0/66; 0,3 s a 4x |
| Cliente, MRZ na faixa (20) | 17/20, média 2,7 s, máx 4,5 s a ~4,9x | 17/20, 2,65 / 5,2 s a 4x |
| Cliente, MRZ + texto da frente | média 6,2 s, máx 9,3 s (frente e verso numa foto: 12,3 s) a ~4,9x; limite 15 s | não medido |
| CC fora de validade | 3/3 bloqueados, 0 falsos | 3/3, 0/31 |
| Recibo no item do CC (armadilha) | para aos 15 s, "não verificado" | 34,6 s a 4x |
| Carta em foto | nascimento 8/10, validade 10/10, categoria B 9/10, 0 errados | 8, 10, 10 |
| DUA em foto | matrícula 8/10 (+2 recusadas pelo formato), data 9/10, 0 errados | 8, 9 |
| PDF digitalizado do CC (4) | 4/4 MRZ e NIF, 2,0 a 2,8 s | 4/4, 2,8 a 3,8 s |
| .docx com 2 imagens | 74 ms (JPEG); sem imagens: `docx_sem_imagens` | 105 ms |
| OCR: `.wasm` contra `.wasm.js` | 2,53 MB gzip e 0,25 s, contra 2,90 MB e 0,37 s: ficou o `.wasm` | por medir |
| Memória (RSS) depois de `dispose` | desce ~85 MB | ~100 MB |
