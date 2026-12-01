# Bibliotecas do motor de leitura (004a, tarefa 2b)

Servidas pela própria app, carregadas a pedido (nunca no arranque). Nenhum CDN.

| Ficheiro | Origem | Licença |
|---|---|---|
| `pdfjs/pdf.min.mjs`, `pdfjs/pdf.worker.min.mjs` | `pdfjs-dist@4.10.38` (`build/`) | Apache-2.0 (`pdfjs/LICENSE`) |
| `tesseract/tesseract.esm.min.js`, `tesseract/worker.min.js` | `tesseract.js@5.1.1` (`dist/`) | Apache-2.0 (`tesseract/LICENSE-tesseract.js.md`) |
| `tesseract/tesseract-core-simd-lstm.js` + `.wasm` | `tesseract.js-core@5.1.1` | Apache-2.0 (`tesseract/LICENSE-tesseract.js-core`) |
| `lang/por.traineddata.gz` | `@tesseract.js-data/por@1.0.0` (`4.0.0_best_int`, tessdata_best) | Apache-2.0 |

Notas para o alojamento:
- O `.wasm` deve ir com `Content-Type: application/wasm` (compila em streaming) e
  os `.js`/`.mjs`/`.wasm` com gzip ou brotli. Medido com gzip: OCR 2,53 MB em rede
  no primeiro uso (o `.wasm.js` com o wasm em base64 dava 2,90 MB e carregava
  ~45% mais devagar; ficou o `.wasm`).
- Sem SIMD no WebAssembly (navegadores anteriores a 2021-2023) o OCR fica
  indisponível e a verificação segue "não verificada" (2.14).
- Para atualizar: copiar os mesmos ficheiros das versões novas do npm e repetir a
  medição (`test/features/extraction/platform/bench/`).
