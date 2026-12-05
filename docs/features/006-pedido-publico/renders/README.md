# Renders da 006a: pedido público (gate 2, 1.ª volta)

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
