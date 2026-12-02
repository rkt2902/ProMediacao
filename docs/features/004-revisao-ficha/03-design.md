# 03 Design: 004a Revisão do mediador, ficha com leitura automática (sem IA) e exportação PDF e Excel

> **Gate 2 aprovado (30/11); revisto na tarefa 9 (01/12, mini-gate):** envio do cliente (secção 7), regra "Feedback e estados" do `DESIGN.md` e renders novos (ver "Renders"). Renders em `renders/` (índice e comando em `renders/README.md`). Fonte do âmbito: `02-spec.md` (gate 1, 30/11), incluindo a verificação no envio do cliente (2.6 a 2.15), revista pelo Henrique durante este trabalho: **bloqueia quando o defeito é certo, avisa quando há dúvida**.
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
    - Confirmado: ícone `check_circle` `tinta`, "Confirmado · Editado pelo mediador" (ou "Lido de …", "Escrito pelo cliente", "Escolhido pelo mediador", "Do pedido"). Guardar: `registo` "A guardar…" → "✓ Guardado às 15:24"; offline "Por guardar" (`cloud_off`); falha "Não guardado: a ligação falhou. O que escreveu continua no campo." + "Tentar de novo" (vocabulário da tarefa 9), campo com contorno `erro`.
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

### 7. Cliente: do upload à verificação e confirmação antes de enviar [responder da 003, etapa 1 e itens reabertos; **revisto na tarefa 9, 01/12**]

> Substitui a versão do gate 2 (bloqueio sem upload, dúvida só carregada com "Enviar assim"), pelas decisões de 30/11 ("envio do cliente", "frente e verso do CC") e pela regra "Feedback e estados" do `DESIGN.md`. Direção escolhida: **"o ficheiro conta a sua história"**: cada ficheiro mostra num só metadado o passo em que está, e só a dúvida, o bloqueio e o aviso do item abrem uma caixa por baixo. Descartadas: (1) *barra de progresso global do envio no topo da página com uma lista de "tarefas"* (a mais previsível: separa o estado do ficheiro a que diz respeito e obriga a olhar para dois sítios); (2) *painel lateral "A verificar" com a fila visível e a ordem* (mostra a mecânica da fila, que ao cliente não interessa, e não tem tradução no telemóvel).

- **Onde:** na linha do ficheiro (`FileRow` da 003), no metadado em `registo`; nunca num diálogo e nunca a bloquear o resto do ecrã. Os outros itens continuam a responder e a carregar.
- **Passos de um ficheiro** (vocabulário fixo do `DESIGN.md`; ícone 16 + palavra no metadado):
  1. **A preparar…** (reduzir a foto, tirar as imagens do Word): só texto; ação "Cancelar".
  2. **A enviar · 45 %** com a barra de bytes da 003 (o upload começa logo); "Cancelar".
  3. **Na fila para verificar** (`schedule`): verificações demoradas (OCR, PDF digitalizado, Word) esperam vez, 2 de cada vez, da mais demorada para a menos demorada (2.18). A ordem e a posição na fila **não** se mostram. Ação "Remover".
  4. **A verificar…** (`document_scanner`, o mesmo ícone de "A ler…" do mediador); "Remover".
  5. Resultado:
     - **Verificado** (`check_circle` a `tinta`, palavra a `tinta`, o resto do metadado `tintaTenue`): visto discreto, sem caixa, sem cor nova. O lado do CC continua no metadado ("JPG · 1,0 MB · verso · Verificado"). Ações "Substituir" e "Remover".
     - **Carregado** (`check_circle_outline`, tudo `tintaTenue`): a verificação não correu (mais de 15 s, erro, telemóvel lento; 2.14). Sem aviso; entra na confirmação antes de enviar só se a spec o pedir (2.20: "verificação que não correu").
     - **Dúvida:** o ficheiro **fica carregado** ("Carregado · à espera da sua escolha"); por baixo, caixa sem contorno: ícone do motivo a `estadoPendente` + frase a 600 `tinta` ("A foto parece desfocada."), explicação em `corpoPequeno` `tintaMedia` ("Quer carregar uma foto melhor? Se a matrícula se lê bem, pode manter esta."), `SecondaryButton` **"Carregar outra"** (substitui, como o "Substituir" da 003c) + `TextAction` **"Manter esta"** (`check`). O género segue o ficheiro: foto → "Carregar outra" / "Manter esta"; PDF ou outro ficheiro → "Carregar outro" / "Manter este". Não desativa "Enviar ao escritório". Depois de "Manter": a caixa fecha (`base` / `sair`), o metadado passa a **"Com aviso"** (`warning_amber` ocre) e fica uma linha `corpoPequeno` `tintaMedia` "A foto parece desfocada. Manteve esta foto."
     - **Bloqueio** (defeito certo: corrompido, protegido, página em branco, resolução abaixo do mínimo, CC fora da validade pela MRZ validada, PDF com texto reconhecido como outro documento): a app **retira o ficheiro** do servidor (o mediador nunca o vê). O nome fica riscado a `tintaMedia`, o metadado diz **"Retirado"** (`block`, palavra a 600 `erro`; é o único lacre da linha além da frase), e por baixo: frase a 600 `erro` com o ícone do motivo, explicação que começa por "Retirámos este ficheiro." + o que fazer, `SecondaryButton` "Carregar outro" (à largura em compacto). Sem "Manter". Nos motivos que dependem do documento (validade, outro documento), por baixo de uma régua, a saída "Acha que está correto? Fale com a sua mediadora, Ana Martins." + telefone e email (`TextAction`). A linha retirada sai quando o cliente carrega outro ficheiro no item (`ExitingList`). O item não conta como respondido.
     - **Não carregado** (`.doc` antigo, Word sem imagens): igual ao bloqueio, mas o ficheiro nunca chegou a subir; sem saída para o mediador.
     - **Informativo:** "PDF digitalizado: confirme que se lê bem." (`info_outline`) por baixo de um ficheiro "Verificado".
- **Resumo do item** (linha de estado do `ResponseItem`): "A verificar · 1 de 2 verificados", "Na fila para verificar", "A enviar 2 ficheiros", "Respondido · 1 ficheiro · com aviso". O ícone do item continua só a dizer respondido / por responder.
- **Aviso destacado do item** (falta um lado do CC, detetado **pelos campos esperados** depois de ler todos os ficheiros do item; 2.10): **não bloqueia**. Caixa por baixo da caixa de ficheiros, `folha` com contorno `estadoPendente` 1.5 e raio `controlo` (a mesma linguagem da caixa de conflito do mediador): `flip` ocre + "Não encontrámos o verso do Cartão de Cidadão." a 600, "Falta o lado com o NIF e as linhas de letras e números em baixo. Se a foto já tem os dois lados, pode manter assim.", `SecondaryButton` "Carregar o verso" + `TextAction` "Manter assim". Frente: "Não encontrámos a frente…" / "Falta o lado com a fotografia, o nome e a data de nascimento." / "Carregar a frente". Sem saída para o mediador (não é bloqueio).
- **Botão "Enviar ao escritório"** (barra / margem): desativado só enquanto há ficheiros a preparar, a enviar, na fila ou a verificar, com a razão por baixo: "A enviar 2 ficheiros · a verificar 3 ficheiros…" / "A verificar 1 ficheiro…" (conta ficheiros, não documentos: é o que o cliente vê). Bloqueio: "O Cartão de Cidadão precisa de outro ficheiro." Dúvidas e avisos do item não o desativam.
- **Confirmação antes de enviar** (2.20; `ConfirmSheet`, folha inferior em compacto, diálogo 480 em médio e largo). Só quando há flags; **substitui** a confirmação da 003 (um diálogo só, nunca dois seguidos). Título `subtitulo` "Tem a certeza de que enviou todos os documentos?"; `corpo` "Há 2 documentos que podem ter problemas. Se enviar assim, o escritório vê estes avisos e pode pedir-lhe de novo."; lista com réguas, uma linha por documento: `warning_amber` ocre, nome do item em `corpoForte`, motivo em `corpoPequeno` `tintaMedia` ("Não encontrámos o verso.", "Traseira.jpg: a foto parece desfocada.", "Não foi possível verificar este ficheiro."), `TextAction` "Rever" (`arrow_forward`) que fecha e leva ao item (scroll `lento` / `mudar`, foco na caixa do aviso); por baixo, o resumo da 003 em `corpoPequeno` ("Vai enviar 4 documentos (7 ficheiros) e 2 dados. Depois de enviar, já não pode alterar as respostas."). Botões do mesmo tamanho: `PrimaryButton` **"Rever documentos"** (leva ao primeiro da lista) e `SecondaryButton` **"Enviar assim"**. Falhar o envio: o erro aparece **dentro** da folha, que fica aberta ("Não foi possível enviar. Nada mudou e as respostas estão guardadas." + "Tentar de novo"). Sem flags, a confirmação é a da 003.
- **Toast** (regra "Feedback e estados", 2.18): só quando uma verificação de mais de 5 s acaba com o ficheiro **fora da janela visível**. Um só, para o conjunto: "Documentos verificados." ou "1 documento precisa da sua atenção." + "Ver" (leva ao primeiro item com dúvida, aviso ou bloqueio). Nunca por ficheiro; nunca se o ficheiro está à vista.
- **Formatos do CC:** uma foto com os dois lados ("frente e verso"), duas fotos ("frente" / "verso"), PDF ("frente e verso"), Word .docx ("Convertido de Word: 2 imagens" e, por baixo, "Imagem 1 · frente · 980 KB", "Imagem 2 · verso · 1,0 MB"); .doc antigo e .docx sem imagens: "Não carregado". Notas dos limites como no gate 2.
- **Do lado do mediador:** a marca "Enviado com aviso" (2.12) ganha o motivo do aviso do item: "Enviado com aviso: não encontrámos o verso do Cartão de Cidadão." O registo "Foi enviada com «Enviar assim» a {data}" continua certo (todo o ficheiro com flag passa pelo "Enviar assim" da confirmação), por isso os renders do pedido não mudam.

### 8. Estados transversais e mudança de etapa

- **A carregar:** skeleton com a forma (pedido: título, cabeça, itens com quadrado 24 e bloco de controlo, margem; ficha: linhas com ícone, rótulo e campo; margem com número e lista). Colofão só com o wordmark.
- **A ler:** nunca bloqueia; texto "A ler…" por ficheiro, aviso na ficha, campos "A ler {documento}…"; os valores entram com `Entering` e realce.
- **Erro:** "Não foi possível abrir {este pedido | a ficha}. … Tente de novo." (aviso de erro com "Tentar de novo"); por campo, "Não guardado"; exportação, ver ponto 5.
- **Offline:** `OfflineBar` "Sem ligação à internet. Pode continuar a escrever: guarda-se quando a ligação voltar. Confirmar, exportar e mudar de etapa ficam disponíveis quando a ligação voltar." (ficha) / "…aceitar, pedir de novo e mudar de etapa…" (pedido). Campos "Por guardar"; Aceitar, Pedir de novo, Confirmar, Exportar e Abrir desativados com a razão.
- **Sem acesso** (concessão retirada, 3.9): "Sem acesso" + "Esta ficha não existe ou o cliente não partilha dados com este escritório. O que não estava guardado não fica." + "Voltar a Clientes". Sem revelar o motivo.
- **Mudança de etapa:** 2→3 sem confirmação (é reversível em efeito: a revisão continua aberta), aviso "O pedido passou a «Em análise» a {data, hora}." + "O cliente foi avisado…". 3→4 com confirmação ("Marcar como enviado às seguradoras?" … "A etapa não volta atrás."). Conflito 6.6: aviso informativo "O pedido já mudou de estado." + "Outro mediador do escritório passou-o a «Em análise» às 15:21. A vista foi atualizada e nada do que fez se perdeu." Etapa 4: tudo em leitura, exportar continua.

### 9. Cliente: coberturas pretendidas com opções e ideias [item Dado do responder da 003; **tarefa 9b, 01/12**]

> Pedido do Henrique e decisão do lead de 01/12 (`docs/decisions.md`): nos itens "Coberturas pretendidas" (Automóvel, Acidentes Pessoais) e "Coberturas e capitais pretendidos" (Saúde) o cliente tem ideias para decidir, opções comuns em escolha múltipla (com "Não sei…") e o texto livre. A resposta continua a ser **um texto**. Classificação: **refinamento** de um componente existente (o campo do Dado da 003); nenhum token, cor, ícone ou dependência nova.

- **Tarefa do cliente:** dizer o que quer no seguro, ou que quer conselho, sem saber o vocabulário dos seguros e sem ter de escrever. **O que falha hoje:** um campo vazio com o rótulo "Coberturas pretendidas"; quem não sabe escreve "não sei" ou nada, e quem sabe escreve à sua maneira ("quebra isolada de vidros", "contra todos os riscos").
- **Direção escolhida: "a lista de verificação com nota de apoio".** Dentro do item, por esta ordem: (1) caixa "Ideias para decidir"; (2) "Escolha uma ou várias" e a lista com réguas de `CheckRow` (a da 002), nome que o cliente entende + uma linha de explicação onde faz falta; (3) "ou" e "Não sei, quero que me aconselhem", exclusiva; (4) o campo de texto livre da 003, agora "Quer acrescentar alguma coisa?" (opcional); (5) um só estado de gravação no fim. Uma coluna em todos os tamanhos (o item vive na coluna 640 da 003).
- **Descartadas:** (1) *chips do Material por cima do campo* (a mais previsível): o estado escolhido fica só na cor, não há lugar para a explicação de uma linha e os alvos ficam abaixo de 48; (2) *perguntas guiadas* ("O carro tem menos de 5 anos?") que sugerem coberturas: decide pelo cliente o que é trabalho de aconselhamento do mediador, e acrescenta passos.

#### Composição (dentro do `ResponseItem`, a `s12` da linha de estado, alinhada com o texto do item)

- **Ideias para decidir:** caixa interna `papel` com régua `fino` e raio `controlo` (a regra "dentro da folha, caixas internas são `papel`"), padding `s12` `s16` `s16`; título `rotulo` `tinta`; 3 ou 4 frases `corpoPequeno` `tintaMedia`, `s8` entre elas. Sem ícone (nada de lâmpadas). Só texto: nunca links nem ações.
- **Lista:** a `s24` da caixa; `rotulo` `tintaMedia` "Escolha uma ou várias", `s8`, régua `fino` de topo e uma `CheckRow` por opção (caixa 24, alvo 48 na linha toda, padding `s12`, régua por baixo; nome `corpo`, a 600 quando marcada; explicação `description` em `corpoPequeno` `tintaMedia`). A ordem é a da tabela (do mais pedido ao menos), fixa.
- **"ou" + "Não sei, quero que me aconselhem":** "ou" em `corpoPequeno` `tintaMedia` a `s12` da última régua, e logo por baixo a `CheckRow` "Não sei…" com a explicação "O escritório propõe as coberturas e explica-lhe as diferenças antes de avançar." e régua por baixo. **Regra (padrão "Nenhuma destas" do GOV.UK):** marcar "Não sei…" desmarca as outras; marcar qualquer outra desmarca "Não sei…". O texto livre nunca se apaga. A leitura de ecrã anuncia em região viva educada "Desmarcadas {n} opções." (ou "Desmarcado «Não sei, quero que me aconselhem»."); visualmente, as caixas vazias dizem-no.
- **Texto livre:** a `s24` da lista; `rotulo` `tintaMedia` "Quer acrescentar alguma coisa?" + `registo` `tintaTenue` "opcional" na mesma linha; apoio `corpoPequeno` `tintaMedia` com um exemplo por tipo (tabela); o campo da 003 (`folha`, `reguaForte` 1.5, `campo` 52, cresce até 6 linhas, sem placeholder). Rótulo ligado ao campo por `Semantics`.
- **Estado de gravação:** um só, por baixo do campo, a `s8` (o mesmo `_Status` do `DataAnswerField`): é o fim do elemento "resposta". Escolhas e texto gravam juntos, 1 s depois da última escolha ou tecla.

#### Listas, explicações e chaves

Nome = o que fica guardado (por isso, sem ";" e sem ponto final). Chave = `coverages.dart`; "—" = o tipo não tem lista canónica (a 2a só tem Automóvel, Multirriscos Habitação e Vida): a opção leva um `id` estável no código, que passa a chave se a lista canónica crescer.

**Automóvel** (10; todas com chave canónica)

| Nome no ecrã e no texto | Explicação (uma linha) | Chave |
| --- | --- | --- |
| Danos a outros (obrigatório) | Os danos que causar a outras pessoas e carros. Vem sempre incluído. | `responsabilidade_civil` |
| Danos no seu carro (danos próprios) | O arranjo do seu carro depois de um acidente, mesmo que a culpa seja sua. | `danos_proprios` |
| Vidros partidos | Para-brisas e os outros vidros do carro. | `vidros` |
| Assistência em viagem | Reboque e ajuda na estrada, em caso de avaria ou acidente. | `assistencia_viagem` |
| Carro de substituição | Um carro para usar enquanto o seu está na oficina. | `veiculo_substituicao` |
| Furto ou roubo | (sem explicação) | `furto_roubo` |
| Incêndio | Se o carro arder, também por raio ou explosão. | `incendio` |
| Tempestades e inundações | Árvores que caem, granizo, cheias. | `fenomenos_naturais` |
| Ferimentos de quem vai no carro | Inclui o condutor. | `ocupantes` |
| Apoio jurídico | Advogado e custos de tribunal depois de um acidente. | `protecao_juridica` |

Ficam de fora (estão na lista canónica, mas o cliente raramente os pede à parte): Atos de vandalismo, Greves e tumultos. Escritos no texto livre, a ficha lê-os na mesma.

**Acidentes Pessoais** (8)

| Nome | Explicação | Chave |
| --- | --- | --- |
| Morte por acidente | Um valor para a sua família. | `morte_acidente` (lista Vida) |
| Invalidez permanente | Um valor se o acidente lhe deixar uma limitação para a vida. | — (`invalidez_permanente`) |
| Despesas de tratamento | Hospital, médico e medicamentos depois de um acidente. | — (`despesas_tratamento`) |
| Dias sem poder trabalhar | Um valor por cada dia de baixa por acidente. | `incapacidade_temporaria` (lista Vida) |
| Dias no hospital | Um valor por cada dia internado por acidente. | — (`subsidio_internamento`) |
| Despesas de funeral | (sem explicação) | — (`despesas_funeral`) |
| Transporte e regresso a casa | Ambulância e regresso a casa, também do estrangeiro. | — (`transporte_repatriamento`) |
| Acidentes no desporto | Para quem pratica desporto como amador. Diga qual no texto. | — (`desporto`) |

**Saúde** (8; sem dados de saúde)

| Nome | Explicação | Chave |
| --- | --- | --- |
| Internamento e cirurgia | Ficar no hospital, incluindo operações. | — (`internamento`) |
| Consultas | Médico de família e especialidades. | — (`consultas`) |
| Exames e análises | Análises, radiografias, ecografias. | — (`exames`) |
| Urgências | Atendimento urgente num hospital ou clínica privada. | — (`urgencias`) |
| Dentista | Consultas e tratamentos dentários. | — (`dentista`) |
| Óculos e lentes de contacto | (sem explicação) | — (`oculos`) |
| Medicamentos | Com receita médica. | — (`medicamentos`) |
| Médico em casa ou à distância | Consulta em casa, por telefone ou por vídeo. | — (`medico_casa`) |

Na Saúde ficam de fora de propósito as opções que revelam um estado de saúde ou uma intenção (parto, doenças pré-existentes, tratamentos em curso, psicologia): escolhê-las seria dar um dado de saúde. Os capitais vão no texto livre; as ideias explicam o que é o capital e que o escritório propõe valores.

Todas: + "Não sei, quero que me aconselhem" (exclusiva, `id` `nao_sei`, sem chave).

#### Ideias para decidir e exemplo do texto livre

| Tipo | Ideias (pela ordem) | Apoio do texto livre |
| --- | --- | --- |
| Automóvel | "Se só quer o obrigatório, escolha «Danos a outros» e mais nada." · "Carro recente ou ainda a pagar? Pense em «Danos no seu carro». Num carro antigo, pode não compensar." · "Usa o carro todos os dias? «Assistência em viagem» e «Carro de substituição» evitam ficar sem transporte." | "Por exemplo: quem conduz o carro, ou se prefere pagar menos por mês e mais se tiver um acidente." (a franquia, sem a palavra) |
| Acidentes Pessoais | "Este seguro paga quando tem um acidente. Não cobre doenças." · "Se alguém depende do que ganha, pense em «Morte por acidente» e «Invalidez permanente»." · "Trabalha por conta própria? «Dias sem poder trabalhar» compensa o que deixa de ganhar." | "Por exemplo: o desporto que pratica, ou o valor que gostaria de receber." |
| Saúde | "O capital é o máximo que o seguro paga por ano em cada cobertura. Se não sabe que valor pedir, o escritório propõe." · "As despesas maiores costumam ser as de internamento e cirurgia." · "Já tem seguro de saúde há mais de 2 anos? Diga no texto: pode não ter de esperar de novo para usar algumas coberturas." · "Não precisa de dizer que doenças tem nem que tratamentos faz." | "Por exemplo: o valor que gostaria para internamento, ou se já tem seguro de saúde. Não escreva nada sobre a sua saúde." |

As ideias são pistas, não conselho: o "Não sei…" e a explicação dele dizem que quem aconselha é o escritório.

#### Formato guardado (o texto da resposta) e reconstrução

- **Composição:** se houver escolhas, a 1.ª linha é `Escolhas da lista: ` + os nomes **pela ordem da lista** (não pela ordem dos toques) separados por `; ` + `.`; com "Não sei…", a linha é só `Escolhas da lista: Não sei, quero que me aconselhem.` A seguir, numa linha nova (`\n`), o texto livre tal como foi escrito. Sem escolhas, o texto é só o texto livre (igual à 003). Sem texto livre, só a linha. Exemplo:

  ```
  Escolhas da lista: Danos no seu carro (danos próprios); Vidros partidos; Assistência em viagem.
  Prefiro pagar menos por mês e mais se tiver um acidente. Quem conduz sou eu.
  ```
- **Leitura:** é texto corrido, legível sem a app: o mediador vê-o assim no pedido ("Vai para a ficha: Coberturas pretendidas"), na ficha (`FieldRow` "A confirmar · Escrito pelo cliente"), no PDF e no Excel; o cliente vê-o assim em "O que enviou". Os nomes com o termo entre parênteses ("danos próprios") dão ao mediador o nome do portal.
- **Reconstrução ao reabrir:** separa na 1.ª `\n`. Se a 1.ª linha começa por `Escolhas da lista: ` e acaba em `.`, tira o prefixo e o ponto, parte por `; ` e procura cada parte nos nomes da lista **do tipo do pedido** (comparação exata depois de normalizar espaços). Se **todas** as partes existirem: marca-as, e o resto do texto (depois da 1.ª `\n`) vai para o campo. Se alguma faltar (lista mudou entretanto, texto antigo, tipo diferente) ou se não houver prefixo: **nada é marcado e o texto inteiro vai para o campo**, sem mudanças (nada se perde; o cliente pode marcar de novo e, ao guardar, a linha é refeita). "Não sei…" junto com outros nomes (só possível escrito à mão) também cai neste caso.
- **Limite:** os 1000 caracteres da 003 contam o texto guardado inteiro (linha + texto livre); o contador aparece aos 900 e "Encurte para 1000 caracteres." não grava o excedente. A linha mais comprida (Automóvel, 10 escolhas) tem 249.
- **Respondido** = texto guardado não vazio (regra da 003), ou seja: pelo menos uma escolha ou algum texto.
- **Testes para a tarefa 6:** compor → reconstruir devolve as mesmas escolhas e o mesmo texto para cada tipo; nenhum nome contém `;` nem acaba em `.`; texto da 003 sem prefixo fica todo no campo.

#### Estados

| Estado | Linha de estado do item | Por baixo do campo | Barra / margem |
| --- | --- | --- | --- |
| Vazio | "Dado · Por responder" | nada | "Falta 1 item." |
| Com escolhas, a guardar | "Dado · **Respondido**" | `registo` "A guardar…" | "Espere que as respostas acabem de guardar." (cópia atual) |
| Escolhas + texto, guardado | "Dado · **Respondido**" | `check_circle` "Guardado às 15:24" (só depois de o servidor confirmar) | Enviar ativo |
| "Não sei…" (+ texto) | "Dado · **Respondido**" | "Guardado às …" | Enviar ativo |
| Por guardar (sem ligação) | "Dado · **Respondido**" | `cloud_off` "Por guardar: guarda-se quando a ligação voltar." | razão de offline da 003 |
| Não guardado | "Dado · **Respondido** · `error_outline` **Não guardado**" (a `erro`) | `error_outline` a 600 `erro` "Não guardado: a ligação falhou. As suas escolhas e o texto continuam aqui." + `TextAction` "Tentar de novo" (`refresh`) | razão proposta: "Não guardado: Coberturas pretendidas. Tente de novo no item." |
| Demasiado longo | como guardado | "Encurte para 1000 caracteres." + "1024 / 1000" a `erro`, campo com contorno `erro` | razão de gravação |
| Enviado (leitura) | "Dado · **Enviado**" | o texto guardado, selecionável, sem caixas (como a 003) | n/a |

- **Porque o "Não guardado" também está na linha de estado:** o item tem cerca de 1000 de altura no telemóvel; a caixa marcada no topo fica longe da linha de gravação no fim. A linha de estado é o resumo do item, como "A verificar · 1 de 2 verificados" nos ficheiros (secção 7): não é um segundo aviso, não tem ação, e sai quando a gravação resulta. O sucesso não sobe: a caixa marcada já é o resultado visível.
- **Contorno vermelho só no "Demasiado longo":** no "Não guardado" o que falhou foi a ligação, não o que o cliente escreveu (igual ao `DataAnswerField` atual).
- **Desativado:** nunca. Sem ligação, as caixas e o campo continuam a funcionar (como o texto na 003).

#### Motion

| Elemento | Gatilho | Duração / curva |
| --- | --- | --- |
| Caixa da `CheckRow` (vazia ↔ marcada) e peso do nome | Toque, Espaço | `rapido` / `mudar` (o da `CheckRow`) |
| Caixas desmarcadas pela regra do "Não sei…" | Marcar "Não sei…" ou outra | As mesmas `rapido` / `mudar`, todas ao mesmo tempo; nada se move de sítio |
| Linha de gravação | Muda de estado | Cross-fade `rapido` / `mudar` (como hoje) |
| "Não guardado" na linha de estado | Falha / repetir resultou | Cross-fade `base` |

Com "reduzir movimento", tudo a corte seco.

#### Acessibilidade

- A lista é um grupo com nome ("Coberturas pretendidas, escolha uma ou várias"); cada opção é uma caixa de verificação com nome + explicação lidos de uma vez (`CheckRow`). "ou" é lido. Ordem de Tab: opções pela ordem, "Não sei…", campo, "Tentar de novo". Espaço marca; Enter no campo faz linha nova.
- A regra exclusiva é anunciada (região viva educada) e nunca só visual; as ideias vêm antes da lista na ordem de leitura e não são focáveis.
- Contraste: só pares aprovados (`tintaMedia` sobre `papel` e `folha` 8.0; `erro` só em texto a 600). Alvos de 48 na linha inteira de cada opção, também em largo.
- Escala 1.3: nomes e explicações quebram; a caixa fica alinhada com a 1.ª linha; nada passa para duas colunas.

#### Para a tarefa 6 (flutter-dev)

- Widget novo `CoverageWishField` em `lib/features/client_requests/presentation/` (envolve o `DataAnswerField`: `RuledList` de `CheckRow`, nota de ideias, campo, `_Status`); a lista de opções por tipo numa constante da app (ex.: `coverage_wishes.dart`) com `id`, nome, explicação e chave, ao lado de `coverages.dart`. Usa-se quando o item é "Coberturas pretendidas" ou "Coberturas e capitais pretendidos" e o tipo é um dos três; nos outros tipos o item fica como na 003.
- Fora do âmbito do designer (lógica): a razão de "Enviar ao escritório" depois de uma gravação falhada (hoje diz "Espere que as respostas acabem de guardar."); proposta acima.

## Componentes novos e alterados (para o flutter-dev)

| Widget | Onde | Notas |
| --- | --- | --- |
| `ReviewItem` (evolui `ResponseItem`) | `lib/features/mediator/presentation/` | Modo mediador com decisão: ícone de revisão, linha "natureza · estado", marca de aviso, ficheiros, `ReviewActions` (dois `SecondaryButton`), motivo. `Semantics`: "Carta de condução, documento, aceite, 1 ficheiro". |
| `FileRow` (alterado) | `lib/features/requests/presentation/` | Nova linha opcional `readingStatus` (texto + ícone 18 + "Ler de novo"). Cliente (tarefa 9): passo no metadado (`preparing`, `uploading` com barra, `queued`, `verifying`, `verified`, `uploaded`, `doubt`, `kept`, `withdrawn`, `rejected`) com ícone 16 + palavra; zona `verification` (dúvida, bloqueio, informativo) com as ações dentro; nome riscado quando retirado. |
| `ItemFlag` | `lib/features/client_requests/presentation/` | Aviso destacado do item (falta um lado do CC): `folha`, contorno `estadoPendente` `controlo` 1.5, raio `controlo`; "Carregar o verso" + "Manter assim". `role=status`. |
| `SendCheckSheet` | idem | Confirmação antes de enviar com flags (`ConfirmSheet`): lista nominal com motivo e "Rever"; "Rever documentos" / "Enviar assim"; erro do envio dentro dela. Substitui a confirmação da 003 quando há flags. |
| `StatusToast` | `lib/core/widgets/` | Novo (regra "Feedback e estados"). Um de cada vez; `AppMotion.toast`; ação opcional "Ver". Criado pela tarefa 4. |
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
| `CoverageWishField` (tarefa 9b) | `lib/features/client_requests/presentation/` | Item Dado das coberturas pretendidas: ideias, `CheckRow` em `RuledList`, "ou" + "Não sei…" exclusiva, campo da 003, um só estado de gravação; compõe e reconstrói o texto (secção 9). |
| `InlineNotice`, `ConfirmSheet`, `OfflineBar`, `StageStrip`, `StageTrack` | existentes | Sem mudanças. |

## Tokens

- **Nenhuma cor, fonte, raio ou espaço novo.** Uma duração proposta na tarefa 9: `AppMotion.toast` = 6000 ms (no `DESIGN.md`).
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
| Cliente (reaberto, envio e verificação) | Pedido de novo com motivo; ficheiros a preparar, a enviar, na fila, a verificar, verificados; dúvida; retirado; aviso do item (Enviar ao escritório → confirmação com a lista, «Rever documentos») | n/a | «A preparar…», «A enviar · n %», «Na fila para verificar», «A verificar…» por ficheiro | Verificação falhou ou passou de 15 s: «Carregado», sem aviso (2.14); envio falhou: erro dentro da confirmação, com «Tentar de novo» | Verificação funciona (é local); envio como na 003 | Enviar ao escritório enquanto há ficheiros a enviar ou a verificar (razão com as contagens) e com bloqueio no item | Acesso retirado (003) |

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
| Passo do ficheiro (A preparar → A enviar → Na fila → A verificar → resultado) | Cada passo | Troca de texto no metadado em cross-fade `rapido` / `mudar`; barra de bytes contínua; nenhum spinner |
| Caixa de dúvida, de bloqueio ou aviso do item | Verificação acaba | Entra `base` / `entrar` com ajuste de altura; nenhum abanão nem vermelho a piscar. «Manter»: fecha `base` / `sair` e o metadado troca para «Com aviso» em `rapido` |
| Ficheiro retirado | Carregar outro no item | A linha riscada sai com `ExitingList`; a nova entra com `Entering` |
| Confirmação antes de enviar | «Enviar ao escritório» com flags | Folha inferior `lento` / `entrar`; diálogo `base` com escala `escalaDialogo`. «Rever»: fecha `base` / `sair`, scroll `lento` / `mudar` até ao item, foco na caixa |
| `StatusToast` | Verificação longa acaba fora da janela | Opacidade `base` / `entrar`; fica `AppMotion.toast` 6000 ms (pausa com hover e foco); sai `base` / `sair`. Um novo substitui o anterior em cross-fade `rapido` |
| Ir a um campo ("O que falta") | Toque | Scroll `lento` / `mudar` até ao campo, foco nele |
| Skeletons | A carregar | `pulsar` 1200, mínimo 0.55 |

## Copy final (resumo; o texto exato está nos renders)

- **Revisão:** "Revisão dos documentos", "Faltam {n} de {N} itens por rever.", "Aceitar os {n} por rever", "Aceitar", "Pedir de novo", "Voltar a rever", "Motivo para o cliente", "Escreva o motivo para o cliente.", "Guardar motivo", "Não pedir", "Pedir de novo · por enviar ao cliente", "Pedido de novo · à espera do cliente", "Pedir de novo ao cliente ({n})", "Pedir de novo {n} itens a {cliente}?", "Aceitar {n} itens?", "Passar a em análise", "Faltam {n} itens por rever.", "Marcar como enviado às seguradoras", "Exporte a ficha primeiro.", "O pedido já mudou de estado."
- **Leitura:** "A ler…", "Lido · {n} campos", "Lido · 0 campos", "Não foi possível ler este documento. Preencha a ficha à mão.", "Foto ilegível: não se leu a faixa de letras e números do verso.", "Documento de saúde: não é lido pela app.", "Ler de novo", "Enviado com aviso: {aviso}".
- **Ficha:** "A confirmar", "Confirmado", "Em falta", "Em conflito: os documentos não dizem o mesmo. Escolha o valor certo.", "Escrever outro valor", "Lido de {documento}", "Escrito pelo cliente", "Editado pelo mediador", "Escolhido pelo mediador", "Associado pelo mediador a «{rótulo}»", "Ver", "Valor lido: {x} (inválido). {erro}", "Confirmar todos ({n})", "Confirmar {n} campos do bloco {bloco}?", "O que falta", "Rever os {n} campos lidos", "Confirme os {n} campos lidos para poder exportar.", "Ficha completa".
- **Condições particulares:** "Seguradora reconhecida: {seguradora}", "Seguradora não reconhecida.", "Não reconhecida", "Lido como «{texto}»", "Associar", "Ignorar", "Ignorar esta linha", "Lido sem campo", "Associar a um campo", "Encontrado nas condições particulares como «{rótulo}» (p. {n}).", "Guardar para esta seguradora", "Regra guardada: na {seguradora}, em {tipo}, «{rótulo}» é {campo}.", "Apagar regra", "Regras de leitura".
- **Revisão final:** "Revisão final", "Campos lidos dos documentos", "Confirmar", "Corrigir", "Sem validação automática: confira dígito a dígito.", "Não entra em «Confirmar todos».", "Confirmar todos os lidos ({n})", "Fica de fora 1 campo em conflito.", "Confirmar {n} campos lidos?", "Os {n} campos lidos estão confirmados."
- **Exportação:** "Exportar PDF", "Exportar Excel", "A gerar PDF…", "A ficha tem {n} pontos por resolver. Exportar mesmo assim?", "Exportar mesmo assim", "Resolver primeiro", "Exportado a {data, hora}.", "Não foi possível gerar o PDF."
- **Cliente:** "O escritório {escritório} pediu de novo {n} itens.", "Por enviar de novo", "Motivo de {mediador}", "Enviado antes: {ficheiro}, {data} · é substituído quando enviar o novo.", "Já enviado". Passos: "A preparar…", "A enviar · {n} %", "Na fila para verificar", "A verificar…", "Verificado", "Carregado", "Carregado · à espera da sua escolha", "Com aviso", "Retirado", "Não carregado"; item: "A verificar · {n} de {N} verificados", "A enviar {n} ficheiros", "Respondido · {n} ficheiros · com aviso"; botão: "A enviar {n} ficheiros · a verificar {m} ficheiros…", "A verificar {n} ficheiro(s)…". Ações: "Carregar outro / outra", "Manter este / esta", "Carregar o verso", "Carregar a frente", "Manter assim", "Acha que está correto? Fale com a sua mediadora, {nome}." Bloqueios (frase + "Retirámos este ficheiro." + o que fazer): "Não foi possível abrir este ficheiro.", "Este PDF está protegido por palavra-passe.", "A página {n} do PDF está em branco.", "A foto é demasiado pequena para se ler ({l} × {a}).", "Este Cartão de Cidadão já não é válido: expirou a {data}.", "Isto é {documento reconhecido}, não {documento pedido}."; não carregados: "Os ficheiros .doc antigos não se abrem aqui.", "Este documento Word não tem imagens." Dúvidas: "A foto parece desfocada.", "A foto parece escura.", "O documento parece cortado num dos lados.", "Não conseguimos confirmar que é {documento pedido}." Aviso do item: "Não encontrámos o verso do Cartão de Cidadão.", "Não encontrámos a frente do Cartão de Cidadão." Informativo: "PDF digitalizado: confirme que se lê bem.", "Convertido de Word: {n} imagens". Confirmação: "Tem a certeza de que enviou todos os documentos?", "Há {n} documentos que podem ter problemas. Se enviar assim, o escritório vê estes avisos e pode pedir-lhe de novo.", "Rever", "Rever documentos", "Enviar assim". Toast: "Documentos verificados.", "1 documento precisa da sua atenção." / "{n} documentos precisam da sua atenção.", "Ver".
- **Coberturas pretendidas (9b):** "Ideias para decidir", "Escolha uma ou várias", "ou", "Não sei, quero que me aconselhem", "O escritório propõe as coberturas e explica-lhe as diferenças antes de avançar.", "Quer acrescentar alguma coisa?", "opcional", "Escolhas da lista: …", "Não guardado: a ligação falhou. As suas escolhas e o texto continuam aqui.", "Desmarcadas {n} opções.", "Não guardado: Coberturas pretendidas. Tente de novo no item."; listas, explicações e ideias na secção 9.
- **Notificações:** cliente "{escritório} pediu de novo {n} itens", "O seu pedido de {tipo} está em análise", "O seu pedido de {tipo} foi enviado às seguradoras"; mediador "{cliente} enviou de novo {n} itens do pedido de {tipo}".

## Acessibilidade (verificar na implementação)

- Cada `FieldRow` é um grupo: "NIF, obrigatório, em falta. Valor lido 213 456 780, inválido: o NIF não é válido." O fundo `realce` nunca é o único sinal ("A confirmar" está escrito).
- "Ver" tem nome completo na leitura de ecrã ("Ver Cartão de Cidadão (verso) para o NIF"). O recorte tem texto alternativo com o valor lido e a zona ("Recorte do verso do Cartão de Cidadão, NIF").
- Lista "O que falta" e "Por rever" como ligações que levam o foco ao campo/item. Contagens em live region educada quando mudam.
- Verificação do cliente: bloqueio `role=alert`, dúvida e aviso do item `role=status`; cada passo do ficheiro é lido na região viva educada só quando muda de passo (não a cada percentagem: de 25 em 25 %); "Carregar outro" com o nome do ficheiro ("Carregar outro em vez de Caderneta_predial_2024.pdf"); o toast é `liveRegion` educada e "Ver" leva o foco à caixa do item.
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

| D15 (9b) | Texto da opção de conselho | "Não sei, quero que me aconselhem" (sem género, como o resto da app) | "Não sei, quero ser aconselhado" (as palavras do pedido) | n/a | **A.** A app evita o masculino por defeito ("Enviado com aviso", textos do mediador); a cliente das fixtures é a Maria |
| D16 (9b) | Chaves das opções de Acidentes Pessoais e Saúde | `id` estável na app, sem lista canónica (os ids da secção 9 ficam prontos para passar a chaves) | Acrescentar já AP e Saúde a `coverages.dart` com sinónimos | n/a | **A.** A 2a só lê condições particulares de Automóvel, MRH e Vida; sinónimos sem CP reais seriam inventados |

Notas para o pm (spec, sem decisão): 2.7 usa "A foto está desfocada"; o desenho usa "parece" nas dúvidas. Tarefa 9: 2.6 diz "A verificar n documentos…"; o desenho conta **ficheiros** ("A verificar 3 ficheiros…"), que é o que o cliente vê na lista. 2.11 diz "Manter este"; o desenho concorda com o ficheiro ("Manter esta" numa foto, ao lado de "Carregar outra"). Os estados da spec e da 003 usam "Tentar novamente"; o vocabulário passa a "Tentar de novo".

## Renders

Índice e comando em `renders/README.md` (188 PNG): o pedido do mediador com a revisão, a ficha, as condições particulares, a revisão final e a exportação nos três tamanhos; o PDF (2 páginas A4) e o Excel (3 folhas); o cliente (pedido de novo, envio e verificação) nos três tamanhos; cinco folhas de estados dos componentes; e os storyboards `fluxo-1-revisao-ate-exportar.png` e `fluxo-2-envio-cliente.png`. Os goldens do Modo 2 cobrem escala 1.3 e 320.

**Tarefa 9 (01/12), para o mini-gate:**

| Novo ou alterado | Ficheiros | O que mostra |
| --- | --- | --- |
| Novo | `fluxo-2-envio-cliente.png` | Storyboard no telemóvel: vários ficheiros → a verificar → toast fora do ecrã → aviso no item → confirmação antes de enviar |
| Novo | `cliente-envio-fila-{telemovel,tablet,desktop}.png` | Upload logo, «A preparar…», «A enviar · 45 %», 2 verificações em simultâneo, «Na fila para verificar»; razão do botão com as contagens |
| Novo | `cliente-envio-confirmar-{telemovel,tablet,desktop}.png` | «Tem a certeza de que enviou todos os documentos?» com a lista nominal e o motivo; «Rever documentos» / «Enviar assim» |
| Novo | `cliente-envio-toast-{telemovel,tablet,desktop}.png` | «1 documento precisa da sua atenção.» + «Ver», por cima da barra (compacto e médio) ou no canto da moldura (largo) |
| Novo (substitui `cliente-verificar-bloqueado-verso-*`, apagados) | `cliente-verificar-falta-verso-{telemovel,tablet,desktop}.png` | Falta o verso pelos campos esperados: aviso destacado no item, não bloqueia |
| Novo | `componentes-feedback-{telemovel,desktop}.png` | A regra «Feedback e estados»: no elemento, aviso na página, toast, vocabulário |
| Alterado | `cliente-verificar-{telemovel,tablet,desktop}.png` | Frente «Verificado», verso «A verificar…», «1 de 2 verificados» |
| Alterado | `cliente-verificar-ok-*`, `-duvida-*`, `-bloqueado-tipo-*` | Visto «Verificado»; dúvida carregada com «Carregar outra» / «Manter esta» e o envio ativo; bloqueio «Retirado» com a saída para a mediadora |
| Alterado | `componentes-verificacao-*`, `componentes-formatos-cc-*` | Passos de um ficheiro, bloqueios retirados, dúvidas com «Manter», aviso do item, toasts; formatos com «Verificado» e «Não carregado» |
| Alterado (só «Tentar de novo») | `ficha-erro-guardar-*`, `componentes-campos-*` | Vocabulário |

**Tarefa 9b (01/12), para o mini-gate:**

| Novo | Ficheiros | O que mostra |
| --- | --- | --- |
| Novo | `cliente-coberturas-vazio-{telemovel,tablet,desktop}.png` | Item vazio: ideias e o início da lista |
| Novo | `cliente-coberturas-opcoes-{telemovel,tablet,desktop}.png` | 3 escolhidas (foco de teclado na 3.ª); "Espere que as respostas acabem de guardar." |
| Novo | `cliente-coberturas-texto-{telemovel,tablet,desktop}.png` | Fim da lista, "ou", "Não sei…", texto livre e "Guardado às 15:24" |
| Novo | `cliente-coberturas-nao-sei-{telemovel,tablet,desktop}.png` | "Não sei…" marcada, as outras desmarcadas, texto livre guardado |
| Novo | `cliente-coberturas-erro-{telemovel,tablet,desktop}.png`, `cliente-coberturas-erro-completo-{telemovel,desktop}.png` | "Não guardado" com "Tentar de novo"; a linha de estado do item e a razão do botão (página inteira) |
| Novo | `componentes-coberturas-{telemovel,desktop}.png` | Listas de Acidentes Pessoais e Saúde, a regra do "Não sei…", o texto guardado e como aparece na ficha, reabrir, estados de gravação |

## Teste de cara de IA (renders)

0 sinais. Sem widgets Material por defeito (campos, rádios, botões e listas são os do projeto); sem grelha de cartões (a única superfície nova é a margem, que é a mesa de trabalho); sem gradientes nem brilhos (os "documentos" são desenhos neutros das fixtures); sem emoji; fontes do projeto (também no PDF); sem hero; sem spinners em listas (só dentro do botão "A gerar PDF…"); copy concreta, sem "IA" nem "inteligente" em lado nenhum.
