# 03 Design: 004a Revisão do mediador, ficha com leitura automática (sem IA) e exportação PDF e Excel

> **Gate 2, 1.ª volta.** Renders em `renders/` (índice e comando em `renders/README.md`). Fonte do âmbito: `02-spec.md` (gate 1, 30/11), incluindo a verificação no envio do cliente (2.6 a 2.15), revista pelo Henrique durante este trabalho: **bloqueia quando o defeito é certo, avisa quando há dúvida**.
> Classificação: **extensão com componentes novos**. A identidade da 001 a 003 fica igual (papel e tinta, separador de pasta, réguas, carimbos só para partilha, trilho e faixa de etapas, colofão, regra "Hierarquia e separação"). A revisão nasce dentro do pedido do mediador da 003; a ficha e a revisão final são páginas novas. **Nenhuma cor, fonte ou dependência nova.** Um token proposto (`AppSize.recorte`) e dois usos novos de cores existentes, propostos abaixo para o `DESIGN.md`.

## Diagnóstico

- **Tarefa principal:** o mediador, no desktop, passa de "documentos recebidos" a "ficha exportada" sem copiar à mão: decide cada item, confere cada valor que a app leu contra o documento, completa o resto e exporta um PDF para ler ao lado do portal da seguradora. O cliente, no telemóvel, percebe logo ao carregar se o ficheiro serve.
- **O que falharia com o default:** um formulário de `TextField` com `InputDecoration` cinzenta e chips coloridos de "IA" por campo; tabs "Documentos | Ficha | Exportar" que separam o valor da sua fonte; um visualizador de PDF num diálogo modal que tapa o campo que se está a conferir; "Confirmar tudo" num `FloatingActionButton`; `SnackBar` "Exportado!" que desaparece; badges verde/vermelho como único sinal de estado; um spinner por documento a ler. Tudo isto incentiva o "confirmar sem ver" (automation bias), que é o risco central desta feature.

## Direção

- **Escolhida: "A mesa de conferência".** O pedido continua a ser a lista com réguas da 003 e ganha, por item, a decisão (Aceitar / Pedir de novo) e, por ficheiro, uma linha de leitura ("A ler…", "Lido · 9 campos"). A ficha é um **livro de registo**: uma linha com régua por campo, com estado (ícone 24 + palavra), rótulo, valor num campo e, por baixo, **de onde veio**. O que a app leu e ninguém conferiu tem fundo `realce` (é a única coisa amarela da ficha); ao confirmar, o fundo desvanece. No desktop, à direita da ficha, há uma **margem de 440** que é a mesa: mostra "o que falta" e a exportação, e quando se carrega em "Ver" mostra o documento, com o recorte ampliado do valor e a página inteira com o resto velado. A verificação final é uma página própria em que **cada valor lido está ao lado do seu recorte**, e só ela abre a exportação.
- **Porquê:** a origem e o documento ficam a um olhar de cada valor (contra o automation bias, pedido do Henrique), o mediador vê o tamanho do trabalho antes de começar, e a mesma linguagem da 003 (réguas, estado com ícone + palavra, margem lateral com a ação principal) diz que é a mesma app. Nada de cor nova: lido = `realce`, conflito e dúvida = ocre de aviso, bloqueio = lacre de erro.
- **Descartadas:**
  1. *Separadores "Documentos | Ficha | Exportar" com formulário por defeito* (a mais previsível): separa cada valor do documento de onde veio, esconde o que falta noutro separador e transforma a conferência numa troca constante de vista.
  2. *Ecrã dividido 50/50 sempre aberto, documento à esquerda a mandar e campos a seguir o documento página a página:* bom para um documento, mau para uma ficha que junta 3 a 5 documentos e campos escritos à mão; no telemóvel não tem tradução.

## Fixtures (renders)

- **F1, Automóvel** (a da 003): Maria do Carmo Figueiredo, Ribeira Seguros, Ana Martins. Recebido a 29 nov 2026, 11:05: "CC frente.jpg" e "CC verso.jpg" (fotos, lidas por OCR), "carta_conducao_maria_do_carmo_figueiredo_2019_digitalizada.pdf" (sem leitura automática), "Certificado de matrícula AA-12-BC.pdf" (PDF com texto), 4 fotografias (uma enviada com "Enviar assim": desfocada), Morada e Coberturas pretendidas (dados). Leitura: 10 campos lidos, um **conflito** (data de nascimento 14/03/1958 na faixa de baixo do verso, 14/08/1958 na frente) e um **candidato inválido** (NIF lido 213 456 780; no recorte lê-se 213456789).
- **F2, Multirriscos Habitação**: Rui Teixeira Lopes, condições particulares "Condicoes_Particulares_MRH_Fidelidade_2025.pdf" (Fidelidade, NIPC 500 918 880): apólice MR 63 004 812 77, 01/03/2025 a 28/02/2026, prémio lido 312,40 € de «Prémio Comercial» (o certo é «Prémio Total» 348,20 €), 4 coberturas reconhecidas e «Fenómenos Sísmicos Plus» por associar, «Valor dos Bens Móveis» 25 000,00 € sem campo. Variante não reconhecida: "Apolice_Atlantida_2025.pdf".
- Imagens dos documentos: desenhos fictícios (cores do próprio documento, não da app); só a caixa do campo e o véu por cima delas são da app.

## Navegação e endereços

- Pedido (existente, 003): `/clientes/:id/pedidos/:rid`. Ganha a revisão; a leitura começa ao abri-lo (4.1).
- Ficha (nova): `/clientes/:id/pedidos/:rid/ficha`. Regresso "Automóvel · Maria do Carmo Figueiredo".
- Revisão final (nova): `…/ficha/revisao-final`. Regresso "Ficha de Automóvel".
- Documento ao lado (telemóvel): `…/ficha/documento/:ficheiro?campo=nif` (ecrã seguinte, regresso "Ficha"). No tablet é folha lateral; no desktop é a margem.
- Regras de leitura (nova, decisão D9): `/regras-de-leitura`, ligada a partir de "Ver regras" na ficha e do fim de Clientes.
- Cliente: o pedido da 003, sem endereço novo.

## Ecrãs

### 1. Pedido do mediador: revisão dos documentos [evolução do ecrã 3 da 003]

- **Hierarquia:** 1.º quantos itens faltam rever e o item atual com a sua decisão; 2.º o estado da leitura por ficheiro e a marca "Enviado com aviso"; 3.º mensagem, notas, etapas.
- **Composição** (coluna 640; em largo, margem lateral de 352 da 003):
  - Cabeça como na 003 (título, "Para {cliente}", criado por, etiqueta, trilho + `registo`). Na etapa 3/4 acrescenta "Exportado em {data} · PDF e Excel" em `registo`.
  - Avisos a `s32` (pedido de novo feito, passou a em análise, mudança de etapa por outro mediador, enviado às seguradoras).
  - `MessageNote` "A sua mensagem".
  - **Secção "Revisão dos documentos"** + `registo` "4 documentos (9 ficheiros) · 2 dados". Frase `corpoForte` "Faltam 4 de 6 itens por rever." com `TextAction` "Aceitar os 4 por rever" (`done_all`) na mesma linha. Apoio: o que a app lê ("…Nada é enviado a outros serviços. Os outros documentos leem-se à mão.") e "Aceitar um documento não confirma os campos lidos dele…". Folha de trabalho com os grupos Documentos e Dados.
  - **Item (`ReviewItem`, evolução do `ResponseItem`):** ícone 24 de revisão (`circle_outlined` "Por rever", `check_circle` "Aceite", `replay` "Pedido de novo"), nome `corpoForte`, linha "Documento · Por rever · 2 ficheiros". Por baixo, na ordem: marca "Enviado com aviso" (se houver), caixa de ficheiros, e as decisões: dois `SecondaryButton` iguais "Aceitar" (`check`) e "Pedir de novo" (`replay`). Aceite: "Voltar a rever" (`undo`). Dados: o texto + `registo` "Vai para a ficha: Morada" (3.5).
  - **Linha de leitura por ficheiro** (dentro do `FileRow`, por baixo dos metadados, `corpoPequeno` com ícone 18): "A ler…" (`document_scanner`), "Lido · 9 campos" (`tinta`), "Lido · 0 campos", "Não foi possível ler este documento. Preencha a ficha à mão." (`image_not_supported`), "Foto ilegível: não se leu a faixa de letras e números do verso." (`erro`), "Documento de saúde: não é lido pela app." (`health_and_safety`), "À espera de ser lido". "Ler de novo" é `TextAction` no fim desta linha (não nas ações do ficheiro, que ficam "Abrir" e "Descarregar"). Documentos sem leitura automática não têm linha.
  - **Marca "Enviado com aviso"** (2.12): `warning_amber` a `estadoPendente` + `corpoPequeno` "**Enviado com aviso:** a foto pode estar desfocada (Traseira.jpg)." e `registo` "Foi enviada com «Enviar assim» a {data, hora}." Sem género. Só existe para avisos de dúvida (os bloqueios não chegam ao mediador).
  - **Pedir de novo** (1.3): o item abre no sítio um `LabeledField` "Motivo para o cliente" (área de `campoMensagem`), apoio "O cliente vê este texto no pedido. Não escreva dados de saúde.", `SecondaryButton` "Guardar motivo" + "Cancelar". Vazio: "Escreva o motivo para o cliente." Foto ilegível (4.20): o campo já vem com "Não conseguimos ler a foto do verso do Cartão de Cidadão. Pode tirar outra, de frente para o cartão, com boa luz e sem reflexos?" e a nota "Motivo sugerido pela app a partir da leitura; pode alterá-lo."
  - Guardado, o item fica "Pedir de novo · por enviar ao cliente" com o motivo numa nota com barra `cartolina` (é a voz do mediador; dentro da folha de trabalho, fundo `papel`) e "Editar" / "Não pedir". A ação principal passa a **"Pedir de novo ao cliente (n)"**, com confirmação (uma notificação para n itens, 2.1). Depois: "Pedido de novo · à espera do cliente", com o motivo e a data.
  - **Margem (largo)**: bloco "Revisão" ("2 de 6" em serifa + "itens aceites" + `ItemProgress`, "Por rever" com até 3 itens, ação principal e razão), bloco "Ficha" ("3 de 12 campos obrigatórios confirmados", `registo` "A ler 1 documento… · 9 pontos por resolver", "Abrir a ficha") e, na etapa 3, bloco "Etapa" ("Marcar como enviado às seguradoras").
  - **Ação principal por estado:** etapa 2 com itens por rever, "Passar a em análise" desativado ("Faltam 4 itens por rever."); com motivos por enviar, "Pedir de novo ao cliente (1)"; tudo aceite, "Passar a em análise" (nota "O cliente recebe uma notificação: «O seu pedido de Automóvel está em análise»."). Etapa 3: "Abrir a ficha" passa a principal e "Marcar como enviado às seguradoras" fica desativado ("Exporte a ficha primeiro."); depois de exportar, "Marcar como enviado às seguradoras" é a principal, com confirmação. Etapa 4: sem ação principal; "Abrir a ficha (só leitura)".
  - Secção "Ficha" (compacto e médio, onde não há margem) e "Etapas" (`StageStrip` com 3 e 4 feitas quando for o caso).
- **Tamanhos:** compacto empilha, os dois botões de decisão ficam lado a lado (cada um metade), a barra fixa leva "2 de 6 aceites" + `ItemProgress` 200 + a ação principal 56. Médio: coluna 640, barra fixa com resumo à esquerda. Largo: coluna 640 + margem 352 fixa.

### 2. Ficha por blocos [nova]

- **Hierarquia:** 1.º o valor e o seu estado em cada linha; 2.º a origem (de onde veio, e "Ver"); 3.º o que falta e a exportação, sempre à vista (margem ou barra).
- **Composição:**
  - Cabeça: "Ficha de Automóvel", cliente em `corpo` `tintaMedia`, "3 documentos lidos" + `registo` "Lidos a {data, hora}", trilho da etapa.
  - Aviso a ler (4.1): "A ler 2 documentos no seu navegador." + "Pode ir preenchendo: o que escrever não é substituído. Os valores lidos entram «A confirmar»." Sem spinner; os campos ainda sem valor dizem em `registo` "A ler o verso do Cartão de Cidadão…".
  - **Uma secção por bloco** (Tomador, Seguro, {tipo}), título `subtitulo` + `registo` "0 de 4 obrigatórios", `TextAction` "Confirmar todos (n)" à direita do título, só quando há campos "Escrito pelo cliente" por confirmar (3.3).
  - **Linha de campo (`FieldRow`):** grelha `icone` 24 | rótulo (`colunaEstado` 152, `rotulo` `tintaMedia` + `registo` "obrigatório") | valor. O valor é sempre um campo (`folha`, contorno `reguaForte` 1.5, altura `campo` 52) porque se edita no sítio (3.2); só na etapa 4 passa a texto. Por baixo, a `s4`, a **linha de origem** em `corpoPequeno` `tintaMedia`, com o estado a 600 `tinta`:
    - Lido, por confirmar: fundo do campo `realce`, ícone `pending`, "**A confirmar** · Lido de Cartão de Cidadão (verso) · Ver". Os campos lidos **não** têm "Confirmar" na ficha: confirmam-se na revisão final (3.3, 4.19). Sem validação possível (SS, utente): "· sem validação automática".
    - Escrito pelo cliente: ícone `pending`, "**A confirmar** · Escrito pelo cliente · Confirmar" (`TextAction` com `check`).
    - Confirmado: ícone `check_circle` `tinta`, "Confirmado · Editado pelo mediador" (ou "Lido de …", "Escrito pelo cliente", "Escolhido pelo mediador", "Do pedido"). Guardar: `registo` "A guardar…" → "✓ Guardado às 15:24"; offline "Por guardar" (`cloud_off`); falha "Não guardado: a ligação falhou. O que escreveu continua no campo." + "Tentar novamente", campo com contorno `erro`.
    - Em falta (obrigatório vazio): `circle_outlined`, "**Em falta**". Opcional vazio: nada por baixo.
    - **Candidato inválido** (4.3): campo vazio; por baixo, `error_outline` + "Valor lido: 213 456 780 (inválido). O NIF não é válido." e "Lido de Cartão de Cidadão (verso). O campo fica vazio até escrever o valor certo. · Ver".
    - **Em conflito** (3.8): ícone `call_split` a `estadoPendente`; no lugar do campo, uma caixa `folha` com contorno `estadoPendente` 1.5: "**Em conflito:** os documentos não dizem o mesmo. Escolha o valor certo." e uma opção (rádio 18) por valor com a sua origem e "Ver", mais "Escrever outro valor". Escolher confirma ("Escolhido pelo mediador").
  - **Margem de 440 (largo)**, `folha` com régua e raio `superficie`, fixa a `s24` do topo, altura da janela menos 3 × `s48` (a exportação nunca sai da janela):
    - *O que falta* (3.7): `rotulo` "Estado da ficha", "3 de 12" em serifa `titulo` + "campos obrigatórios confirmados" + `ItemProgress` de 12; "O que falta" + `registo` "15" e uma linha com régua por ponto, cada uma `TextAction` que leva ao campo e lhe dá foco: "10 campos lidos por confirmar · revisão final", "Data de nascimento · em conflito", "NIF · valor lido inválido", "Data de início pretendida · em falta", "Morada · a confirmar"…; "Documentos lidos" com cada ficheiro e "Lido · n campos" / "A ler…". Tudo certo: "Ficha completa".
    - *Documento* (3.4, ao carregar em "Ver"): uma linha "O que falta: 15 · Mostrar" no topo; nome do ficheiro + `registo` "Cartão de Cidadão (verso) · foto" + "Fechar"; `rotulo` do campo + `registo` do valor lido; o **recorte** (altura `AppSize.recorte` 96, valor contornado a `tinta` 2); "Documento inteiro" com a página reduzida à largura da margem e o resto velado (`veu`) à volta da caixa; "Página 1 de 1" + "Abrir o ficheiro". O campo de onde se veio fica com foco.
    - *Pé:* sempre visível. Com lidos por confirmar: `PrimaryButton` "Rever os 10 campos lidos" + "Exportar PDF" e "Exportar Excel" desativados + "Confirme os 10 campos lidos para poder exportar." (5.2). Sem lidos por confirmar: "Exportar PDF" (principal, `picture_as_pdf`) e "Exportar Excel" (secundário, `table_chart`), lado a lado.
  - **Seguro sem condições particulares:** grupo "Apólice atual" com a frase "Sem condições particulares neste pedido. Preencha à mão, se houver apólice atual." e os campos vazios; "Coberturas": "Nenhuma cobertura lida." + "Acrescentar cobertura".
- **Compacto e médio:** sem margem. Barra fixa: "3 de 12 obrigatórios confirmados" + `TextAction` "O que falta (15)" (abre folha inferior / diálogo de leitura 640 com a lista) e a ação principal ("Rever os 10 campos lidos", depois "Exportar PDF" / "Exportar Excel"). "Ver": no telemóvel, **ecrã seguinte** "Cartão de Cidadão (verso)" com o recorte, a página inteira e "Voltar à ficha"; no tablet, **folha lateral 440** com o mesmo conteúdo da margem. Em compacto o rótulo e "obrigatório" ficam numa linha por cima do campo.

### 3. Condições particulares [dentro da ficha, bloco Seguro]

- **Hierarquia:** 1.º se a seguradora foi reconhecida; 2.º os valores e as coberturas, com o rótulo que foi lido; 3.º o que se pode ensinar.
- **Grupo "Apólice atual"** + `registo` com o nome do ficheiro. Nota de apoio: reconhecida (`check`) "**Seguradora reconhecida: Fidelidade**, pelo NIPC 500 918 880 no documento. Foram usadas 2 regras deste escritório para a Fidelidade em Multirriscos Habitação. Ver regras"; não reconhecida (`help_outline`) "**Seguradora não reconhecida.** A app leu só com o dicionário comum de rótulos. Para guardar regras, escolha a seguradora no campo «Seguradora»." (D5). Os campos (seguradora, n.º, início, fim, prémio) são `FieldRow` com a origem a dizer o rótulo: "Lido de Condições particulares, p. 1, como «Prémio Comercial»".
- **Ensinar (4.15):** depois de o mediador corrigir um valor, se o valor novo existir no documento, aparece por baixo uma caixa `folha` com régua: `document_scanner` + "Encontrado nas condições particulares como «Prémio Total» (p. 1). A app tinha lido «Prémio Comercial»." + `TextAction` "Guardar para esta seguradora" (`save`). Guardada: `rule` + "**Regra guardada:** na Fidelidade, em Multirriscos Habitação, «Prémio Total» é Prémio." + "Apagar regra". Se o valor não estiver no documento, não aparece nada (não se inventa rótulo).
- **Grupo "Coberturas"** + `registo` "5 lidas · 1 por associar": tabela com réguas, colunas Cobertura | Capital (`colunaEstado` 152, à direita, números tabulares) | Franquia (`colunaNatureza` 120). Cada linha: estado 24, nome canónico `corpoForte`, "**A confirmar** · Lido como «Incêndio, Queda de Raio e Explosão» · p. 2". **Não reconhecida** (4.14): ícone `help_outline` ocre, "Não reconhecida" em `corpoForte` `tintaMedia`, "Lido como «Fenómenos Sísmicos Plus» · p. 2", e, à largura da linha, `SecondaryButton` "Associar" (`expand_more`, abre a lista canónica do tipo, com "Ignorar esta linha" no fim) + "Ignorar". Associada: "Confirmado · Associado pelo mediador a «Fenómenos Sísmicos Plus» · p. 2" + "Guardar para esta seguradora". Compacto: capital e franquia descem para linhas "Capital 185 000,00 €" / "Franquia 150,00 €".
- **Grupo "Lido sem campo"** (D3): "Valores das condições particulares com um rótulo que a app não conhece. Só existem enquanto a ficha está aberta." e uma linha por par: «Valor dos Bens Móveis» + `registo` "25 000,00 € · p. 1" + "Associar a um campo" / "Ignorar". Associado: o campo fica "Associado pelo mediador a «Valor dos Bens Móveis»" com a caixa de ensinar.
- **Regras de leitura** (página simples, D9): título, "O que o escritório ensinou à app sobre as condições particulares de cada seguradora.", duas notas (não guarda valores nem dados de clientes; só este escritório as vê; apagar não muda fichas já preenchidas). Uma secção por seguradora (+ "3 regras"), um grupo por tipo de seguro, uma linha por regra: «Prémio Total» → **Prémio** + `registo` "Ana Martins · 30 nov 2026" + "Apagar". Apagar pede confirmação ("Apagar esta regra?" + o que deixa de acontecer). Vazio: "Ainda não há regras" + como se criam.

#### Listas canónicas provisórias de coberturas (13 = A, até haver CP reais)

- Automóvel: Responsabilidade civil; Danos próprios (choque, colisão e capotamento); Incêndio, raio e explosão; Furto ou roubo; Quebra isolada de vidros; Fenómenos da natureza; Atos de vandalismo; Ocupantes (acidentes pessoais); Proteção jurídica; Assistência em viagem; Veículo de substituição.
- Multirriscos Habitação: Incêndio, raio e explosão; Tempestades; Inundações; Danos por água; Fenómenos sísmicos; Furto ou roubo; Quebra de vidros e espelhos; Danos elétricos; Responsabilidade civil; Assistência ao lar; Proteção jurídica.
- Vida: Morte; Invalidez total e permanente; Invalidez absoluta e definitiva; Doenças graves; Incapacidade temporária; Desemprego involuntário.

### 4. Revisão final obrigatória [nova]

- **Hierarquia:** 1.º cada valor lido e o recorte de onde veio, lado a lado; 2.º quantos faltam e "Confirmar todos os lidos"; 3.º o NIF por escrever.
- **Composição** (moldura 1040 inteira): cabeça "Revisão final" + "Ficha de Automóvel · Maria do Carmo Figueiredo" + "2 documentos com campos lidos" + `registo`. Secção "Campos lidos dos documentos" + `registo` "3 de 10 confirmados", frase "Faltam 7 campos lidos e 1 em conflito.", apoio ("Compare cada valor com o recorte…"; "A exportação … só fica disponível com todos os campos lidos confirmados."). Folha de trabalho com um **grupo por documento** (rótulo + `registo` "CC verso.jpg, CC frente.jpg · foto").
  - **Linha:** estado 24 | rótulo `rotulo`, **valor em `corpoForte` com fundo `realce`** (o destaque pedido em 4.19), "A confirmar · Faixa de baixo do verso; dígitos de controlo certos" | recorte de `larguraFormulario` 400 × `recorte` 96 | `colunaAcao` 160: `SecondaryButton` "Confirmar" + `TextAction` "Corrigir" (edita no sítio; guardado = "Editado pelo mediador"). Confirmado: o realce desvanece, "Confirmado às 15:33", fica "Corrigir". Sem validação: `warning_amber` "Sem validação automática: confira dígito a dígito."
  - **Conflito:** as opções com rádio e, na coluna do recorte, os dois recortes empilhados (verso e frente); "Não entra em «Confirmar todos»." no lugar das ações.
  - **Grupo "Para completar à mão"**: o NIF com o campo vazio, o candidato inválido e o recorte ao lado: "Escreva o NIF que vê no recorte. Não impede a exportação; sai «Em falta»."
  - **Barra fixa (todos os tamanhos):** "3 de 10 confirmados" + `ItemProgress`; `PrimaryButton` "Confirmar todos os lidos (7)" (`done_all`) + "Fica de fora 1 campo em conflito." Confirmação: "Confirmar 7 campos lidos?" com a lista rótulo → valor e "Confirma que comparou cada valor com o documento. Pode corrigir depois na ficha." Concluída: aviso de sucesso "Os 10 campos lidos estão confirmados." e a barra passa a "Exportar PDF" / "Exportar Excel".
- **Médio:** recorte com `colunaData` 248, ações por baixo do valor. **Compacto:** recorte à largura por baixo do valor, ações a seguir.

### 5. Exportação [ficha, margem ou barra] e os ficheiros

- **Bloqueada** (5.2): ver Ficha. **Com pontos por resolver** (5.3a): diálogo "A ficha tem 1 ponto por resolver. Exportar mesmo assim?" + lista ("Data de início pretendida · Obrigatório · em falta") + "No PDF, este campo sai marcado «Em falta»." Botões iguais: "Exportar mesmo assim" / "Resolver primeiro". **A gerar:** spinner dentro do botão "A gerar PDF…", Excel desativado. **Feito:** aviso de sucesso na margem "Exportado a 30 nov 2026, 15:42." + "automovel-2026-11-30.pdf foi descarregado. No pedido, já pode marcar como enviado às seguradoras." + "Voltar ao pedido"; no pedido, "Exportado em …" na cabeça (5.6). **Erro:** "Não foi possível gerar o PDF." + "Nada foi descarregado nem registado. Tente de novo."
- **O PDF (A4, 1 a 2 páginas):** papel branco, sem cor. Cabeçalho: título serif 16 pt "Ficha de Automóvel", `corpoPequeno` "Ribeira Seguros · Ana Martins · exportada a {data, hora}", à direita em mono o nome do ficheiro e "Página 1 de 2"; régua de 2 a tinta. Logo a seguir, se houver, a caixa "**1 ponto por resolver.** Data de início pretendida: em falta. Exportado mesmo assim por Ana Martins." Um bloco por secção (título serif 12 pt + "6 de 6 obrigatórios confirmados" em mono, régua de 1): linhas de duas colunas, rótulo 8,5 pt a 600 `tintaMedia` | **valor a 10,5 pt** (o maior texto da página depois dos títulos, para ler ao lado do portal) e a origem a 7 pt por baixo ("Lido de Cartão de Cidadão (verso) · confirmado"). Em falta: etiqueta "EM FALTA" com contorno; em conflito: "EM CONFLITO". Grupos vazios numa linha ("Não preenchida: sem condições particulares neste pedido."). "Documentos recebidos": Item | Ficheiros | Recebido | Revisão (nomes longos quebram em qualquer carácter). Rodapé: wordmark + "Ficha gerada no navegador do mediador; não fica guardada." Fontes do projeto embebidas (texto selecionável, ç ã € º). Valores como se escrevem nos portais: NIF sem espaços, datas dd/mm/aaaa, euros "185 000,00 €".
- **O Excel:** folha "Ficha" (Bloco, Campo, Valor, Origem, Estado; cabeçalho fixo e filtro), folha "Documentos" (Item, Natureza, Ficheiros, Recebido, Revisão, Leitura) e, proposta, folha "Coberturas" (D4). Tipos e defesas de 5.4 e 5.5 anotados no render.

### 6. Cliente: item pedido de novo [ecrã de responder da 003, etapa 2]

- Cabeça com trilho "Etapa 2 de 4: Documentos enviados" (decisão 2). Aviso "O escritório Ribeira Seguros pediu de novo 2 itens." + "Os outros itens já foram enviados e ficam como estão. Quando tiver os novos, carregue em «Enviar ao escritório»." Mensagem original.
- Secção **"Pedido de novo"** + "Faltam os 2 itens." numa folha de trabalho. Cada item: "Documento · Por enviar de novo"; nota "Motivo de Ana Martins" + data (barra `cartolina`, fundo `papel` dentro da folha); `registo` "Enviado antes: CC verso.jpg, 29 nov 2026 · é substituído quando enviar o novo."; controlos de envio da 003 (com a verificação do ponto 7).
- Secção **"Já enviado"** (no papel, só leitura): os outros 4 itens "Enviado".
- Barra / margem: "0 de 2 enviados de novo" + "Enviar ao escritório" com razão. Notificação: "Ribeira Seguros pediu de novo 2 itens" (sem o motivo).

### 7. Cliente: verificação no envio [responder da 003, etapa 1 e itens reabertos]

- **Onde:** na própria linha do ficheiro (`FileRow` da 003), por baixo do nome; nunca num diálogo e nunca a bloquear o resto do ecrã.
- **A verificar:** `registo` "A verificar se se lê bem…" + "Cancelar". Os outros itens continuam a responder e a carregar.
- **Tudo bem:** igual a "Carregado" da 003, com o lado do CC reconhecido no metadado ("JPG · 1,0 MB · verso"). Sem visto extra, sem cor, sem mensagem.
- **Bloqueado (defeito certo):** o ficheiro **não é carregado** (metadado "· não carregado"), o item não conta como respondido e "Enviar ao escritório" fica desativado com o motivo ("O Cartão de Cidadão precisa de outro ficheiro." / "Falta o verso do Cartão de Cidadão."). Por baixo do ficheiro: ícone do motivo + frase a 600 `erro`, explicação em `corpoPequeno` `tintaMedia` (o que fazer, sem culpa), `SecondaryButton` "Carregar outro" (abre a escolha do sistema: câmara ou ficheiros), e "Remover" na linha. **Não há "Enviar mesmo assim".** Nos motivos que dependem do documento (validade, frente/verso, outro documento), por baixo de uma régua, a saída discreta: "Acha que está correto? Fale com a sua mediadora, Ana Martins." + `TextAction` telefone e email (D6). Nos defeitos do ficheiro (corrompido, protegido, em branco, resolução) não há saída: não há nada a discutir com o mediador.
  - Falta um lado do CC: o lado que chegou bem **fica carregado**; o bloqueio é do item, por baixo da caixa: "Falta o verso do Cartão de Cidadão." + "A frente está boa. Falta o outro lado, o que tem as linhas de letras e números em baixo." + "Carregar o verso".
- **Dúvida:** metadado "· à espera da sua escolha"; ícone ocre + frase a 600 `tinta`, "Quer carregar uma foto melhor? Se a matrícula se lê bem, pode enviar assim."; `SecondaryButton` "Carregar outra" + `TextAction` "Enviar assim". O ficheiro só é carregado com "Enviar assim" (D8); a marca segue para o mediador.
- **Informativo:** "PDF digitalizado: confirme que se lê bem." (`info_outline`), ficheiro carregado normalmente.
- **Formatos do CC:** uma foto com os dois lados ("frente e verso"), duas fotos ("frente" / "verso"), PDF ("frente e verso"), Word .docx ("Convertido de Word: 2 imagens" e, por baixo, "Imagem 1 · frente · 980 KB", "Imagem 2 · verso · 1,0 MB"); .doc antigo recusado ("Os ficheiros .doc antigos não se abrem aqui." + "Guarde como PDF ou .docx e volte a carregar."); .docx sem imagens recusado. Nota dos limites passa a "PDF, JPG, PNG, HEIC ou Word (.docx), até 5 ficheiros por item. Do Word, a app usa as imagens do documento." e a nova nota "Ao carregar, a app verifica no seu aparelho se o documento se lê bem e se é o pedido. Nada sai do aparelho para isso."
- Copy das mensagens: ver "Copy final". A spec diz "A foto está desfocada"; o desenho usa "A foto **parece** desfocada" nas dúvidas (é uma dúvida, não um facto) e a forma afirmativa só nos bloqueios.

### 8. Estados transversais e mudança de etapa

- **A carregar:** skeleton com a forma (pedido: título, cabeça, itens com quadrado 24 e bloco de controlo, margem; ficha: linhas com ícone, rótulo e campo; margem com número e lista). Colofão só com o wordmark.
- **A ler:** nunca bloqueia; texto "A ler…" por ficheiro, aviso na ficha, campos "A ler {documento}…"; os valores entram com `Entering` e realce.
- **Erro:** "Não foi possível abrir {este pedido | a ficha}. … Tente de novo." (aviso de erro com "Tentar de novo"); por campo, "Não guardado"; exportação, ver ponto 5.
- **Offline:** `OfflineBar` "Sem ligação à internet. Pode continuar a escrever: guarda-se quando a ligação voltar. Confirmar, exportar e mudar de etapa ficam disponíveis quando a ligação voltar." (ficha) / "…aceitar, pedir de novo e mudar de etapa…" (pedido). Campos "Por guardar"; Aceitar, Pedir de novo, Confirmar, Exportar e Abrir desativados com a razão.
- **Sem acesso** (concessão retirada, 3.9): "Sem acesso" + "Esta ficha não existe ou o cliente não partilha dados com este escritório. O que não estava guardado não fica." + "Voltar a Clientes". Sem revelar o motivo.
- **Mudança de etapa:** 2→3 sem confirmação (é reversível em efeito: a revisão continua aberta), aviso "O pedido passou a «Em análise» a {data, hora}." + "O cliente foi avisado…". 3→4 com confirmação ("Marcar como enviado às seguradoras?" … "A etapa não volta atrás."). Conflito 6.6: aviso informativo "O pedido já mudou de estado." + "Outro mediador do escritório passou-o a «Em análise» às 15:21. A vista foi atualizada e nada do que fez se perdeu." Etapa 4: tudo em leitura, exportar continua.

## Componentes novos e alterados (para o flutter-dev)

| Widget | Onde | Notas |
| --- | --- | --- |
| `ReviewItem` (evolui `ResponseItem`) | `lib/features/mediator/presentation/` | Modo mediador com decisão: ícone de revisão, linha "natureza · estado", marca de aviso, ficheiros, `ReviewActions` (dois `SecondaryButton`), motivo. `Semantics`: "Carta de condução, documento, aceite, 1 ficheiro". |
| `FileRow` (alterado) | `lib/features/requests/presentation/` | Nova linha opcional `readingStatus` (texto + ícone 18 + "Ler de novo"); nova zona `verification` (a verificar, bloqueado, dúvida, informativo) com ações dentro. |
| `SendWarningMark` | idem | "Enviado com aviso: …" (`warning_amber` `estadoPendente`). |
| `ReasonNote` | `lib/core/widgets/` | Variante da `MessageNote` para o motivo do pedido de novo (fundo `papel` dentro de `WorkSheet`). |
| `FieldRow` | `lib/features/form_sheet/presentation/` | Estados: vazio, em falta, lido, cliente, confirmado, conflito, inválido, leitura; linha de origem; estado de gravação; slot `teach` para a caixa de ensinar. Campo com fundo `realce` quando lido por confirmar. |
| `ConflictChooser` | idem | Caixa com contorno `estadoPendente` e opções com origem; "Escrever outro valor". |
| `CoverageTable` | idem | Linhas canónicas, "Não reconhecida" com "Associar" (lista) e "Ignorar". |
| `TeachRule` | idem | "Encontrado … como «X»" + "Guardar para esta seguradora"; "Regra guardada" + "Apagar regra". |
| `SheetMargin` | idem | Margem de 440 do largo: modo "o que falta" e modo "documento", pé de exportação fixo. Em médio/compacto, `PageFrame.bottom` com resumo + "O que falta (n)". |
| `DocumentCrop` / `DocumentPage` | `lib/core/widgets/` | Recorte (altura `recorte` 96, contorno `tinta` `AppStroke.foco` 2 à volta da caixa) e página reduzida com `veu` à volta da caixa. Redesenhados a partir da caixa guardada (4.22); nada se grava. |
| `FinalReviewRow` | `lib/features/form_sheet/presentation/` | Valor + recorte + ações; empilha por `textoMinimo`. |
| `ItemProgress` | existente | Também para campos obrigatórios (12 segmentos) e confirmados (10). |
| `InlineNotice`, `ConfirmSheet`, `OfflineBar`, `StageStrip`, `StageTrack` | existentes | Sem mudanças. |

## Tokens

- **Nenhuma cor, fonte, raio, espaço ou duração nova.**
- **Proposto (para o `DESIGN.md`):** `AppSize.recorte` = 96 (altura do recorte do documento na revisão final e na margem; dois alvos de 48).
- **Usados:** `AppColors` papel, folha, cartolina, realce, tinta, tintaMedia, tintaTenue, regua, reguaForte, estadoPendente, erro, veu, esqueleto; `AppSize` colunaEstado (rótulo do campo; capital), colunaNatureza (franquia), colunaData (recorte em médio), colunaAcao, larguraFormulario (recorte em largo), larguraLeitura, folhaLateral (margem e folha do documento), campo, campoMensagem, icone, iconePequeno, alvoMinimo, alvoPrincipal, colunaEtapa, linhaTabela; `AppStroke` fino, controlo, foco, etapa, seccao; `AppRadius` carimbo, controlo, superficie; `AppSpace` s4 a s72.
- **Propostas de uso para o `DESIGN.md` (não são tokens novos):**
  1. `realce` passa a marcar também **"valor lido pela app e ainda não conferido"** (fundo do campo e do valor na revisão final); desvanece em `AppMotion.realce` ao confirmar. Contraste tinta/realce 13.5.
  2. `estadoPendente` (ocre) passa a marcar **conflito entre documentos** e **dúvida na verificação** ("Enviado com aviso"), sempre com ícone e palavra. Continua a ser "aviso".
  3. O véu `veu` usa-se também por cima de uma imagem de documento, à volta da caixa do campo.
  4. Regra: **a app nunca escreve "confirmado" por si**: um valor lido entra sempre "A confirmar", e "Confirmar todos" mostra a lista antes de confirmar.

## Responsividade por ecrã

| Ecrã | Compacto (< 640) | Médio (640 a 1100) | Largo (> 1100) | Folhas e diálogos | Teclado e foco |
| --- | --- | --- | --- | --- | --- |
| Pedido (revisão) | Empilhado; Aceitar e Pedir de novo lado a lado; barra fixa com resumo + ação 56 | Coluna 640; barra fixa | Coluna 640 + margem 352 fixa | Pedir de novo ao cliente, Aceitar n, Marcar enviado: folha inferior / diálogo 480 | Ordem: cabeça, avisos, cada item (Abrir, Descarregar, Ler de novo, Aceitar, Pedir de novo), Etapas, ação. "Por rever" leva o foco ao item |
| Ficha | Rótulo por cima do campo; barra fixa com "O que falta (n)"; "Ver" abre ecrã seguinte | Coluna 640; barra fixa; "Ver" abre folha lateral 440 | Ficha 552 + margem 440 (48 entre) | O que falta: folha inferior alta / diálogo 640; confirmar bloco e exportar com pontos: folha / diálogo 480 | Tab percorre os campos pela ordem; Enter não sai do campo; "O que falta" leva o foco ao campo; Esc fecha o documento e devolve o foco a "Ver" |
| Revisão final | Recorte à largura por baixo do valor; ações a seguir | Recorte 248; ações por baixo | Valor + recorte 400 + ações 160 | Confirmar todos: folha / diálogo 480 | Confirmar de cada linha pela ordem; o rádio do conflito com setas |
| Regras | Linha empilhada (quem por baixo) | Coluna 640 | Moldura | Apagar: folha / diálogo 480 | Apagar por regra, pela ordem |
| Cliente (reaberto, verificação) | Como na 003; "Carregar outro" à largura | Como na 003 | Como na 003 (margem com o progresso) | n/a | A mensagem de bloqueio é `role=alert`; dúvida `role=status`; foco fica no ficheiro |

Escala 1.3: a linha de origem quebra antes de "Ver"; a margem rola por dentro e o pé de exportação nunca sai; a tabela de coberturas passa ao formato empilhado por `textoMinimo`.

## Matriz de estados

Ação principal entre parênteses.

| Ecrã | Populado | Vazio | A carregar | Erro | Offline | Desativado | Sem permissão |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Pedido (revisão) | Itens por rever, aceites, com aviso, pedido de novo (Passar a em análise / Pedir de novo ao cliente (n) / Marcar como enviado) | Etapa 1: "Ainda sem respostas" (003) | Skeleton com a forma; "A ler…" por ficheiro | Abrir falhou (Tentar de novo); pedir de novo falhou: "Não foi possível pedir de novo. Nada mudou. Tente de novo."; conflito de etapa (aviso + recarrega); ligação expirada (003) | Faixa; decisões e etapa desativadas com razão | Passar a em análise até tudo aceite; Marcar enviado até exportar | "Sem acesso"; etapa 1 sem revisão (003) |
| Ficha | Lidos, cliente, confirmados, conflito, inválido (Rever os n campos lidos → Exportar PDF) | Sem valores: tudo "Em falta"/vazio; "Documentos lidos" com "Lido · 0 campos"; "Ficha completa" quando não falta nada | Skeleton; aviso "A ler n documentos" | Não abriu; "Não guardado" por campo; exportação falhou | Faixa; "Por guardar"; confirmar/exportar desativados | Exportar até não haver lidos por confirmar | "Sem acesso" |
| Condições particulares | Reconhecida, coberturas, por associar, lido sem campo, regras | Sem CP: "Sem condições particulares neste pedido." | Igual à ficha | Guardar regra falhou: "Não foi possível guardar a regra. A ficha não mudou. Tente de novo." | Guardar regra desativado | "Guardar para esta seguradora" só com seguradora conhecida | Regras de outro escritório: 0 linhas |
| Revisão final | Por confirmar, confirmados, conflito, NIF à mão (Confirmar todos os lidos) | Sem campos lidos: não se abre; "Rever" não aparece | Skeleton das linhas com bloco do recorte | Confirmar falhou: "Não foi possível confirmar. Nada mudou. Tente de novo." | Confirmar desativado; recortes de ficheiros já abertos continuam | Confirmar todos sem campos elegíveis | "Sem acesso" |
| Exportação | Pronta (Exportar PDF) | n/a | "A gerar PDF…" no botão | "Não foi possível gerar o PDF…"; servidor recusou o registo: "A ficha mudou entretanto. Reveja os campos lidos e exporte de novo." | Desativado | Bloqueada por lidos | n/a |
| Cliente (reaberto, verificação) | Pedido de novo com motivo; ficheiro verificado | n/a | "A verificar se se lê bem…" | Verificação falhou ou passou de 15 s: sem aviso, segue (2.14) | Verificação funciona (é local); envio como na 003 | Enviar ao escritório com bloqueio no item | Acesso retirado (003) |

## Motion

Tokens de `AppMotion`; com "reduzir movimento", tudo a 0 e corte seco. Nenhuma informação só no movimento.

| Elemento | Gatilho | Duração / curva |
| --- | --- | --- |
| Linha de leitura do ficheiro ("A ler…" → "Lido · n campos") | Leitura acaba | Cross-fade `rapido` / `mudar` |
| Valor lido a entrar num campo vazio | Leitura acaba | Texto entra `base` / `entrar`; fundo `realce` fica (não pisca) |
| Fundo `realce` do valor | Confirmar (campo, linha ou "todos") | Desvanece `realce` 1600 ms; ícone `pending` → `check_circle` em `base` / `mudar` |
| Estado do item (Por rever → Aceite / Pedido de novo) | Decisão confirmada pelo servidor | Ícone e linha em cross-fade `base` / `mudar`; segmento do `ItemProgress` `regua` → `tinta` em `base` |
| Campo do motivo | Pedir de novo / Cancelar | Abre `base` / `entrar` com ajuste de altura; fecha `base` / `sair` |
| Caixa de conflito → campo | Escolher um valor | Cross-fade `base` / `mudar` com ajuste de altura |
| Margem: o que falta ↔ documento | "Ver" / "Fechar" | Cross-fade `base` / `mudar` no conteúdo da margem; nada desliza |
| Folha lateral (tablet) e ecrã do documento (telemóvel) | "Ver" | Folha `lento` / `entrar`; ecrã: cross-fade `base` |
| Lista "Associar" | Abrir / fechar | Opacidade `rapido`; fecha `rapido` / `sair` |
| "Regra guardada" | Servidor confirma | Caixa troca em cross-fade `base`; "Apagar regra" retira com `ExitingList` |
| Linha da revisão final confirmada | Confirmar | Realce desvanece; ações trocam em `rapido` |
| Botões de exportação | Bloqueado → ativo; "A gerar PDF…" | `rapido` / `mudar` |
| Aviso (exportado, etapa, conflito) | Servidor confirma | `base` / `entrar`; foco no aviso |
| Etapa (trilho e faixa) | 2→3, 3→4 | Segmento a `tinta` em `base` / `mudar` |
| Verificação do cliente ("A verificar…" → resultado) | Verificação acaba | Bloco de mensagem `base` / `entrar` com ajuste de altura; nenhum abanão nem vermelho a piscar |
| Ir a um campo ("O que falta") | Toque | Scroll `lento` / `mudar` até ao campo, foco nele |
| Skeletons | A carregar | `pulsar` 1200, mínimo 0.55 |

## Copy final (resumo; o texto exato está nos renders)

- **Revisão:** "Revisão dos documentos", "Faltam {n} de {N} itens por rever.", "Aceitar os {n} por rever", "Aceitar", "Pedir de novo", "Voltar a rever", "Motivo para o cliente", "Escreva o motivo para o cliente.", "Guardar motivo", "Não pedir", "Pedir de novo · por enviar ao cliente", "Pedido de novo · à espera do cliente", "Pedir de novo ao cliente ({n})", "Pedir de novo {n} itens a {cliente}?", "Aceitar {n} itens?", "Passar a em análise", "Faltam {n} itens por rever.", "Marcar como enviado às seguradoras", "Exporte a ficha primeiro.", "O pedido já mudou de estado."
- **Leitura:** "A ler…", "Lido · {n} campos", "Lido · 0 campos", "Não foi possível ler este documento. Preencha a ficha à mão.", "Foto ilegível: não se leu a faixa de letras e números do verso.", "Documento de saúde: não é lido pela app.", "Ler de novo", "Enviado com aviso: {aviso}".
- **Ficha:** "A confirmar", "Confirmado", "Em falta", "Em conflito: os documentos não dizem o mesmo. Escolha o valor certo.", "Escrever outro valor", "Lido de {documento}", "Escrito pelo cliente", "Editado pelo mediador", "Escolhido pelo mediador", "Associado pelo mediador a «{rótulo}»", "Ver", "Valor lido: {x} (inválido). {erro}", "Confirmar todos ({n})", "Confirmar {n} campos do bloco {bloco}?", "O que falta", "Rever os {n} campos lidos", "Confirme os {n} campos lidos para poder exportar.", "Ficha completa".
- **Condições particulares:** "Seguradora reconhecida: {seguradora}", "Seguradora não reconhecida.", "Não reconhecida", "Lido como «{texto}»", "Associar", "Ignorar", "Ignorar esta linha", "Lido sem campo", "Associar a um campo", "Encontrado nas condições particulares como «{rótulo}» (p. {n}).", "Guardar para esta seguradora", "Regra guardada: na {seguradora}, em {tipo}, «{rótulo}» é {campo}.", "Apagar regra", "Regras de leitura".
- **Revisão final:** "Revisão final", "Campos lidos dos documentos", "Confirmar", "Corrigir", "Sem validação automática: confira dígito a dígito.", "Não entra em «Confirmar todos».", "Confirmar todos os lidos ({n})", "Fica de fora 1 campo em conflito.", "Confirmar {n} campos lidos?", "Os {n} campos lidos estão confirmados."
- **Exportação:** "Exportar PDF", "Exportar Excel", "A gerar PDF…", "A ficha tem {n} pontos por resolver. Exportar mesmo assim?", "Exportar mesmo assim", "Resolver primeiro", "Exportado a {data, hora}.", "Não foi possível gerar o PDF."
- **Cliente:** "O escritório {escritório} pediu de novo {n} itens.", "Por enviar de novo", "Motivo de {mediador}", "Enviado antes: {ficheiro}, {data} · é substituído quando enviar o novo.", "Já enviado", "A verificar se se lê bem…", "não carregado", "à espera da sua escolha", "Carregar outro", "Carregar outra", "Carregar o verso", "Carregar a frente", "Enviar assim", "Acha que está correto? Fale com a sua mediadora, {nome}." Bloqueios: "Não foi possível abrir este ficheiro.", "Este PDF está protegido por palavra-passe.", "A página {n} do PDF está em branco.", "A foto é demasiado pequena para se ler ({l} × {a}).", "Este Cartão de Cidadão já não é válido: expirou a {data}.", "Falta o verso do Cartão de Cidadão.", "Falta a frente do Cartão de Cidadão.", "Isto é {documento reconhecido}, não {documento pedido}.", "Os ficheiros .doc antigos não se abrem aqui.", "Este documento Word não tem imagens." Dúvidas: "A foto parece desfocada.", "A foto parece escura.", "O documento parece cortado num dos lados.", "Não conseguimos confirmar que é {documento pedido}." Informativo: "PDF digitalizado: confirme que se lê bem.", "Convertido de Word: {n} imagens".
- **Notificações:** cliente "{escritório} pediu de novo {n} itens", "O seu pedido de {tipo} está em análise", "O seu pedido de {tipo} foi enviado às seguradoras"; mediador "{cliente} enviou de novo {n} itens do pedido de {tipo}".

## Acessibilidade (verificar na implementação)

- Cada `FieldRow` é um grupo: "NIF, obrigatório, em falta. Valor lido 213 456 780, inválido: o NIF não é válido." O fundo `realce` nunca é o único sinal ("A confirmar" está escrito).
- "Ver" tem nome completo na leitura de ecrã ("Ver Cartão de Cidadão (verso) para o NIF"). O recorte tem texto alternativo com o valor lido e a zona ("Recorte do verso do Cartão de Cidadão, NIF").
- Lista "O que falta" e "Por rever" como ligações que levam o foco ao campo/item. Contagens em live region educada quando mudam.
- Verificação do cliente: bloqueio `role=alert`, dúvida `role=status`; "Carregar outro" com o nome do ficheiro ("Carregar outro em vez de Caderneta_predial_2024.pdf").
- Contraste: só pares aprovados; texto sobre `realce` é sempre `tinta`; o ocre nunca leva texto, só ícone e contorno.

## Decisões em aberto

| # | Decisão | A | B | C | Recomendação |
| --- | --- | --- | --- | --- | --- |
| D1 | Onde se confirmam os campos lidos | Só na revisão final, como diz 3.3 (na ficha mostram "A confirmar" e "Ver", sem "Confirmar") | Também na ficha, campo a campo, quando o documento está aberto ao lado | Só campo a campo, sem revisão final | **A.** Um sítio só para a verificação humana obrigatória, sempre com o recorte; a métrica de "confirmados sem alteração" fica limpa |
| D2 | Recorte na revisão final para PDFs com texto | Sim, para imagens e PDFs (o PDF.js desenha a página e a caixa) | Só imagens, como diz 4.19 | n/a | **A.** O mesmo gesto para todos os campos lidos; para um PDF é barato e evita abrir o ficheiro |
| D3 | Ensinar a partir de valores sem rótulo conhecido ("Lido sem campo") | Mostrar os pares rótulo-valor não atribuídos das CP, só em memória enquanto a ficha está aberta, com "Associar a um campo" | Só se ensina ao corrigir um campo que já tinha valor | n/a | **A.** Sem isto, um rótulo desconhecido ("Valor dos Bens Móveis") não se consegue ensinar; nada se grava além da regra |
| D4 | Coberturas no Excel | 3.ª folha "Coberturas" (Cobertura, Texto lido, Capital, Franquia, Origem, Estado) | Linhas na folha "Ficha" (Bloco "Coberturas", capital no Valor, franquia na Origem) | n/a | **A.** Capital e franquia como números com formato; B mistura tipos numa coluna |
| D5 | Seguradora não reconhecida | O campo "Seguradora" é escolha da lista de seguradoras conhecidas + "Outra"; escolhida, "Guardar para esta seguradora" passa a existir | Sem reconhecimento, sem regras (leitura literal de 4.15) | n/a | **A.** Uma seguradora com layout novo é exatamente onde o ensino faz falta |
| D6 | Contactos na saída do bloqueio ("Fale com o seu mediador") | Telefone e email do mediador que criou o pedido (o email existe; o telefone é um campo novo, opcional, no perfil do mediador) | Só o email do mediador | Telefone e email do escritório (campos novos no escritório) | **A**, com B enquanto o telefone não existir (o render mostra os dois) |
| D7 (**alterado a 30/11**: o upload começa logo e a verificação a seguir; o bloqueio retira o ficheiro carregado; spec 2.6 e 2.11) | "O botão Enviar do item fica desativado" (a 003 não tem envio por item) | O ficheiro bloqueado não é carregado, o item não conta como respondido e "Enviar ao escritório" fica desativado com o motivo do item | Botão "Enviar" por item novo | n/a | **A.** Mantém o modelo da 003 (um envio só) e chega ao mesmo efeito |
| D8 (**alterado a 30/11 para B**: carrega logo e marca; "Carregar outra" substitui, "Manter este" mantém; spec 2.11) | Ficheiro em dúvida | Fica à espera da escolha e só é carregado com "Enviar assim" | Carrega logo e marca; "Carregar outra" substitui | n/a | **A.** Não sobe para o Storage um ficheiro que o cliente pode trocar; custo: se sair do ecrã, o ficheiro em dúvida perde-se (avisado pelo aviso de saída da 003) |
| D9 | Vista de gestão das regras do escritório (a spec só pede ver e apagar no momento) | Página simples "Regras de leitura" (por seguradora e tipo, com Apagar) | Só no momento de criar | n/a | **A.** Pequena, e sem ela uma regra errada só se apaga quando volta a aparecer |
| D10 | Largura da ficha em largo | Dentro da moldura de 1040: ficha 552 + margem 440 | Página da ficha à largura da janela em largo (ficha 640 + documento até 640), exceção à moldura | n/a | **A.** Mantém a régua e o separador como no resto; o recorte ampliado dá a leitura que a página reduzida não dá. B só se o Henrique achar o documento pequeno no ecrã dele |

Notas para o pm (spec, sem decisão): 2.11 diz "Enviar mesmo assim"; o Henrique passou a "Enviar assim" e a bloquear os defeitos certos: 2.11 e a decisão 16 precisam de ser atualizadas. 2.7 usa "A foto está desfocada"; o desenho usa "parece" nas dúvidas.

## Renders

Índice e comando em `renders/README.md` (176 PNG): o pedido do mediador com a revisão, a ficha, as condições particulares, a revisão final e a exportação nos três tamanhos; o PDF (2 páginas A4) e o Excel (3 folhas); o cliente (pedido de novo e verificação no envio) nos três tamanhos; quatro folhas de estados dos componentes; e o storyboard `fluxo-1-revisao-ate-exportar.png`. Os goldens do Modo 2 cobrem escala 1.3 e 320.

## Teste de cara de IA (renders)

0 sinais. Sem widgets Material por defeito (campos, rádios, botões e listas são os do projeto); sem grelha de cartões (a única superfície nova é a margem, que é a mesa de trabalho); sem gradientes nem brilhos (os "documentos" são desenhos neutros das fixtures); sem emoji; fontes do projeto (também no PDF); sem hero; sem spinners em listas (só dentro do botão "A gerar PDF…"); copy concreta, sem "IA" nem "inteligente" em lado nenhum.
