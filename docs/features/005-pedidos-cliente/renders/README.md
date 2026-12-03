# Renders da 005a: o cliente faz pedidos a escritórios com acesso (gate 2, 1.ª volta)

Referências visuais de cada ecrã e estado da fase 005a, **antes** da implementação. HTML estático feito só com os tokens de `docs/design/DESIGN.md` e as fontes reais de `assets/fonts/`, com as regras "Hierarquia e separação" e "Feedback e estados". Reutiliza `base.css`, `pedidos.css`, `catalogo.js`, `estado.js` e `colofao.js` da 002 e `respostas.css`, `hierarquia.css` e `respostas.js` da 003; o que é novo está em `src/cliente.css` e `src/cliente.js`. O flutter-dev integra com os widgets de `lib/core/widgets/` e de `lib/features/client_requests/`; não copia o HTML. Desenho, estados, copy e decisões: `../03-design.md`.

- Tamanhos: telemóvel 390 × 844, tablet 768 × 1024, desktop 1280 × 800 (PNG a 2×). `-completo-` = página inteira (a barra fixa aparece no fim). Os PNG de estados que acontecem a meio da página abrem já nessa zona (âncora no endereço, ex.: `#escritorios`).
- **Gerar de novo:** `node docs/features/005-pedidos-cliente/renders/src/shoot.js [nomes separados por vírgula, aceita prefixo*]` (lista em `src/shots.js`; o storyboard usa os PNG, por isso gera-se no fim). Para abrir no navegador: `python3 -m http.server` na raiz e `http://localhost:8000/docs/features/005-pedidos-cliente/renders/src/novo-pedido.html?estado=normal`.
- Ícones: subconjunto da fonte Material Icons do Flutter (`src/fonts/`, Apache 2.0) com os codepoints de `Icons.*` usados da 001 à 004a. Nenhum ícone novo na 005a.
- Dados fictícios (fixtures do `03-design.md`): Maria do Carmo Figueiredo com acesso dado a Ribeira Seguros e ao Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda. (nome longo), acesso retirado a Seguros Lima & Viana (exemplo) e um pedido de acesso pendente de Douro Atlântico Mediação (exemplo).

## Para o gate 2 (um por assunto)

| # | Ficheiro | O que mostra |
| --- | --- | --- |
| 1 | `fluxo-005a.png` | Storyboard: Os meus pedidos → Novo pedido → confirmar → pedido feito → ecrã por pedido → responder → a mediadora é avisada |
| 2 | `novo-pedido-completo-desktop.png`, `novo-pedido-completo-telemovel.png` | O Novo pedido do cliente: 1 Escritórios, 2 Tipos de seguro, 3 Nota e "O que lhe vão pedir" |
| 3 | `novo-pedido-confirmar-telemovel.png` | A confirmação: a quem vai, o quê, "nenhum sabe dos outros", quantas listas vai responder |
| 4 | `meus-pedidos-completo-desktop.png` | Os meus pedidos com "Novo pedido" e os pedidos feitos pela cliente ("Pedido por si", "a 2 escritórios") |
| 5 | `pedido-completo-telemovel.png` | O ecrã por pedido: uma linha por escritório, a nota, "Propostas" vazio |
| 6 | `pedido-um-escritorio-telemovel.png` vs `responder-pedido-feito-telemovel.png` | **Decisão 1**: com 1 escritório, ecrã por pedido (A) ou direto ao ecrã de resposta (B) |
| 7 | `novo-pedido-um-escritorio-telemovel.png`, `dar-acesso-telemovel.png`, `novo-pedido-acesso-dado-desktop.png` | Escritório com o acesso retirado: dar acesso de novo e voltar ao pedido |
| 8 | `mediador-ficha-desktop.png`, `mediador-pedido-desktop.png`, `mediador-notificacoes-desktop.png` | O lado da mediadora: "Pedido pelo cliente", a nota da cliente, a notificação |

## Índice

### 1. Os meus pedidos (`src/meus-pedidos.html`)
| Ficheiros | Estado |
| --- | --- |
| `meus-pedidos-*`, `meus-pedidos-completo-telemovel`, `-desktop` | "Novo pedido" na cabeça; Por responder com 2 pedidos feitos pela cliente (a 2 escritórios) e 2 dos escritórios; Enviados com um pedido feito pela cliente a 1 escritório (Doenças Graves, etapa 3) |
| `meus-pedidos-pedido-feito-*` | Depois de pedir 2 seguros a 2 escritórios: aviso "Pedido feito" com o passo seguinte |
| `meus-pedidos-vazio-*` | Sem pedidos: "Novo pedido" passa para o corpo (uma ação principal) |
| (a carregar, erro, offline) | Iguais à 002/003; não mudam |

### 2. Novo pedido (`src/novo-pedido.html`)
| Ficheiros | Estado |
| --- | --- |
| `novo-pedido-*`, `-completo-telemovel`, `-completo-desktop` | 2 escritórios e 2 seguros escolhidos, nota; "Em curso com …" nos tipos já em curso; "Sem acesso" com o escritório retirado |
| `novo-pedido-inicio-*` | Nada escolhido: caixa tracejada e "Pedir" desativado com a razão |
| `novo-pedido-um-escritorio-*` | Só 1 escritório com acesso: caixa fixa, sem escolha |
| `novo-pedido-acesso-dado-*` | Depois de dar acesso de novo: o escritório entra na lista, escolhido, com `realce` |
| `novo-pedido-sem-escritorios-*` | Nenhum escritório com acesso: só o que falta para poder pedir (retirado e pendente) |
| `novo-pedido-limite-*` | Limite diário já atingido: aviso na cabeça e botão desativado com a razão |
| `novo-pedido-a-carregar-*` | Skeleton nos escritórios, nos tipos e na folha |
| `novo-pedido-erro-*` | Tipos de seguro não carregaram (Tentar de novo no sítio) |
| `novo-pedido-offline-*` | Faixa; tudo escolhível; "Pedir" desativado com a razão |
| `novo-pedido-confirmar-*` | Folha inferior (telemóvel) / diálogo de 480 (tablet, desktop) |
| `novo-pedido-a-pedir-*` | "A pedir…" com spinner no botão; "Rever antes" desativado |
| `novo-pedido-erro-envio-*` | Falha de rede: erro dentro da folha, "Tentar de novo" |
| `novo-pedido-limite-envio-*` | O servidor recusou pelo limite: erro dentro da folha, só "Voltar ao pedido" |

### 3. Dar acesso de novo (`src/dar-acesso.html`)
| Ficheiros | Estado |
| --- | --- |
| `dar-acesso-*`, `dar-acesso-completo-telemovel` | O consentimento da 001 iniciado pela cliente: o que o escritório volta a ver (incluindo o pedido antigo), texto completo, "Cancelar" / "Dar acesso" iguais |
| `dar-acesso-erro-*` | Não registou: erro na barra, "Tentar de novo" |

### 4. Ecrã por pedido (`src/pedido.html`)
| Ficheiros | Estado |
| --- | --- |
| `pedido-*`, `pedido-completo-telemovel`, `-desktop` | Acidentes Pessoais a 2 escritórios: um a meio (Continuar), outro por responder (Responder) |
| `pedido-um-escritorio-*` | Opção A da decisão 1: o mesmo ecrã com 1 escritório |
| `pedido-acesso-retirado-*` | Pets: um escritório já com documentos enviados, outro com o acesso retirado |
| `pedido-a-carregar-*`, `pedido-erro-*`, `pedido-offline-*`, `pedido-nao-encontrado-*` | Skeleton por linha de escritório; erro; faixa com a hora do último estado; não encontrado |

### 5. Responder a um pedido feito pela cliente (`src/responder.html`)
| Ficheiros | Estado |
| --- | --- |
| `responder-pedido-feito-*`, `-completo-telemovel` | Opção B da decisão 1: logo depois de pedir 1 seguro a 1 escritório. Cabeça nova ("Pedido ao escritório …", "Pedido por si"), aviso "Pedido feito", sugestão do dossiê; o resto é o ecrã da 003 |

### 6. Mediador (`src/mediador.html`)
| Ficheiros | Estado |
| --- | --- |
| `mediador-ficha-*` | Ficha da cliente: "Pedido pelo cliente" ao lado do tipo; a coluna Criado só com a data |
| `mediador-pedido-*`, `-completo-telemovel`, `-desktop` | Pedido aberto, origem cliente, etapa 1: "De {cliente}", nota da cliente, "Ainda não enviado", lista do tipo |
| `mediador-notificacoes-*` | "{cliente} iniciou um pedido de {tipo}" (folha lateral; ecrã inteiro no telemóvel) |
