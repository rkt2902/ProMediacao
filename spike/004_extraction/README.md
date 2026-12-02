# Spike 004a: leitura de documentos no navegador (descartável)
1. `npm i && tools/prepare.sh` (copia pdf.js, tesseract.js e o modelo `por` para `web/vendor/`; nada vem de CDN).
2. Gerar dados sintéticos (Python com Pillow, numpy, reportlab, python-docx): `python3 tools/gen_pdfs.py; python3 tools/gen_cc.py; python3 tools/gen_cc2.py; python3 tools/gen_docs.py; python3 tools/gen_files.py` (vão para `data/`, fora do git).
3. Correr com o Chromium do Playwright global: `node tools/run_pdf.mjs`, `node tools/run_ocr.mjs 1 0 '{"only180":true,"withText":true}' out.json`, `run_cc2.mjs`, `run_docs.mjs`, `run_files.mjs`, `run_quality.mjs 4`.
4. CPU de telemóvel: o throttling do CDP não abranda Web Workers; usar `tools/export_inputs.mjs` + `tools/node_ocr.mjs` com `taskset -c 3 nice -n 5` e um processo a gastar CPU no mesmo núcleo (ver `tools/slowcpu.mjs`).
5. `pdfrx_probe/` é um app Flutter web mínimo (`flutter build web --release --no-web-resources-cdn`, servido por `tools/run_pdfrx.mjs`). Resultados medidos em `results/*.json`; relatório em `docs/features/004-revisao-ficha/spike-extracao.md`.
