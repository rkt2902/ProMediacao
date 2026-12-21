# Renders da 008: Os meus seguros (gate 2)

Referências visuais de cada ecrã e estado da 008, feitas **antes** da implementação.

- **Como são feitas:** HTML estático, só com os tokens de `docs/design/DESIGN.md` e as fontes reais de `assets/fonts/`, com as regras "Hierarquia e separação" e "Feedback e estados". Mesmo método da 006 e da 007a (Playwright, PNG a 2×).
- **O que reutilizam (por caminho relativo, sem alterar):**
  - da 002: `base.css`, `pedidos.css`, `catalogo.js`, `estado.js` e `colofao.js`;
  - da 003: `respostas.css`, `hierarquia.css` e `respostas.js`;
  - da 005a: `cliente.css` e `cliente.js` (ícones);
  - da 006a: `publico.css` e `publico.js` (`ChoiceField`, rádios, escolha do caminho).
- **O que é novo:** `src/seguros.css`, `src/seguros.js` (fixtures e fragmentos), `src/seguros.html` (lista, detalhe, formulário), `src/pedir.html`, `src/sino.html`, `src/fluxo.html`.
- **Ecrãs de outras features:** "Os meus pedidos" (006a), o pedido da 005a, as ofertas da 006b e "Apagar a conta" (007a) abrem-se **tal como estão** e recebem por cima só a parte nova da 008, por `src/inject.js`. Nada desses ficheiros foi copiado nem alterado. No pedido da 005a, a lista de itens, o painel de progresso e as etapas saem do render (na etapa 4 já não há nada a responder).
- **Para o flutter-dev:** integra com os widgets de `lib/core/widgets/` (mapa em `../03-design.md`, "Componentes e tokens") e não copia o HTML.
- **Onde está o resto:** desenho, estados, copy, motion, acessibilidade e decisões estão em `../03-design.md`.

## Como usar

- **Tamanhos:** telemóvel 390 × 844, tablet 768 × 1024 e desktop 1280 × 800, em PNG a 2×. `-completo-` é a página inteira.
  - Em tablet e desktop, o detalhe e o formulário são a **folha lateral** (440) sobre a lista; no telemóvel são página (o formulário em ecrã inteiro, sem colofão).
  - Estados a meio da página abrem nessa zona (âncoras `#data`, `#novo`, `#atalho`, `#seguros`, `#apagado`).
- **Gerar de novo:** `node docs/features/008-meus-seguros/renders/src/shoot.js [nomes separados por vírgula, aceita prefixo*]`. A lista está em `src/shots.js`. O `fluxo-008` usa os PNG, por isso gera-se no fim.
- **Abrir no navegador:** `python3 -m http.server` na raiz do repositório e depois `http://localhost:8000/docs/features/008-meus-seguros/renders/src/seguros.html?ecra=detalhe&id=auto` (parâmetros no comentário do topo de cada HTML).
- **Ícones:** nenhum novo (`schedule`, `warning_amber`, `info_outline`, `add`, `arrow_forward`, `chevron_right`, `search`).
- **Dados fictícios:** hoje é 16 dez 2026. Maria do Carmo Figueiredo, 5 seguros: Automóvel/Fidelidade (9 jan 2027, 24 dias), Multirriscos Habitação/Ageas (3 fev 2027, 49 dias), Saúde/Médis (1 abr 2027), Acidentes de Trabalho (prémio variável)/"Outra: Caravela, Companhia de Seguros, S.A., sucursal do Porto" (30 jun 2027, o caso longo) e Pets/Allianz (4 dez 2026, data passada). Joana Rebelo Antunes para "Os meus pedidos" vazio.

## Para o gate 2 (um por assunto)

| # | Ficheiro | O que mostra |
| --- | --- | --- |
| 1 | `fluxo-008.png` | Storyboard em três filas: registar um seguro (telemóvel); o aviso no sino e a decisão (desktop); data passada e apagar (telemóvel) |
| 2 | `inicio-telemovel.png`, `inicio-completo-desktop.png` | **DD5**: a entrada é uma secção em "Os meus pedidos", antes de "Com quem partilho" |
| 3 | `lista-desktop.png`, `lista-telemovel.png`, `lista-completo-desktop.png` | O "livro de renovações": grupos pela janela dos avisos, data à direita, urgência pela posição e pela palavra |
| 4 | `detalhe-renovacao-desktop.png`, `detalhe-renovacao-completo-telemovel.png` | O seguro: dados, Editar/Apagar, "Pedidos do mesmo tipo" e "Novo pedido" em contorno com a frase neutra (**DD2**) |
| 5 | `form-preenchido-completo-telemovel.png`, `form-novo-desktop.png`, `form-erros-telemovel.png` | O formulário: seguradora "Outra", **DD3** (data em Dia / Mês / Ano), erros no sítio |
| 6 | `detalhe-data-a-atualizar-telemovel.png`, `form-data-passada-telemovel.png` | D5 A: data passada, "Atualizar a data", sem cálculo automático |
| 7 | `sino-telemovel.png`, `sino-desktop.png` | **DD1**: "Renovação a 9 jan 2027: Automóvel", sem contagem, sem seguradora nem prémio |
| 8 | `pedir-desktop.png`, `pedir-so-escritorio-telemovel.png`, `pedir-sem-escritorio-telemovel.png` | 5.1/5.2: a escolha da 006a com o tipo fixo e a frase neutra por tipo |
| 9 | `atalho-publico-desktop.png`, `atalho-pedido-desktop.png`, `atalho-form-telemovel.png`, `atalho-duplicado-telemovel.png` | 6.1/6.2: "Já tenho este seguro", o formulário pré-preenchido em realce, e o duplicado |
| 10 | `apagar-conta-desktop.png`, `apagar-conta-completo-telemovel.png` | 007a: "Seguros registados" em "O que é apagado" e os avisos que param ao pedir |

## Índice

### 1. Os meus pedidos (006a com a secção nova)
| Ficheiros | Estado |
| --- | --- |
| `inicio-*`, `inicio-completo-*` | Maria do Carmo: "Os meus seguros 5", o próximo a renovar, "Ver os meus seguros" |
| `inicio-vazio-*` | Joana: "Registe os seguros que já tem…" e "Adicionar seguro" em contorno |

### 2. Lista (`src/seguros.html?ecra=lista`)
| Ficheiros | Estado |
| --- | --- |
| `lista-*`, `lista-completo-*` | Os 5 seguros em 3 grupos; "Outra" longa com reticências |
| `lista-vazio-*` | Nenhum seguro: o que ganha e o que precisa, "Adicionar seguro" |
| `lista-a-carregar-*` | Skeleton de 3 linhas |
| `lista-erro-*` | Não abriu: aviso de erro com "Tentar de novo" |
| `lista-offline-*` | Faixa, último estado lido, "Adicionar seguro" desativado com a razão |
| `lista-guardado-*` | Acabado de guardar: a linha nova com realce, levada à vista |
| `lista-apagado-*` | Acabado de apagar: a linha saiu, toast "Seguro apagado: Pets." |
| `lista-nao-existe-*` | Aberto por uma notificação ou endereço de um seguro que não existe (3.4, 4.5) |
| `lista-limite-*` | 30 seguros: "Adicionar seguro" desativado com a razão |

### 3. Detalhe (`src/seguros.html?ecra=detalhe&id=`)
| Ficheiros | Estado |
| --- | --- |
| `detalhe-*` | Saúde (106 dias): um pedido do mesmo tipo; só o caminho "escritório" na frase neutra |
| `detalhe-renovacao-*`, `-completo-telemovel` | Automóvel, renova em 24 dias: 2 pedidos do mesmo tipo |
| `detalhe-data-a-atualizar-*` | Pets, data passada: aviso com "Atualizar a data"; sem pedidos do mesmo tipo |
| `detalhe-longo-*`, `-completo-telemovel` | Seguradora "Outra" e nota longas, a quebrar em várias linhas |
| `detalhe-offline-*` | Editar e Apagar desativados com a razão |
| `detalhe-a-carregar-*` | Skeleton da folha |
| `detalhe-apagar-*`, `detalhe-a-apagar-*`, `detalhe-erro-apagar-*` | Confirmação (folha inferior / diálogo de 480), "A apagar…", erro dentro do diálogo |

### 4. Formulário (`src/seguros.html?ecra=form&modo=`)
| Ficheiros | Estado |
| --- | --- |
| `form-novo-*`, `-completo-telemovel` | Vazio |
| `form-preenchido-*`, `-completo-telemovel` | Acidentes de Trabalho, "Outra" com o nome (55 de 60), prémio e nota |
| `form-escolher-seguradora-*` | Lista da seguradora aberta, com procura e "Outra" fixa no fim |
| `form-erros-*` | Tipo e seguradora em falta, data fora do intervalo; frase por cima de Guardar |
| `form-data-passada-*` | Aviso não bloqueante "Esta data já passou" |
| `form-a-guardar-*`, `form-erro-guardar-*` | "A guardar…"; falhou, o texto fica, "Tentar de novo" |
| `form-editar-*` | Editar seguro (Automóvel) |

### 5. Atalho "Já tenho este seguro"
| Ficheiros | Estado |
| --- | --- |
| `atalho-publico-*` | 006b, prémio confirmado: o atalho por baixo da comparação |
| `atalho-pedido-*` | 005a, pedido na etapa 4: o atalho por baixo da cabeça |
| `atalho-form-*` | O formulário aberto pelo atalho: tipo e seguradora em realce |
| `atalho-duplicado-*` | 6.2: "Já tem este seguro registado. Quer abri-lo?" |

### 6. Novo pedido com o tipo (`src/pedir.html`)
| Ficheiros | Estado |
| --- | --- |
| `pedir-*`, `pedir-completo-*` | Automóvel: os dois caminhos iguais |
| `pedir-so-escritorio-*` | Saúde: só o caminho dos escritórios com acesso |
| `pedir-sem-escritorio-*` | Saúde sem nenhum escritório: o que fazer, "Voltar ao seguro" |

### 7. Sino (`src/sino.html`)
| Ficheiros | Estado |
| --- | --- |
| `sino-*` | Dois avisos por ler (30 e 60 dias) e um lido, com uma notificação da 006b de contexto; folha lateral em médio e largo, página no telemóvel |

### 8. Apagar a conta (007a com a linha nova)
| Ficheiros | Estado |
| --- | --- |
| `apagar-conta-*`, `apagar-conta-completo-*` | "Seguros registados · 5 seguros…" em "O que é apagado"; "Os avisos de renovação dos seus seguros param." em "Ao pedir" |
