# Renders da 006: pedido público (gate 2 da 006a e da 006b)

A 006a está nesta pasta; a 006b está em `006b/` (ver "Gate 2 da 006b", no fim).

Estas são as referências visuais de cada ecrã e estado da fase 006a, feitas **antes** da implementação.

- **Como são feitas:** HTML estático, só com os tokens de `docs/design/DESIGN.md` e as fontes reais de `assets/fonts/`, com as regras "Hierarquia e separação" e "Feedback e estados".
- **O que reutilizam:**
  - da 002: `base.css`, `pedidos.css`, `catalogo.js`, `estado.js` e `colofao.js`;
  - da 003: `respostas.css`, `hierarquia.css` e `respostas.js`;
  - da 005a: `cliente.css` e `cliente.js`, que trazem os ícones.
- **O que é novo:** está em `src/publico.css` e `src/publico.js`.
- **Para o flutter-dev:** integra com os widgets de `lib/core/widgets/` e não copia o HTML.
- **Onde está o resto:** desenho, estados, copy e decisões estão em `../03-design.md`.

## Como usar

- **Tamanhos:** telemóvel 390 × 844, tablet 768 × 1024 e desktop 1280 × 800, em PNG a 2×.
  - `-completo-` é a página inteira; a barra fixa aparece no fim.
  - Os estados que acontecem a meio da página abrem já nessa zona, com uma âncora no endereço (`#carro`, `#onde`, `#dados`, `#conta`).
- **Gerar de novo:** `node docs/features/006-pedido-publico/renders/src/shoot.js [nomes separados por vírgula, aceita prefixo*]`.
  - A lista está em `src/shots.js`.
  - O storyboard `fluxo-006a` usa os PNG, por isso gera-se no fim.
- **Abrir no navegador:** `python3 -m http.server` na raiz do repositório e depois `http://localhost:8000/docs/features/006-pedido-publico/renders/src/previa.html?estado=normal`.
- **Ícones:** nenhum ícone novo. São os do subconjunto da 005a (`visibility`, `visibility_off`, `schedule`, `block`, rádios, `mail`).
- **Turnstile:** o widget do Cloudflare é uma **representação aproximada**. O real é externo, tem 300 × 65 e não se estiliza.
- **Dados fictícios** (fixtures do `03-design.md`):
  - Joana Rebelo Antunes: conta nova, sem escritórios.
  - Maria do Carmo Figueiredo: com 2 escritórios com acesso.
  - Ana Martins (Ribeira Seguros, Porto): adesão com 2 tipos e 3 distritos.

## Para o gate 2 (um por assunto)

| # | Ficheiro | O que mostra |
| --- | --- | --- |
| 1 | `fluxo-006a.png` | Storyboard em duas filas. A cliente no telemóvel: criar conta, link, pedido público, pré-visualização, publicado. A mediadora no desktop: adesão, ligado, sino, lista, resumo |
| 2 | `registo-completo-telemovel.png`, `registo-desktop.png`, `registo-enviado-telemovel.png`, `entrar-telemovel.png` | O registo aberto: como funciona em 3 passos, Turnstile, aviso de privacidade em rascunho, resposta neutra, e a entrada nova em Entrar |
| 3 | `novo-pedido-desktop.png`, `novo-pedido-telemovel.png` | **Decisão 1**: escolher o caminho numa página própria, com "Quem vê / O que vê / Depois" e dois botões iguais |
| 4 | `formulario-completo-desktop.png`, `formulario-completo-telemovel.png`, `formulario-casa-completo-desktop.png` | O formulário: 11 escolhas sem texto livre, e "O que os escritórios veem / Nunca veem" ao lado (largo) ou numa linha (compacto) |
| 5 | `previa-completo-desktop.png`, `previa-completo-telemovel.png`, `previa-casa-desktop.png` | A pré-visualização: a folha exata com o campo simplificado, "Quem vê este resumo" e "Fica consigo até escolher", a autorização e Publicar / Alterar respostas iguais |
| 6 | `pedido-publicado-completo-telemovel.png`, `pedido-sem-ofertas-telemovel.png`, `pedido-cancelar-telemovel.png` | O pedido do cliente: "À espera de ofertas", o lugar das ofertas (vazio), a mesma folha, as saídas sem ofertas e o cancelamento |
| 7 | `meus-pedidos-completo-desktop.png`, `meus-pedidos-vazio-telemovel.png` | A secção "Pedidos públicos" em Os meus pedidos, e o vazio de quem acabou de se registar |
| 8 | `mediador-clientes-desligado-desktop.png`, `mediador-adesao-desktop.png`, `mediador-adesao-fim-desktop.png`, `mediador-clientes-ligado-completo-desktop.png` | **Decisão 3**: a adesão a partir de "A sua conta e o escritório", na folha lateral com os termos, e a entrada nova depois de ligar |
| 9 | `mediador-lista-desktop.png`, `mediador-resumo-completo-desktop.png`, `mediador-resumo-telemovel.png` | O lado do mediador: a lista por tipo e distrito, com referência aleatória e sem cliente, e o resumo com "O que o escritório não vê" |
| 10 | `previa-desktop.png` vs `pedido-desktop.png` vs `mediador-resumo-desktop.png` | A mesma folha nos três sítios. As marcas de simplificação aparecem só do lado do cliente |

A **decisão 2** ("Propostas" na 005a) não tem render: é tirar uma secção de um ecrã da 005a. Está descrita no `03-design.md`.

## Índice

### 1. Criar conta e Entrar (`src/registo.html`)
| Ficheiros | Estado |
| --- | --- |
| `registo-*`, `registo-completo-telemovel` | Preenchido, verificação feita. Em largo, os passos ficam à direita; em compacto e médio, por cima do formulário |
| `registo-inicio-*` | Vazio, com o Turnstile "A verificar…" |
| `registo-verificacao-erro-*` | O servidor recusou o token: erro por baixo da verificação e o widget de volta à caixa |
| `registo-enviado-*` | Resposta neutra (igual para conta existente, mediador, admin e limites), "Enviar outra vez" com espera |
| `registo-rede-*` | Falha de rede: erro por cima do botão, "Tentar de novo" |
| `registo-offline-*` | Faixa e botão desativado com a razão |
| `entrar-*` | Entrar da 001 com o bloco "Ainda não tem conta?" |

### 2. Escolher o caminho (`src/novo-pedido.html`)
| Ficheiros | Estado |
| --- | --- |
| `novo-pedido-*` | Maria do Carmo, com 2 escritórios com acesso: os dois caminhos |
| `novo-pedido-a-carregar-*` | Skeleton por caminho |

### 3. Formulário (`src/formulario.html`)
| Ficheiros | Estado |
| --- | --- |
| `formulario-*`, `formulario-completo-*` | Automóvel com 11 de 11 respostas e o modelo da lista |
| `formulario-casa-*`, `formulario-casa-completo-*` | Multirriscos Habitação preenchido (capitais com ajuda) |
| `formulario-inicio-*` | Sem tipo: caixa tracejada e botão desativado com a razão |
| `formulario-sem-escritorios-*` | Aberto logo de "Os meus pedidos" (sem escritórios): apoio e linha dos tipos próprios |
| `formulario-incompleto-*` | Carregou com 2 respostas em falta: erros no sítio e a frase na barra |
| `formulario-escolher-distrito-*` | Lista de distritos aberta: folha inferior (telemóvel) e lista ancorada (tablet, desktop) |
| `formulario-limite-*` | Limite já atingido: aviso na cabeça e botão desativado |
| `formulario-offline-*` | Faixa; pode responder; ver o resumo desativado com a razão |
| `formulario-a-carregar-*`, `formulario-erro-*` | Perguntas a carregar; não carregaram (Tentar de novo no sítio) |

### 4. Pré-visualização (`src/previa.html`)
| Ficheiros | Estado |
| --- | --- |
| `previa-*`, `previa-completo-*` | Automóvel em Braga, com o modelo simplificado para SUV |
| `previa-casa-*` | Multirriscos em Bragança, com "moradia isolada" simplificada para Moradia |
| `previa-a-gerar-*`, `previa-erro-gerar-*` | O servidor a gerar o resumo; falhou (Publicar desativado com a razão) |
| `previa-a-publicar-*`, `previa-erro-publicar-*` | "A publicar…"; falha de rede com o erro na barra |
| `previa-limite-publicar-*` | O servidor recusou pelo limite: nada publicado, só "Ver os meus pedidos" |
| `previa-offline-*` | Faixa e Publicar desativado com a razão |

### 5. Pedido público do cliente (`src/pedido.html`)
| Ficheiros | Estado |
| --- | --- |
| `pedido-publicado-*`, `pedido-publicado-completo-*` | Chegada depois de publicar: aviso "Pedido publicado." |
| `pedido-*` | À espera de ofertas (sem aviso) |
| `pedido-sem-ofertas-*` | 5 dias sem ofertas (Maria do Carmo): duas saídas iguais |
| `pedido-cancelado-*` | Cancelado: sem bloco de cancelar |
| `pedido-cancelar-*`, `pedido-a-cancelar-*`, `pedido-erro-cancelar-*` | Confirmação: folha inferior (telemóvel) ou diálogo de 480; "A cancelar…"; erro dentro do diálogo |
| `pedido-a-carregar-*`, `pedido-erro-*`, `pedido-offline-*`, `pedido-nao-encontrado-*` | Skeleton; não abriu; sem ligação (cancelar desativado); não encontrado |

### 6. Os meus pedidos (`src/meus-pedidos.html`)
| Ficheiros | Estado |
| --- | --- |
| `meus-pedidos-*`, `meus-pedidos-completo-*` | Maria do Carmo: Por responder e a secção "Pedidos públicos" com 3 estados |
| `meus-pedidos-vazio-*` | Joana, acabada de registar (chega aqui pelo link) |

### 7. Mediador: adesão (`src/mediador.html?ecra=clientes`)
| Ficheiros | Estado |
| --- | --- |
| `mediador-clientes-desligado-*`, `-completo-*` | Clientes com a linha "Pedidos públicos · Desligado" no grupo da conta |
| `mediador-adesao-*`, `mediador-adesao-completo-telemovel`, `mediador-adesao-fim-*` | A folha "Receber pedidos públicos" (página inteira no telemóvel); o fim com os termos e os botões |
| `mediador-adesao-erro-*` | Validação: n.º ASF e nenhum tipo |
| `mediador-adesao-a-ligar-*`, `mediador-adesao-erro-ligar-*` | "A ligar…"; o servidor falhou (nada alterado) |
| `mediador-clientes-ligado-*`, `-completo-*` | Depois de ligar: realce na linha e a entrada por baixo da cabeça |
| `mediador-adesao-alterar-*`, `mediador-adesao-desligar-*` | Alterar tipos e distritos; confirmar "Deixar de receber" |
| `mediador-notificacoes-*` | "Novo pedido público: Automóvel, Braga" no sino |

### 8. Mediador: lista e resumo (`src/mediador.html?ecra=lista|resumo`)
| Ficheiros | Estado |
| --- | --- |
| `mediador-lista-*`, `-completo-*` | 6 de 23, filtros, "Ofertas n de 3" e o prazo |
| `mediador-lista-vazio-*`, `mediador-lista-sem-adesao-*` | Sem pedidos nos tipos e distritos; a adesão desligada (entrada direta) |
| `mediador-lista-a-carregar-*`, `mediador-lista-erro-*`, `mediador-lista-offline-*` | Skeleton; erro; sem ligação ("Mostrar mais" desativado) |
| `mediador-resumo-*`, `-completo-*` | O resumo, só leitura, e "O que o escritório não vê" |
| `mediador-resumo-a-carregar-*`, `mediador-resumo-indisponivel-*` | Skeleton; "Este pedido já não está disponível" |

## Não renderizado (igual a ecrãs já aprovados)

- O botão "A enviar…" do registo, que segue "A publicar…".
- O offline da adesão, que segue a 004a.
- O link expirado (ecrã da 001).
- Os estados de carregar, erro e offline de Os meus pedidos (iguais à 005a).
- O que é da 006b e da 006c: ofertas, escolha, suspensão, limite de leitura, fusível e admin.

---

# Gate 2 da 006b: ofertas, escolha, prémio firme, Recusar e Bloquear

Referências da fase 006b em `006b/`, feitas **antes** da implementação, com o mesmo método e o mesmo harness da 006a.

- **O que é novo:** `src/ofertas.css` e `src/ofertas.js` (a folha da oferta `OfferSheet` e as fixtures), e as páginas `src/ofertas.html`, `src/escolher.html`, `src/pedido-feito.html`, `src/meus-pedidos-ofertas.html`, `src/mediador-ofertas.html` e `src/fluxos-006b.html`. Reutiliza tudo o que a 006a reutiliza, mais `publico.css` e `publico.js`.
- **Gerar de novo:** `node docs/features/006-pedido-publico/renders/src/shoot.js 006b [nomes, aceita prefixo*]`. A lista está em `src/shots-006b.js`; `fluxo-006b` usa os PNG, por isso gera-se no fim. Sem o argumento `006b`, o comando gera a 006a como antes.
- **Abrir no navegador:** `http://localhost:8000/docs/features/006-pedido-publico/renders/src/ofertas.html?estado=normal` (estados no comentário de cada página).
- **Ícones:** nenhum novo (`check`, `remove_circle_outline`, `schedule`, `block`, `undo`, `visibility`, `visibility_off`, `warning_amber`, do subconjunto da 005a).
- **Dados fictícios** (fixtures do `03-design.md`, "Fixtures (006b)"): o Automóvel da Joana em Braga (`7KQ-4M2`); 3 ofertas por ordem de chegada (Ribeira Seguros 410 a 520 €, Gabinete … Vale do Sousa & Filhos, Lda. 465 a 590 € com a nota de 194 caracteres, Minho Seguros Mediação 380 a 495 € sem nota); escolha a 5 dez 2026, prazo de confirmação a 10 dez (o dia 8 é feriado); prémio firme 498 € ou 590 € (14% acima).

## Para o gate 2 da 006b (um por assunto)

| # | Ficheiro (em `006b/`) | O que mostra |
| --- | --- | --- |
| 1 | `fluxo-006b.png` | Storyboard em três filas: a mediadora dá a oferta (desktop); a cliente compara e escolhe (telemóvel); o escritório confirma o prémio e a cliente vê os dois valores |
| 2 | `ofertas-completo-desktop.png`, `ofertas-telemovel.png`, `ofertas-uma-desktop.png` | **Decisão 1**: as 3 folhas lado a lado com as linhas alinhadas, por ordem de chegada, "Indicativo" em todas, o mesmo botão; empilhadas no telemóvel; 1 oferta em 640 |
| 3 | `ofertas-indisponivel-desktop.png`, `ofertas-terminou-telemovel.png` | Oferta expirada e "Já não disponível" (bloqueio, sem motivo); 14 dias sem escolha |
| 4 | `escolher-completo-desktop.png`, `escolher-telemovel.png`, `escolher-outra-telemovel.png` | A escolha é o consentimento: o nome do escritório, "Quem passa a ver / Fica consigo", o que acontece a seguir, o texto da 001; "Cancelar" e "Dar acesso e escolher" iguais |
| 5 | `pedido-feito-desktop.png`, `meus-pedidos-ofertas-telemovel.png` | Depois de escolher: o ecrã de resposta da 005a com "Acesso dado a Ribeira Seguros. Pedido feito." e a secção "Pedido público"; Os meus pedidos com os estados novos |
| 6 | `ofertas-escolhida-telemovel.png`, `ofertas-prazo-desktop.png`, `ofertas-trocar-telemovel.png`, `ofertas-recusado-desktop.png` | À espera da confirmação (as outras sem "Escolher", com a razão); prazo passado; **decisão 3**: "E o acesso de Ribeira Seguros?" com dois botões iguais; o escritório recusou |
| 7 | `ofertas-confirmado-desktop.png`, `ofertas-acima-completo-telemovel.png`, `ofertas-retirar-telemovel.png` | Indicativo e confirmado lado a lado na cabeça; 14% acima com o motivo, o aviso e "Retirar acesso e voltar às ofertas" |
| 8 | `mediador-resumo-desktop.png`, `mediador-resumo-enviada-desktop.png`, `mediador-resumo-telemovel.png` | O resumo com a coluna "A sua oferta" e "Dar oferta"; depois de enviar, "Oferta enviada" no sítio, por cima da folha como o cliente a vê |
| 9 | `mediador-oferta-completo-desktop.png`, `mediador-oferta-completo-telemovel.png`, `mediador-oferta-erro-desktop.png`, `mediador-oferta-nota-telemovel.png` | **Decisão 2**: "Dar oferta" numa página com "Assim o cliente vê a sua oferta" ao vivo; validação do intervalo (1,35 ×) e nota com contactos |
| 10 | `mediador-ofertas-desktop.png`, `mediador-ofertas-telemovel.png` | **Decisão 4 e 7**: "As minhas ofertas" como 2.ª secção de Pedidos públicos, com os 5 carimbos (Escolhida a verde) |
| 11 | `mediador-pedido-completo-desktop.png`, `mediador-pedido-acima-desktop.png`, `mediador-pedido-confirmar-telemovel.png`, `mediador-pedido-confirmado-desktop.png` | O pedido nascido da escolha: "Confirmar o prémio" com o motivo acima do máximo, a confirmação antes e o resultado no sítio |
| 12 | `mediador-pedido-recusar-telemovel.png`, `mediador-resumo-bloquear-desktop.png`, `mediador-bloqueados-desktop.png` | Recusar (final, o acesso mantém-se); Bloquear pelo resumo sem saber quem é; desbloquear em Clientes |

As **decisões 5 e 6** (o cliente não recusa nem bloqueia; "Alterada a" visível ao cliente) não têm render próprio: estão descritas no `03-design.md` (a 6 aparece em `mediador-resumo-alterada-*`).

## Índice da 006b

### 9. Pedido público com ofertas (`src/ofertas.html`)
| Ficheiros | Estado |
| --- | --- |
| `ofertas-uma-*` | 1 oferta, o pedido ainda aceita ofertas ("1 oferta. Pode escolher já.") |
| `ofertas-*`, `ofertas-completo-*` | 3 ofertas, "Escolha até 19 dez 2026" |
| `ofertas-indisponivel-*` | Uma expirada e uma "Já não disponível" |
| `ofertas-escolhida-*` | À espera da confirmação, "Responder ao pedido"; as outras desativadas com a razão |
| `ofertas-prazo-*`, `ofertas-trocar-*` | O escritório não confirmou no prazo; a pergunta antes de escolher outra |
| `ofertas-recusado-*` | O escritório recusou; pode escolher outra |
| `ofertas-confirmado-*`, `ofertas-acima-*`, `ofertas-acima-completo-telemovel`, `ofertas-retirar-*` | Prémio dentro; 14% acima com o aviso; confirmação de retirar o acesso |
| `ofertas-terminou-*` | 14 dias sem escolha |
| `ofertas-a-carregar-*`, `ofertas-offline-*` | Skeleton; sem ligação ("Escolher" e "Cancelar" desativados com a razão) |

### 10. Escolher a oferta (`src/escolher.html`)
| Ficheiros | Estado |
| --- | --- |
| `escolher-*`, `escolher-completo-*` | Ribeira Seguros |
| `escolher-outra-*` | Minho Seguros Mediação, com "Ribeira Seguros deixa de ver os seus dados ao mesmo tempo." |
| `escolher-a-partilhar-*`, `escolher-erro-*` | "A partilhar…"; rede (na barra, "Tentar de novo") |
| `escolher-indisponivel-*` | O servidor recusou: só "Voltar às ofertas" |
| `escolher-offline-*`, `escolher-a-carregar-*` | Faixa e botão desativado com a razão; skeleton |

### 11 e 12. Depois de escolher (`src/pedido-feito.html`, `src/meus-pedidos-ofertas.html`)
| Ficheiros | Estado |
| --- | --- |
| `pedido-feito-*`, `pedido-feito-completo-telemovel` | Ecrã de resposta da 005a com o aviso e a secção "Pedido público" |
| `meus-pedidos-ofertas-*` | O pedido em "Por responder" e os estados novos em "Pedidos públicos" |

### 13 e 14. Mediador: resumo e Dar oferta (`src/mediador-ofertas.html?ecra=resumo|oferta`)
| Ficheiros | Estado |
| --- | --- |
| `mediador-resumo-*`, `-completo-*` | Antes de dar: "Dar oferta" na coluna (largo) ou na barra fixa |
| `mediador-resumo-enviada-*`, `mediador-resumo-enviada-completo-telemovel`, `mediador-resumo-alterada-*` | Oferta enviada (realce); já alterada uma vez |
| `mediador-resumo-offline-*`, `mediador-resumo-a-carregar-*` | Sem ligação; skeleton |
| `mediador-resumo-bloquear-*`, `mediador-resumo-bloqueado-*` | Confirmação do bloqueio; depois de bloquear |
| `mediador-oferta-*`, `-completo-*` | Formulário preenchido e a folha ao vivo (no telemóvel, os botões no fim do fluxo) |
| `mediador-oferta-inicio-*` | Vazio |
| `mediador-oferta-erro-*`, `mediador-oferta-nota-*` | Validação (intervalo, coberturas); nota com contactos recusada pelo servidor |
| `mediador-oferta-a-enviar-*`, `mediador-oferta-erro-rede-*`, `mediador-oferta-fechado-*`, `mediador-oferta-offline-*` | "A enviar a oferta…"; rede; já não aceita ofertas; sem ligação |
| `mediador-oferta-alterar-*` | Edição única |

### 15 a 18. Mediador: As minhas ofertas, confirmar o prémio, bloqueados, sino
| Ficheiros | Estado |
| --- | --- |
| `mediador-ofertas-*`, `-completo-*`, `mediador-ofertas-vazio-*` | Lista com "inclui a sua" e As minhas ofertas com os 5 estados; vazio |
| `mediador-pedido-*`, `-completo-*` | Confirmar o prémio, 498 € (dentro) |
| `mediador-pedido-acima-*`, `mediador-pedido-confirmar-*` | 590 €, motivo; a confirmação antes |
| `mediador-pedido-confirmado-*`, `mediador-pedido-prazo-*`, `mediador-pedido-recusar-*` | Confirmado; prazo passado; recusar |
| `mediador-bloqueados-*` | Bloqueados por pedido público (folha lateral; página no telemóvel) |
| `mediador-notificacoes-*` | "A sua oferta foi escolhida: Automóvel, Braga" |

## Não renderizado (006b)

Ver o fim do `03-design.md` ("Renders (006b)").

---

# Gate 2 da 006c: números, suspensão, Bloquear pela ficha e avisos

Referências da fase 006c2 em `006c/`, feitas **antes** da implementação, com o mesmo harness. Desenho em `../03-design-006c.md`.

**Polimento (10/12):** 28 PNG e o `fluxo-006c` foram regenerados com a copy acertada: Reativar devolve as ofertas, o Bloquear pela ficha só vale para os pedidos futuros, ProDossier, o fusível a 20, os corpos do sino e o colofão da Joana. A lista está em `../03-design-006c.md`, secção "Renders", e os achados em `../polimento-006c.md`.

- **O que é novo:** `src/numeros.css` e `src/numeros.js` (faixa de contagens `StatCountStrip`, tabelas numéricas e fixtures), e as páginas `src/mediador-numeros.html` (`?ecra=numeros|ficha`), `src/admin-pp.html` (`?ecra=plataforma|pp|sem-permissao`), `src/sino-006c.html` (`?perfil=mediador|cliente|admin`) e `src/fluxos-006c.html`.
- **Gerar de novo:** `node docs/features/006-pedido-publico/renders/src/shoot.js 006c [nomes, aceita prefixo*]`. A lista está em `src/shots-006c.js`; `fluxo-006c` usa os PNG (e `006b/ofertas-indisponivel-desktop.png`), por isso gera-se no fim.
- **Ícones e tokens:** nenhum novo.

## Para o gate 2 da 006c (um por assunto)

| # | Ficheiro (em `006c/`) | O que mostra |
| --- | --- | --- |
| 1 | `fluxo-006c.png` | Storyboard: o admin suspende um escritório assinalado; o escritório vê a suspensão; a cliente vê "Já não disponível"; o mediador bloqueia pela ficha |
| 2 | `numeros-desktop.png`, `numeros-tablet.png`, `numeros-telemovel.png` | **Decisão 1**: "Números do escritório" dentro de "As minhas ofertas", faixa em funil com "de quantos" |
| 3 | `numeros-sem-dados-telemovel.png`, `numeros-poucos-desktop.png` | **Decisões 2 e 3**: frase em vez de cinco zeros; nota de poucos dados |
| 4 | `numeros-suspenso-desktop.png`, `numeros-suspenso-completo-telemovel.png` | Escritório suspenso (D2 B): aviso no lugar da lista, ofertas "Já não disponível" |
| 5 | `ficha-bloquear-desktop.png`, `ficha-bloquear-telemovel.png`, `ficha-bloqueado-desktop.png`, `ficha-bloqueado-depois-desktop.png` | **Decisão 5**: Bloquear pela ficha, a confirmação, o estado no sítio e na cabeça |
| 6 | `admin-plataforma-desktop.png`, `admin-pp-completo-desktop.png`, `admin-pp-telemovel.png` | **Decisão 8**: entrada na Plataforma e página "Pedidos públicos" (mercado, escritórios, limites) |
| 7 | `admin-pp-fusivel-desktop.png`, `admin-pp-suspender-desktop.png`, `admin-pp-suspenso-desktop.png`, `admin-pp-reativar-desktop.png` | Fusível disparado; suspender com as consequências; suspenso; reativar |
| 8 | `sino-mediador-desktop.png`, `sino-cliente-telemovel.png`, `sino-admin-desktop.png` | **Decisões 6 e 7**: avisos novos no sino dos três perfis |

## Índice da 006c

| Ficheiros | Estado |
| --- | --- |
| `numeros-*`, `-completo-*` | 30 dias (normal) |
| `numeros-poucos-*`, `numeros-sem-dados-*`, `numeros-periodo-*` | 7 dias com 3 ofertas; nunca deu ofertas; escolher o período |
| `numeros-a-carregar-*`, `numeros-erro-*`, `numeros-offline-*` | Skeleton com rótulos; erro na faixa; sem ligação |
| `numeros-suspenso-*` | Escritório suspenso pela administração |
| `ficha-*`, `-completo-*` | Ficha com o bloco "Bloquear cliente" no fim |
| `ficha-bloquear-*`, `ficha-a-bloquear-*`, `ficha-erro-bloquear-*` | Confirmação; "A bloquear…"; erro no diálogo |
| `ficha-bloqueado-*`, `ficha-bloqueado-depois-*`, `ficha-offline-*` | Bloqueado com realce; aberta depois por um colega; sem ligação |
| `admin-plataforma-*` | Entrada "Pedidos públicos" na Plataforma |
| `admin-pp-*`, `-completo-*`, `admin-pp-fusivel-*` | Normal com o escritório assinalado; fusível disparado |
| `admin-pp-suspender-*`, `-a-suspender-*`, `-erro-suspender-*`, `-suspenso-*`, `-reativar-*` | Suspender e reativar |
| `admin-pp-vazio-*`, `-a-carregar-*`, `-erro-*`, `-offline-*`, `admin-sem-permissao-*` | Vazio; skeleton; erro por secção; sem ligação; sem permissão |
| `sino-mediador-*`, `sino-cliente-*`, `sino-admin-*` | Avisos novos (tabela do ecrã 22) |

## Não renderizado (006c)

Ver o fim do `03-design-006c.md` ("Renders").
