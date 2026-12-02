# Motor de leitura: regras e validações (tarefa 2a)

Dart puro, sem UI, sem rede, sem Supabase. Recebe texto e caixas, devolve
campos no formato canónico do servidor (cabeçalho da migração 004a).
Importar só `rules.dart`.

## Entrada (a tarefa 2b adapta-se a isto)

- `DocText(pages, source)`: `TextSource.pdfText` (camada de texto) ou `TextSource.ocr`.
- `PageText(number, lines)`, `number` a partir de 1. `PageText.fromItems(number, items)`
  agrupa itens soltos (pdf.js, palavras do OCR) em linhas pela posição vertical.
- `TextItem(text, BoxRect?)`: caixa em fração da página (0..1, origem em cima à esquerda).
  Sem caixa, o valor sai sem caixa. As caixas servem para: caixa do valor (recorte, 4.22)
  e valor na linha de baixo por coluna (CC).
- OCR do CC: pôr no mesmo `DocText` as linhas da passagem MRZ (lista `A-Z0-9<`) e as da
  passagem de texto. O motor procura a MRZ TD1 em todas as linhas. Não guardar texto bruto.
- Carta e DUA em foto: `source: ocr`; a segmentação (psm) e os 180° são do 2b; leituras em
  conflito entre passagens ficam vazias (o 2b descarta antes de chamar o motor).

## Saída

- `readDocument(doc, {hint, insuranceTypeCode, rules, birthDate, now})` devolve
  `ReadingResult`: `docType`, `status`, `fields` (`ExtractedField`: chave, valor canónico,
  página, caixa, rótulo lido, método, `valid`), `coverages`, `insurerKey`, `ccEvidence`,
  `warnings`. `toPayload()` é o `p_reading` de `save_document_reading`.
- O tipo reconhece-se pelo texto (`recognizeDocType`), não pelo item (4.24). `hint` só entra
  se o texto não chega. Tipo desconhecido: `sem_leitura` + aviso `tipo_nao_reconhecido` (4.5).
  Saúde nunca chega aqui (o 2b/3 não chama o motor).
- `valid=false`: o valor falhou o checksum, formato ou plausibilidade (4.3). Vai no payload
  só se o servidor também o recusa (fica candidato inválido); valores que o servidor aceitaria
  mas o motor acha implausíveis (área, nascimento, carta) não vão (`sendable`).
- Método: PDF = `pdf_text`; CC por OCR = `ocr_mrz` quando a MRZ valida (inclui NIF, SS, utente
  e texto da frente), `ocr_photo` se não há MRZ validada; carta e DUA em foto = sempre `ocr_photo`.
- Conflito dentro de um ficheiro (CC frente vs MRZ): o motor envia os DOIS valores com a mesma
  chave (primeiro o da MRZ) e o aviso `conflito:<chave>`. Nunca escolhe.

- `ReadingResult.unassigned` (tarefa 2c, só CP): `UnassignedPair(label, value, page, box)` com os
  pares rótulo-valor que não ficaram em nenhum campo nem cobertura (linhas com montante fora da
  tabela de coberturas e linhas "Rótulo: valor" com rótulo desconhecido), para "Lido sem campo"
  (D3). Só em memória: não entra em `toPayload()` nem no `copyWith` além de ser preservado.
  O rótulo lido dos campos atribuídos está em `ExtractedField.label` ("Encontrado nas CP como «X»").
  Outros documentos devolvem lista vazia.

## Outras entradas

- `checkCcSides(resultadosDoItem)`: lado em falta pelos campos esperados (`checkKind`:
  `cc_falta_verso`, `cc_falta_frente`, `mrz_ilegivel`, `lado_incerto`). Só avisa.
  `ccEvidence.mrzExpired` serve o bloqueio "CC fora de validade" do cliente.
- `crossCheck(resultados)`: cruza todas as chaves entre ficheiros e texto do cliente
  (`clientFieldsResult`); devolve `conflicts` e `harmonized` (mesmo texto para valores
  equivalentes: o servidor compara só minúsculas e espaços, por isso "JOAO" e "João"
  dariam conflito falso). Carta e CC cruzam por nome e nascimento; DUA com CP e texto do
  cliente por matrícula, VIN e marca/modelo; DUA e carta não se cruzam.
- Regras do escritório: `InsurerRule` (seguradora + tipo + rótulo + destino). Só rótulos;
  `isValidRuleLabel` / `labelLooksLikeValue` espelham o servidor.

## Limites conhecidos

- Rótulos, sinónimos de coberturas e layouts vêm de dados sintéticos e de espécimes: a
  cobertura real das condições particulares não está provada (ver 4.17).
- A lista de seguradoras é só por nome (sem NIF da seguradora).
- Coberturas fora da lista canónica provisória ficam "Não reconhecida, associar".
