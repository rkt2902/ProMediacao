#!/bin/sh
# Copia para web/vendor os ficheiros que a app empacotaria como assets (nada vem de CDN).
set -e
cd "$(dirname "$0")/.."
V=web/vendor; mkdir -p $V/pdfjs $V/tesseract $V/lang
cp node_modules/pdfjs-dist/build/pdf.min.mjs node_modules/pdfjs-dist/build/pdf.worker.min.mjs $V/pdfjs/
cp node_modules/tesseract.js/dist/tesseract.min.js node_modules/tesseract.js/dist/worker.min.js $V/tesseract/
cp node_modules/tesseract.js-core/tesseract-core-simd-lstm.wasm.js node_modules/tesseract.js-core/tesseract-core-lstm.wasm.js $V/tesseract/
cp node_modules/@tesseract.js-data/por/4.0.0_best_int/por.traineddata.gz $V/lang/
cp node_modules/@tesseract.js-data/eng/4.0.0_best_int/eng.traineddata.gz $V/lang/
echo ok
