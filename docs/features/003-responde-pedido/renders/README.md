# Renders da 003 O cliente responde ao pedido (gate 2, 2.ª volta)

2.ª volta (2026-11-29): todos os ecrãs refeitos com a regra "Hierarquia e separação" de `docs/design/DESIGN.md` (`src/hierarquia.css`). Antes e depois em `antes-depois/`.

Referências visuais de cada ecrã, **antes** da implementação. HTML estático feito só com os tokens de `docs/design/DESIGN.md` e as fontes reais de `assets/fonts/`. Reutiliza `base.css`, `pedidos.css`, `catalogo.js`, `estado.js` e `colofao.js` da 002 (`../../002-novo-pedido/renders/src/`); os componentes novos estão em `src/respostas.css` e as fixtures em `src/respostas.js`. O flutter-dev integra com os widgets de `lib/core/widgets/`; não copia o HTML.

- Tamanhos: telemóvel 390 × 844, tablet 768 × 1024, desktop 1280 × 800 (PNG a 2×). `-completo-` = página inteira (a barra fixa aparece no fim). Os PNG sem `-completo-` com uma âncora (ex.: `#lista`) mostram essa secção no topo da janela.
- **Gerar de novo:** `node docs/features/003-responde-pedido/renders/src/shoot.js [nomes separados por vírgula, aceita prefixo*]` (lista em `src/shots.js`). Para abrir no navegador: `python3 -m http.server` na raiz e `http://localhost:8000/docs/features/003-responde-pedido/renders/src/responder.html?estado=normal`.
- Ícones: subconjunto da fonte Material Icons do Flutter (`src/fonts/`, Apache 2.0) com os codepoints de `Icons.*`. Novos na 003: `photo_camera_outlined`, `upload_file_outlined`, `delete_outline`, `download_outlined`, `open_in_new`, `refresh`, `image_outlined`, `picture_as_pdf_outlined`, `remove_circle_outline`, `send_outlined`, `history`, `no_photography_outlined`, `swap_horiz`, `cloud_upload_outlined`.
- Dados fictícios (fixtures do `03-design.md`).

## Para o gate 2 (um por ecrã)

| # | Ficheiro | O que mostra |
| --- | --- | --- |
| 1 | `meus-pedidos-telemovel.png` | Os meus pedidos: "3 de 6 itens respondidos", Continuar / Responder |
| 2 | `responder-completo-telemovel.png` | O pedido a meio, página inteira: grupos, ficheiros a carregar, dado guardado, barra com Enviar |
| 3 | `responder-completo-desktop.png` | O mesmo no desktop: progresso e Enviar na margem direita, zona de largar |
| 4 | `responder-inicio-telemovel.png` / `-completo-` | Pedido por responder, com a sugestão "Já tem este documento" |
| 5 | `responder-erros-completo-telemovel.png` | Erros por ficheiro e máximo de 5 |
| 6 | `responder-condicoes-desktop.png` | Condições particulares: 4 documentos cobertos, contagem "1 de 2" |
| 7 | `responder-confirmar-telemovel.png` | Confirmar o envio (folha inferior) |
| 8 | `responder-enviado-completo-telemovel.png` | Enviado: aviso com a hora, etapa 2, tudo em leitura |
| 9 | `responder-apagar-desktop.png` | Apagar um documento do dossiê, com "Está usado em" |
| 10 | `mediador-pedido-enviado-completo-desktop.png` | Mediador: respostas, ficheiros, Abrir e Descarregar |
| 11 | `fluxo-1-responder.png` | Storyboard: Os meus pedidos → responder → enviar → mediador avisado |
| 12 | `antes-depois/comparar-003-responder.png` | Antes e depois da regra de hierarquia neste ecrã |
| 13 | `antes-depois/comparar-002-pedido-cliente.png`, `comparar-002-ficha.png` | A mesma regra aplicada a dois ecrãs da 002 (só render) |

## Índice

### 1. Os meus pedidos (cliente, evolução da 002)
| Ficheiros | Estado |
| --- | --- |
| `meus-pedidos-*`, `meus-pedidos-completo-telemovel` | Por responder (com progresso), Enviados ao escritório (etapa 2), Com o acesso retirado |

Vazio, a carregar, erro e offline são os da 002 (sem mudanças): `../../002-novo-pedido/renders/meus-pedidos-{vazio,a-carregar,erro,offline}-*.png`.

### 2. Responder ao pedido (cliente)
| Ficheiros | Estado |
| --- | --- |
| `responder-inicio-*`, `-inicio-completo-telemovel` | Vazio: nada respondido; sugestão do arquivo no Cartão de Cidadão |
| `responder-*`, `responder-completo-telemovel`, `-desktop` | A meio: 3 de 6; um ficheiro a enviar (45%), um a reduzir, um dado guardado |
| `responder-erros-*`, `-erros-completo-telemovel` | PDF > 10 MB, formato recusado, falha de rede com "Tentar novamente", máximo de 5 ficheiros |
| `responder-offline-*`, `-offline-completo-telemovel` | Sem ligação: escrever continua, carregar e enviar desativados com a razão, uploads "Falhou" |
| `responder-camara-negada-telemovel` | O navegador não deixou usar a câmara |
| `responder-arrastar-desktop` | A arrastar 2 ficheiros para a zona de largar |
| `responder-condicoes-*` | Condições particulares carregadas: documentos cobertos |
| `responder-tudo-respondido-*` | 6 de 6: "Enviar ao escritório" ativo |
| `responder-confirmar-*` | Confirmação do envio (folha inferior / diálogo 480) |
| `responder-a-enviar-telemovel`, `-desktop` | "A enviar…" com spinner no botão |
| `responder-enviado-*`, `-enviado-completo-telemovel` | Enviado: só leitura, "Apagar" por ficheiro |
| `responder-apagar-*` | Confirmação de apagar do dossiê |
| `responder-acesso-retirado-*` | Escritório sem acesso: só estados, sem controlos |
| `responder-retirado-ao-enviar-*` | Acesso retirado entre abrir e enviar: nada enviado |
| `responder-a-carregar-*`, `responder-erro-*` | A carregar (skeleton com a forma), erro |

### 3. Pedido do lado do mediador (desktop e telemóvel)
| Ficheiros | Estado |
| --- | --- |
| `mediador-pedido-enviado-*`, `-completo-*` | Etapa 2: respostas, ficheiros com Abrir e Descarregar |
| `mediador-ligacoes-*` | "A preparar…" e "A ligação expirou" + "Abrir de novo" |
| `mediador-removido-*` | Ficheiro apagado pelo cliente depois do envio |
| `mediador-pedido-por-enviar-*` | Etapa 1: só o progresso (3 de 6), sem ficheiros nem texto |
| `mediador-sem-respostas-*` | Etapa 1, nada respondido |
| `mediador-a-carregar-*`, `mediador-erro-*`, `mediador-sem-acesso-*` | A carregar, erro, sem acesso |
| `mediador-notificacoes-*` | Sino do mediador e notificações (folha lateral; ecrã inteiro no telemóvel) |

### Antes e depois (regra de hierarquia)
| Ficheiro | O que mostra |
| --- | --- |
| `antes-depois/comparar-003-responder.png` | Responder (telemóvel, página inteira): 1.ª volta e 2.ª volta lado a lado, com a lista do que mudou |
| `antes-depois/comparar-002-pedido-cliente.png` | 002, pedido do cliente (telemóvel): antes e depois |
| `antes-depois/comparar-002-ficha.png` | 002, ficha do cliente (desktop): antes e depois |
| `antes-depois/antes-*`, `depois-*` | As imagens soltas (as `antes-002-*` são cópias dos renders da 002; as `depois-002-*` vêm de `src/depois-002-*.html`) |

### Fluxos
| Ficheiro | Fluxo |
| --- | --- |
| `fluxo-1-responder.png` | Os meus pedidos → responder → tudo respondido → confirmar → enviado → mediador avisado (e ramos) |

## Não incluído

Escala de texto 1.3 e 320 de largura (ficam para os goldens do Modo 2). Descritos só no `03-design.md`: HEIC ilegível e imagem > 25 MB (mesmo desenho do erro de formato), "pedido já enviado noutro aparelho", quota/servidor indisponível, e a etiqueta "Documentos enviados" em Clientes e na ficha (é o `StageTrack` da 002 na etapa 2, já desenhado).
