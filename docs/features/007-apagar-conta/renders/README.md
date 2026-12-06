# Renders da 007a: apagar a conta (gate 2)

Referências visuais de cada ecrã e estado da 007a, feitas **antes** da implementação.

- **Como são feitas:** HTML estático, só com os tokens de `docs/design/DESIGN.md` e as fontes reais de `assets/fonts/`, com as regras "Hierarquia e separação" e "Feedback e estados". Mesmo método da 006 (Playwright, PNG a 2×).
- **O que reutilizam (por caminho relativo, sem alterar):**
  - da 002: `base.css`, `pedidos.css`, `catalogo.js`, `estado.js` e `colofao.js`;
  - da 003: `respostas.css`, `hierarquia.css` e `respostas.js`;
  - da 005a: `cliente.css` e `cliente.js` (ícones);
  - da 006a: `publico.css` e `publico.js`.
- **O que é novo:** `src/apagar.css` e `src/apagar.js`. Nenhum token, cor, fonte ou ícone novo.
- **Para o flutter-dev:** integra com os widgets de `lib/core/widgets/` (`PageFrame`, `SectionHeader`, `RuledList`, `WorkSheet`, `LabeledField`, `ButtonPair`, `DestructiveButton`, `InlineNotice`, `OfflineBar`) e não copia o HTML.
- **Onde está o resto:** desenho, estados, copy, motion, acessibilidade e decisões estão em `../03-design.md`.

## Como usar

- **Tamanhos:** telemóvel 390 × 844, tablet 768 × 1024 e desktop 1280 × 800. `-completo-` é a página inteira.
  - Os estados da folha de confirmação abrem já nela (âncora `#confirmar`); "a carregar" abre em `#quem`; a conta em `#conta`.
- **Gerar de novo:** `node docs/features/007-apagar-conta/renders/src/shoot.js [nomes separados por vírgula, aceita prefixo*]`. A lista está em `src/shots.js`. O `fluxo-007` usa os PNG, por isso gera-se no fim.
- **Abrir no navegador:** `python3 -m http.server` na raiz do repositório e depois `http://localhost:8000/docs/features/007-apagar-conta/renders/src/apagar.html?estado=pronto`.
- **Dados fictícios:** Maria do Carmo Figueiredo (2 escritórios com acesso, 17 ficheiros, 3 pedidos a escritórios, 1 pedido público aberto), pedido a 6 dez 2026, 10:14, apagamento a 13 dez 2026, 10:14. Joana Rebelo Antunes para a conta sem nada guardado.

## Para o gate 2 (um por assunto)

| # | Ficheiro | O que mostra |
| --- | --- | --- |
| 1 | `fluxo-007.png` | Storyboard em três filas: pedir, desistir durante os 7 dias, e o fim |
| 2 | `conta-telemovel.png`, `conta-desktop.png` | A entrada: 3.ª linha "Apagamento" em "A sua conta" (fim de Com quem partilho), "Apagar a conta" em contorno com texto a lacre |
| 3 | `apagar-completo-telemovel.png`, `apagar-completo-desktop.png` | O ecrã de consequências: Quando · Quem deixa de ver · O que é apagado (contagens) · O que fica conservado e porquê; a folha de confirmação no fim |
| 4 | `apagar-confirmar-email-telemovel.png`, `apagar-link-enviado-telemovel.png` | **Decisão 3**: a reautenticação por email quando a sessão tem mais de 10 min (o caso comum) |
| 5 | `apagar-pronto-telemovel.png`, `apagar-pronto-desktop.png`, `apagar-sem-palavra-telemovel.png` | **Decisão 1**: escrever APAGAR; "Manter a conta" e "Apagar a conta" do mesmo tamanho, a segura primeiro; botão sempre ativo e erro no campo |
| 6 | `carencia-pedido-completo-telemovel.png`, `carencia-desktop.png` | A carência: "A sua conta vai ser apagada a 13 dez 2026", "Cancelar o apagamento" logo a seguir à cabeça |
| 7 | `cancelado-telemovel.png`, `cancelado-link-telemovel.png` | **Decisão 2**: depois de cancelar (na app e no email) |
| 8 | `apagada-telemovel.png` | O fim: sessão terminada, "Conta apagada" |
| 9 | `email-pedido-telemovel.png`, `email-concluido-telemovel.png`, `email-cancelado-telemovel.png` | Os emails (**decisão 4**: o 3.º, "Apagamento cancelado", vem da story 2 da spec) |

## Índice

### 1. A sua conta (`src/conta.html`)
| Ficheiros | Estado |
| --- | --- |
| `conta-*` | Maria do Carmo: Email, Palavra-passe e a linha nova "Apagamento" |
| `cancelado-*` | Depois de cancelar na app: aviso na cabeça; os 2 escritórios em "Sem acesso", Retirado a 6 dez 2026 |

### 2. Apagar a conta (`src/apagar.html`)
| Ficheiros | Estado |
| --- | --- |
| `apagar-*`, `apagar-completo-*` | Topo da página e página inteira; sessão não recente (a folha pede o email) |
| `apagar-vazio-completo-*` | Joana: "Não há nada guardado além da conta." |
| `apagar-a-carregar-*` | Contagens em skeleton; a folha também |
| `apagar-erro-abrir-*` | As contagens não chegaram: aviso de erro com Tentar de novo |
| `apagar-confirmar-email-*` | "Confirmar que é você": Manter a conta / Confirmar por email |
| `apagar-link-enviado-*` | "Enviámos um link para…", "Enviar outra vez" com espera |
| `apagar-confirmado-*` | Voltou pelo link: "Confirmou que é você às 10:12. Pode apagar até às 10:22.", campo vazio |
| `apagar-pronto-*` | APAGAR escrito |
| `apagar-sem-palavra-*` | "apagr": erro no campo, foco no campo |
| `apagar-a-pedir-*` | "A pedir…" no botão; campo e "Manter a conta" bloqueados |
| `apagar-erro-*` | O servidor falhou: aviso de erro dentro da folha, o botão passa a "Tentar de novo" |
| `apagar-expirou-*` | Passaram 10 min: a folha volta ao passo do email, com o porquê |
| `apagar-offline-*`, `apagar-offline-confirmar-*` | Faixa; página legível; "Apagar a conta" desativado com a razão |

### 3. Carência (`src/carencia.html`)
| Ficheiros | Estado |
| --- | --- |
| `carencia-pedido-*`, `carencia-pedido-completo-*` | Chegada depois de pedir: "Apagamento pedido." |
| `carencia-*` | Visita seguinte, sem aviso |
| `carencia-ja-pedido-*` | Pedido repetido noutro aparelho: "O apagamento já tinha sido pedido." |
| `carencia-a-cancelar-*` | "A cancelar…" no botão |
| `carencia-erro-*` | Erro no elemento: a conta continua marcada |
| `carencia-offline-*` | Faixa; botão desativado com a razão |
| `carencia-sem-email-*` | O email com o link para cancelar não saiu: diz-se, cancelar aqui continua possível |

### 4. Sem sessão (`src/acesso.html`)
| Ficheiros | Estado |
| --- | --- |
| `cancelado-link-*` | O link do email cancelou: "Apagamento cancelado", Entrar |
| `link-invalido-*` | Link caducado, usado ou de outra conta: "Este link já não é válido", sem dizer porquê |
| `apagada-*` | O fim: "Conta apagada", sessão terminada |

### 5. Emails (`src/email.html`)
| Ficheiros | Email |
| --- | --- |
| `email-pedido-*` | Pedido aceite, com "Cancelar o apagamento" (uso único, até 13 dez 2026, 10:14) |
| `email-concluido-*` | Apagamento concluído: o último email |
| `email-cancelado-*` | Apagamento cancelado |
