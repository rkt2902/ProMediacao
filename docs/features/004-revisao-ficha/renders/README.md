# Renders da 004a Revisão, ficha com leitura automática e exportação (gate 2, 1.ª volta)

Referências visuais de cada ecrã, **antes** da implementação. HTML estático feito só com os tokens de `docs/design/DESIGN.md` e as fontes reais de `assets/fonts/`, com a regra "Hierarquia e separação". Reutiliza `base.css`, `pedidos.css`, `catalogo.js`, `estado.js` e `colofao.js` da 002 e `respostas.css`, `hierarquia.css` e `respostas.js` da 003; os componentes novos estão em `src/revisao.css` e as fixtures e fragmentos em `src/revisao.js`. O flutter-dev integra com os widgets de `lib/core/widgets/`; não copia o HTML. Desenho e decisões: `../03-design.md`.

- Tamanhos: telemóvel 390 × 844, tablet 768 × 1024, desktop 1280 × 800 (PNG a 2×). O desktop é o tamanho principal do mediador. `-completo-` = página inteira (a barra fixa aparece no fim). Os PNG sem `-completo-` com uma âncora no endereço (ex.: `#revisao`) mostram essa zona no topo da janela. O PDF é A4 (794 × 1123 a 96 ppp) e o Excel 1280 × 720.
- **Gerar de novo:** `node docs/features/004-revisao-ficha/renders/src/shoot.js [nomes separados por vírgula, aceita prefixo*]` (lista em `src/shots.js`; o storyboard usa os PNG, por isso gera-se no fim). Para abrir no navegador: `python3 -m http.server` na raiz e `http://localhost:8000/docs/features/004-revisao-ficha/renders/src/ficha.html?estado=normal`.
- Ícones: subconjunto da fonte Material Icons do Flutter (`src/fonts/`, Apache 2.0) com os codepoints de `Icons.*`. Novos na 004a: `pending_outlined`, `call_split`, `replay`, `document_scanner_outlined`, `visibility_outlined`, `edit_outlined`, `table_chart_outlined`, `rule`, `blur_on`, `dark_mode_outlined`, `photo_size_select_small`, `crop_free`, `flip`, `event_busy`, `find_in_page_outlined`, `done_all`, `arrow_forward`, `expand_more`, `health_and_safety_outlined`, `block`, `save_outlined`, `help_outline`, `phone_outlined`, `broken_image_outlined`, `insert_drive_file_outlined`, `image_not_supported_outlined`.
- Dados fictícios (fixtures do `03-design.md`). As imagens dos documentos (CC, certificado de matrícula, condições particulares) são desenhos neutros: usam as cores do documento, não tokens; só a caixa do campo e o véu por cima delas são da app.

## Para o gate 2 (um por assunto)

| # | Ficheiro | O que mostra |
| --- | --- | --- |
| 1 | `fluxo-1-revisao-ate-exportar.png` | Storyboard: abrir o pedido → rever → em análise → ficha → documento ao lado → revisão final → confirmar todos → exportar → PDF → enviado às seguradoras |
| 2 | `pedido-completo-desktop.png` | Revisão dos documentos: leitura por ficheiro, Aceitar / Pedir de novo, marca "Enviado com aviso", margem com a revisão e a ficha |
| 3 | `ficha-desktop.png`, `ficha-completo-desktop.png` | A ficha: valores lidos a confirmar (fundo realce) com a origem, margem com o que falta e a exportação bloqueada |
| 4 | `ficha-documento-desktop.png` | "Ver": o documento na margem, recorte do NIF e página inteira com o resto velado |
| 5 | `cp-desktop.png`, `cp-coberturas-desktop.png`, `cp-regra-desktop.png` | Condições particulares: seguradora reconhecida, coberturas canónicas, "Não reconhecida", ensinar e a regra guardada |
| 6 | `revisao-final-completo-desktop.png` | Revisão final: cada valor lido com o recorte ao lado, conflito, NIF à mão |
| 7 | `exportacao-pdf-pagina-1.png`, `-pagina-2.png` | O PDF da ficha (A4) |
| 8 | `fluxo-2-envio-cliente.png`, `cliente-envio-confirmar-telemovel.png` | Envio do cliente (tarefa 9): upload → verificação → aviso → confirmação antes de enviar |
| 9 | `componentes-verificacao-telemovel.png`, `componentes-formatos-cc-telemovel.png` | Passos de um ficheiro, bloqueios (retirado), dúvidas («Manter esta»), aviso do item, toasts; formatos do CC |
| 9b | `componentes-feedback-desktop.png` | A regra «Feedback e estados» do `DESIGN.md` (tarefa 9) |
| 10 | `cliente-reaberto-completo-telemovel.png` | Cliente: itens pedidos de novo com o motivo |
| 11 | `cliente-coberturas-texto-telemovel.png`, `cliente-coberturas-erro-completo-telemovel.png`, `componentes-coberturas-desktop.png` | Tarefa 9b: coberturas pretendidas com ideias, opções e «Não sei…»; o texto guardado |

## Índice

### 1. Pedido do mediador: revisão dos documentos (`src/pedido.html`)
| Ficheiros | Estado |
| --- | --- |
| `pedido-topo-*` | Topo do pedido (cabeça, mensagem, início da revisão; margem em largo) |
| `pedido-*`, `pedido-completo-telemovel`, `-desktop` | Etapa 2, a meio: CC lido (5 + 9 campos), carta aceite, certificado "A ler…", fotografias com "Enviado com aviso", dados com "Vai para a ficha" |
| `pedido-pedir-de-novo-*`, `pedido-motivo-vazio-telemovel` | Motivo para o cliente a escrever; motivo vazio recusado |
| `pedido-ilegivel-*` | Foto do verso ilegível: motivo já sugerido pela app |
| `pedido-avisar-*` | Motivo por enviar + confirmação "Pedir de novo 1 item a …?" |
| `pedido-de-novo-*` | Pedido de novo enviado: à espera do cliente |
| `pedido-aceitar-tudo-*` | Confirmação "Aceitar 4 itens?" |
| `pedido-pronto-*` | Tudo aceite: "Passar a em análise" ativo |
| `pedido-em-analise-*` | Etapa 3: aviso, "Abrir a ficha" principal, "Marcar como enviado" bloqueado ("Exporte a ficha primeiro.") |
| `pedido-exportado-*`, `pedido-confirmar-enviado-*` | Exportado: "Marcar como enviado às seguradoras" e a confirmação |
| `pedido-etapa4-*` | Etapa 4: só leitura |
| `pedido-conflito-*` | Outro mediador mudou a etapa (6.6) |
| `pedido-offline-*`, `pedido-a-carregar-*`, `pedido-erro-*`, `pedido-sem-acesso-*` | Sem ligação, skeleton, erro, sem acesso |

### 2. Ficha por blocos (`src/ficha.html`)
| Ficheiros | Estado |
| --- | --- |
| `ficha-*`, `ficha-completo-telemovel`, `-desktop` | Lidos a confirmar, escrito pelo cliente, confirmados, conflito, candidato inválido, em falta; margem "O que falta" |
| `ficha-conflito-*` | NIF inválido e data de nascimento em conflito |
| `ficha-documento-*` | "Ver": margem (desktop), folha lateral (tablet), ecrã seguinte (telemóvel) |
| `ficha-a-ler-*` | A ler 2 documentos, sem bloquear |
| `ficha-confirmar-bloco-*` | "Confirmar 1 campo do bloco Tomador?" (o que fica de fora) |
| `ficha-o-que-falta-telemovel`, `-tablet` | Lista do que falta (folha inferior / diálogo) |
| `ficha-offline-*`, `ficha-erro-guardar-*` | "Por guardar"; "Não guardado" com "Tentar novamente" |
| `ficha-etapa4-*` | Só leitura; exportar continua |
| `ficha-a-carregar-*`, `ficha-erro-*`, `ficha-sem-acesso-*` | Skeleton, erro, sem acesso (concessão retirada) |

### 3. Condições particulares (`src/ficha.html?estado=cp…`, `src/regras.html`)
| Ficheiros | Estado |
| --- | --- |
| `cp-*`, `cp-completo-desktop` | Fidelidade reconhecida; prémio corrigido com "Guardar para esta seguradora" |
| `cp-coberturas-*` | Tabela de coberturas canónicas e "Não reconhecida", "Lido sem campo" |
| `cp-associar-*` | Lista canónica aberta para associar |
| `cp-regra-*`, `cp-regra-coberturas-*` | Regras guardadas e apagáveis; cobertura associada; capital do recheio associado |
| `cp-desconhecida-*` | Seguradora não reconhecida: só dicionário comum |
| `regras-*`, `regras-apagar-*`, `regras-vazio-*` | Regras de leitura do escritório (decisão D9) |

### 4. Revisão final (`src/revisao-final.html`)
| Ficheiros | Estado |
| --- | --- |
| `revisao-final-*`, `-completo-telemovel`, `-desktop` | 3 de 10 confirmados; recorte ao lado de cada valor |
| `revisao-final-conflito-*` | Conflito com os dois recortes; NIF para escrever à mão |
| `revisao-final-confirmar-todos-*` | "Confirmar 7 campos lidos?" com a lista |
| `revisao-final-concluida-*` | Tudo confirmado: exportar disponível |

### 5. Exportação (`src/ficha.html?estado=…`, `src/pdf.html`, `src/excel.html`)
| Ficheiros | Estado |
| --- | --- |
| `ficha-exportar-*` | Pronta: "Exportar PDF" / "Exportar Excel", 1 ponto por resolver |
| `ficha-exportar-pontos-*` | "A ficha tem 1 ponto por resolver. Exportar mesmo assim?" |
| `ficha-a-gerar-*`, `ficha-exportado-*`, `ficha-erro-exportar-desktop` | "A gerar PDF…", exportado (aviso + voltar ao pedido), falhou |
| `exportacao-pdf-pagina-1`, `-2` | O PDF A4 |
| `exportacao-excel-ficha`, `-documentos`, `-coberturas` | As folhas do .xlsx (a de coberturas é a proposta D4) |

### 6. Cliente (`src/cliente.html`; storyboard `fluxo-2-envio-cliente.png`)
| Ficheiros | Estado |
| --- | --- |
| `cliente-reaberto-*`, `-completo-telemovel` | Itens pedidos de novo com o motivo; o resto em "Já enviado" |
| `cliente-envio-fila-*` | Tarefa 9: vários ficheiros; «A preparar…», «A enviar · 45 %», 2 a verificar, «Na fila para verificar»; razão do botão com contagens |
| `cliente-verificar-*` | Frente «Verificado», verso «A verificar…» (o resto do ecrã continua a funcionar) |
| `cliente-verificar-ok-*` | Visto «Verificado» em cada ficheiro, com o lado do CC no metadado |
| `cliente-verificar-duvida-*` | «A foto parece desfocada.»: carregada, «Carregar outra» / «Manter esta»; envio ativo |
| `cliente-verificar-bloqueado-tipo-*` | «Isto é uma caderneta predial…»: ficheiro «Retirado», «Carregar outro», saída «Fale com a sua mediadora» |
| `cliente-verificar-falta-verso-*` | Falta o verso pelos campos esperados: aviso destacado no item, não bloqueia (substitui `-bloqueado-verso-`) |
| `cliente-envio-toast-*` | Verificação longa acabou fora do ecrã: um toast com «Ver» |
| `cliente-envio-confirmar-*` | «Tem a certeza de que enviou todos os documentos?» com a lista e o motivo; «Rever documentos» / «Enviar assim» |
| `cliente-coberturas-*` | Tarefa 9b: «Coberturas pretendidas» com ideias, escolha múltipla, «Não sei…» exclusiva e texto livre: vazio, opções (a guardar), opções + texto (guardado), «Não sei…», não guardado (e página inteira). Os renders antigos onde o item aparece como campo simples (`cliente-envio-toast-*`) ficam como estavam |

### Folhas de estados dos componentes (`src/componentes.html`, telemóvel e desktop, página inteira)
| Ficheiro | O que mostra |
| --- | --- |
| `componentes-verificacao-*` | Passos de um ficheiro; 6 bloqueios (retirado); 4 dúvidas e «Com aviso»; aviso do item; toasts |
| `componentes-formatos-cc-*` | CC numa foto, duas fotos, PDF, Word convertido (2 imagens), .doc recusado, Word sem imagens |
| `componentes-leitura-*` | Estados da leitura por ficheiro (mediador) e a marca "Enviado com aviso" |
| `componentes-campos-*` | Todos os estados do campo da ficha |
| `componentes-feedback-*` | Regra «Feedback e estados»: no elemento, aviso na página, toast, vocabulário |
| `componentes-coberturas-*` | Tarefa 9b: listas de Acidentes Pessoais e Saúde, a regra do «Não sei…», o texto guardado e na ficha, reabrir uma resposta, estados de gravação |

## Não incluído

Escala de texto 1.3 e 320 de largura (ficam para os goldens do Modo 2). Descritos só no `03-design.md`: corrigir um valor na revisão final (edição no sítio), "Escrever outro valor" aberto no conflito, guardar regra falhado, servidor a recusar o registo da exportação, notificações novas (mesmo desenho do sino da 002/003), etapas 3 e 4 em Clientes e na ficha do cliente (`StageTrack` da 002).
