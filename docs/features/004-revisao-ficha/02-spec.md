# 02 Spec: 004a Revisão do mediador, extração automática sem IA, ficha e exportação (PDF e Excel)

**Problema:** O mediador recebe os documentos da 003 mas lê, revê e copia os dados para a ficha à mão, por fora da app.

**Objetivo:** O mediador revê cada item, a app pré-preenche a ficha por leitura determinística dos ficheiros (sem IA nem terceiros), ele confirma ou corrige, exporta PDF e Excel e avança o pedido.

Pressupostos (gate 1, 30/11): 004a e 004b separadas; **sem modelos de IA nem chamadas a terceiros na 004a**; tipos com campos específicos: Automóvel, Multirriscos Habitação e Vida; recomendações A das decisões 1 a 6 aceites. Já existe: pedidos, etapas 1 a 4, `request_items`, ficheiros e URL assinada de 60 s (`sign-file-url`), sino, auditoria, retirada de concessão. Novo: revisão por item, ficha, extração, exportação, transições 2 para 3 e 3 para 4.

## Modelo (resumo, sem esquema)

- **Revisão de item**: "Por rever" (omissão), "Aceite", "Pedido de novo" (nota obrigatória, 1 a 500 caracteres, guardada no histórico).
- **Ficha**: campos por pedido em 3 blocos (Tomador, Seguro, Específicos do tipo), com chave estável por campo. Cada campo tem: valor, **origem**, **estado** e referência ao item/documento (e página).
  - Origem: `documento` (lido automaticamente; na UI "Lido de <documento>"), `cliente` ("Escrito pelo cliente"), `mediador` ("Editado pelo mediador"), `ia` (**reservada à 004b**, não usada).
  - Estado: `a_confirmar` (tudo o que vem de `documento` ou `cliente`) e `confirmado` (o mediador aceitou ou editou).
  - **Candidatos**: lista de valores alternativos com a sua origem. Existe quando dois documentos discordam ou quando um valor falhou a validação (3.8, 4.3). Não há "valor sugerido de IA" na 004a.
- **Extração**: corre no navegador do mediador ao abrir a revisão; o resultado grava-se na ficha como candidatos/valores (origem `documento`). Nunca sobrepõe um campo `confirmado`.
- **Perfil de seguradora**: regras de rótulo guardadas quando o mediador "ensina" (seguradora + tipo de seguro + rótulo do documento = campo da ficha). Só rótulos, nunca valores nem dados do cliente. Âmbito (escritório ou plataforma): decisão 12.
- **Coberturas**: tabela dentro da ficha (nome, capital, franquia), com nome canónico por tipo quando reconhecido, ou "Não reconhecida" (guarda o texto lido) até o mediador a associar.
- **Etapa**: 2 para 3 e 3 para 4 por ação do mediador, só por servidor.
- **Exportação**: gerada no cliente; auditoria (quem, quando, formato), sem conteúdo.
- **Métrica**: por pedido, contagens (campos preenchidos automaticamente, confirmados sem alteração, corrigidos, por tipo de documento), sem valores nem dados pessoais. Verificação no envio: avisos mostrados por tipo de aviso, "Carregar outro" vs "Enviar mesmo assim", e itens pedidos de novo pelo mediador (deve baixar), só contagens.

## User stories

1. Como mediador, quero rever cada item recebido, para decidir se serve.
   - 1.1 Dado um pedido na etapa 2 ou 3, Então vejo cada item com a resposta (texto, ou ficheiros com "Abrir" e "Descarregar", como na 003 6.3) e o estado "Por rever", "Aceite" ou "Pedido de novo".
   - 1.2 Dado "Aceitar", Então o item passa a "Aceite" e posso desfazer ("Voltar a rever") até o pedido ser "enviado às seguradoras".
   - 1.3 Dado "Pedir de novo", Então o motivo é obrigatório (vazio ou só espaços recusado: "Escreva o motivo para o cliente").
   - 1.4 Dado um pedido na etapa 1, Então não há revisão nem ficha: vejo só o progresso (003 6.5).
   - 1.5 Dado "Aceitar tudo", Então aceita só os itens "Por rever" com resposta, com confirmação ("Aceitar n itens?").

2. Como cliente, quero ser avisado logo ao carregar um documento se não se lê ou não é o pedido, e saber o que tenho de enviar de novo e porquê, para acertar à primeira e corrigir depressa.
   - 2.1 Dado itens "Pedido de novo", Quando o mediador confirma, Então o cliente recebe 1 notificação no sino ("<Escritório> pediu de novo n itens"), sem a nota nem dados de saúde no texto.
   - 2.2 Dado o pedido do cliente, Então só os itens pedidos de novo voltam a ser editáveis, com a nota do mediador visível e o estado "Por enviar de novo"; os restantes ficam em leitura.
   - 2.3 Dado o cliente que volta a responder e carrega "Enviar ao escritório", Então valida-se que todos os itens reabertos têm resposta nova; o item volta a "Por rever", o mediador recebe 1 notificação e a nota anterior fica no histórico.
   - 2.4 Dado a nova resposta, Então a anterior deixa de ser acessível ao mediador (regras da 003 de apagar do Storage); a nota fica.
   - 2.5 Dado itens reabertos, Então a etapa continua "Documentos enviados" (decisão 2) e o cliente vê "O escritório pediu de novo n itens".
   - 2.6 **Verificação no envio (altera o upload da 003, etapa 1 e itens reabertos).** Dado um ficheiro escolhido num item Documento, Então a app verifica-o no navegador do cliente, com o mesmo motor de leitura da revisão (4.x), antes de o enviar; mostra "A verificar…" no ficheiro sem bloquear o resto do ecrã; nada sai do navegador e não se guarda o resultado, só o aviso (e a marca de 2.12). **Regra geral (decisão 16, C): só se pode enviar um documento correto.** Defeito **certo** bloqueia; defeito **em dúvida** só avisa; verificação que não correu nunca bloqueia.
   - 2.7 Dado uma imagem, Então verifica-se **antes da compressão da 003** (por ordem de custo): imagem em branco e resolução abaixo de um **mínimo absoluto** (lado maior < 600 px) **bloqueiam**; desfocada (variância do Laplaciano abaixo de um limiar), muito escura ou clara (luminância média fora de intervalo) e, se detetável sem custo, documento cortado só **avisam** ("A foto está desfocada / escura / parece cortada. Quer carregar uma foto melhor?"). Limiares do bloqueio e do aviso fixados no spike com fotos de telemóvel; o bloqueio exige ~0 falsos positivos.
   - 2.8 Dado um PDF, Então: protegido por palavra-passe, corrompido e página em branco **bloqueiam** ("O PDF está protegido por palavra-passe. Retire a proteção e carregue de novo"); sem camada de texto só **avisa** ("PDF digitalizado: confirme que se lê bem"). PDF digitalizado: renderiza-se a página para imagem e aplicam-se as verificações de imagem (2.7) e, para o CC, o OCR (2.10).
   - 2.9 Dado um PDF com texto, Então o tipo do documento reconhece-se pelo texto (4.24) e compara-se com o item; se o reconhece com confiança **alta** como **outro** tipo de documento conhecido (ex.: pediu-se o CC e veio uma caderneta predial), **bloqueia**: "Isto parece ser <outro documento>, e é pedido <documento pedido>". Tipo não reconhecido: só avisa, ou nada se o tipo do item não tem reconhecimento fiável (nunca "não parece" sem confiança).
   - 2.10 Dado uma imagem do CC (item CC ou CC do tomador), Então deteta-se a MRZ (verso) ou o texto típico da frente; com a MRZ lida e **validada pelos dígitos de controlo** e a data de validade passada, **bloqueia** ("O Cartão de Cidadão está fora de validade"); se se reconheceu com certeza só um lado e falta o outro **em todos os ficheiros do item**, **bloqueia** ("Falta o verso" ou "Falta a frente"); MRZ não lida ou lado incerto só **avisa**. Aceita-se: foto da frente e outra do verso; **uma só foto com os dois lados** (deteta os dois na mesma imagem); PDF, digital ou digitalizado, com um ou dois lados por página.
   - 2.11 Dado um **aviso** (dúvida), Então o ficheiro mostra o aviso em PT-PT simples ("Quer carregar uma foto melhor?") com "Carregar outra" como ação principal e "Enviar assim" como secundária. Dado um **bloqueio** (defeito certo), Então o ficheiro não é enviado, diz o motivo e o que fazer, **sem "Enviar assim"**, e oferece a saída discreta "Acha que está correto? Fale com o seu mediador" com os contactos do escritório. Sem avisos nem bloqueios, o envio segue como na 003.
   - 2.12 Dado "Enviar assim", Então o item fica marcado "Enviado com aviso" (tipo de aviso, sem valores nem texto lido); o mediador vê "Enviado com aviso: pode não ser o documento pedido" (ou o aviso respetivo) e a marca desaparece se o cliente substituir o ficheiro. Nos bloqueios não há marca (o ficheiro não segue).
   - 2.13 Dado um telemóvel, Então as verificações de imagem e de PDF (2.7, 2.8) ficam prontas em menos de 2 s; o reconhecimento por OCR (2.9 e 2.10 em imagens) só corre se o spike medir menos de ~8 s num CPU de telemóvel emulado; senão, nas imagens ficam só 2.7 e a deteção do lado do CC pela MRZ, quando for rápida (< 3 s), e o resto não é verificado nem avisado.
   - 2.14 Dado uma verificação que falha, expira ou demora mais de 15 s, (ou OCR indisponível, telemóvel lento), Então cancela-se em silêncio, o ficheiro segue **sem aviso nem bloqueio** e o mediador revê como hoje. Só bloqueiam as verificações que terminaram com defeito certo.
   - 2.15 Dado o conjunto de teste sintético (nunca dados reais: desfocados, escuros, pequenos, protegidos, corrompidos, em branco, CC sem verso, CC fora de validade, documento de outro tipo, **foto com frente e verso, PDF digitalizado de CC, .docx com imagens**, e bons), Então cada caso dá o resultado esperado (bloqueio, aviso ou nada); nos bons **0 avisos e 0 bloqueios**; meta: ≥ 90% dos defeitos detetados e **0 bloqueios indevidos**, medido no teste automático e no spike.
   - 2.16 Dado um ficheiro Word, Então: `.docx` é lido no navegador, extraem-se as imagens embebidas (`word/media/*`) e o texto, e envia-se **cada imagem como JPG** (comprimida como na 003, 2.3) em vez do .docx; o cliente vê "Convertido de Word: 2 imagens"; as verificações 2.7 a 2.10 aplicam-se às imagens extraídas. `.docx` sem imagens ou ilegível: "Não encontrámos imagens neste Word. Guarde como PDF e carregue de novo". `.doc` antigo: "Guarde como PDF ou .docx e volte a carregar". O Storage continua a receber só PDF/JPEG/PNG (003 2.9 inalterado).
   - 2.17 Dado a métrica de verificação, Então contam-se por tipo de aviso e **por motivo de bloqueio**, "Carregar outra" vs "Enviar assim" vs "Falar com o mediador", para afinar limiares, sem dados pessoais.

3. Como mediador, quero ver e completar a ficha, saber de onde vem cada valor e o que falta, para a exportar com confiança.
   - 3.1 Dado um pedido na etapa 2 ou 3, Então vejo a ficha com os campos genéricos e os do tipo, cada campo com o valor, a origem ("Lido de <documento>", "Escrito pelo cliente", "Editado pelo mediador") e o estado "A confirmar" ou "Confirmado".
   - 3.2 Dado um campo, Quando escrevo, Então guarda-se sozinho (1 s sem escrever, "Guardado"), origem "Editado pelo mediador", estado "Confirmado"; limite 500 caracteres (1000 nas observações).
   - 3.3 Dado um campo "A confirmar", Quando carrego "Confirmar", Então passa a "Confirmado"; existe "Confirmar todos" por bloco, com contagem ("Confirmar 7 campos?"), que **não** confirma campos em conflito nem campos sem valor. Os campos lidos automaticamente só se confirmam em bloco na revisão final (4.19).
   - 3.4 Dado um campo com origem documento, Então "Ver documento" abre-o ao lado (desktop) ou em ecrã seguinte (telemóvel).
   - 3.5 Dado os itens Dado do cliente (texto livre, 003 3.1), Então cada um que corresponda a um campo da ficha (ex.: Morada, Profissão, Prazo, Capital seguro) copia o texto tal como está para esse campo, origem "Escrito pelo cliente", "A confirmar"; sem interpretação do texto. Itens sem campo correspondente aparecem em "Observações do cliente".
   - 3.6 Dado campos com formato (NIF 9 dígitos com dígito de controlo, datas dd/mm/aaaa, euros, ano), Então valida-se ao sair do campo com erro em PT-PT ("O NIF não é válido"); um valor inválido guarda-se mas conta como "em falta" na exportação.
   - 3.7 Dado a ficha, Então o topo mostra "n de N campos obrigatórios confirmados" e "O que falta" com ligação a cada campo; entram campos obrigatórios vazios, "A confirmar", em conflito, e itens não "Aceite". Tudo certo: "Ficha completa".
   - 3.8 Dado dois documentos com valores diferentes no mesmo campo, Então o campo fica "Em conflito" sem valor escolhido, mostra os dois valores com o documento de cada um e deixa escolher um (ou escrever outro); só então fica "Confirmado".
   - 3.9 Dado a concessão retirada a meio, Então a ficha deixa de abrir ("Sem acesso") e o que não foi gravado perde-se sem aviso do motivo.

4. Como mediador, quero que a app leia os documentos e pré-preencha a ficha, para não copiar à mão.
   - 4.1 Dado que abro a revisão de um pedido, Então a app lê, em segundo plano, cada ficheiro suportado ainda não lido; a revisão e a ficha ficam utilizáveis desde o início (a extração nunca bloqueia) e cada documento mostra "A ler", "Lido (n campos)" ou "Não foi possível ler este documento".
   - 4.2 Dado um documento do tipo suportado (tabela de documentos × campos abaixo), Então extrai-se exatamente a lista de campos dessa tabela, com origem "Lido de <documento>", estado "A confirmar" e, se existir, a página.
   - 4.3 Dado um valor extraído que falha a validação (checksum do NIF, mod 97 do IBAN, formato da matrícula portuguesa, data impossível ou fora do plausível, dígitos de controlo da MRZ), Então **não preenche** o campo: fica como candidato "Valor lido: <x> (inválido)" e o campo continua vazio.
   - 4.4 Dado um campo já "Confirmado" ou editado pelo mediador, Então a extração não o altera; passa a candidato se o valor for diferente.
   - 4.5 Dado um documento não legível (sem camada de texto, protegido, formato inesperado, ficheiro corrompido), Então "Não foi possível ler este documento", a ficha segue manual, nenhum campo é alterado e o resto da revisão funciona.
   - 4.6 Dado um PDF de 10 MB, Então a leitura termina em menos de 10 s num portátil de gama média (mede-se no qa) e não bloqueia a interface (sem congelar o scroll).
   - 4.7 Dado os mesmos ficheiros, Então reabrir a revisão não repete a leitura (resultado guardado); existe "Ler de novo" por documento.
   - 4.8 Dado a extração, Então nenhum dado do ficheiro sai do navegador do mediador nem do Supabase (sem pedidos a terceiros, verificado no qa pelo registo de rede).
   - 4.9 Dado o conjunto de ficheiros de teste (anonimizados ou sintéticos, sem dados reais, em `test/fixtures/`), Então para cada tipo de documento suportado, o teste automático verifica campo a campo os valores esperados; meta: 100% nos sintéticos; nos documentos reais anonimizados, ≥ 90% dos campos da tabela certos (medido na amostra do Henrique).
   - 4.10 Dado a ficha de um pedido, Então são registadas as contagens da métrica (preenchidos automaticamente, confirmados sem alteração, corrigidos), por tipo de documento, sem valores nem nomes; o admin só lê o agregado.
   - 4.11 Dado imagens e digitalizações, Então só se lê por OCR o CC (decisão 8) e, se o spike o provar, a matrícula; tudo o resto, incluindo CP digitalizadas ou fotografadas, fica manual com a mensagem de 4.5.
   - 4.18 Dado o CC em foto, digitalização ou PDF, Então a app lê MRZ (verso) e texto de frente e verso, em dois ficheiros ou num só (reconhece o lado pela MRZ ou pelo texto); a MRZ valida-se pelos dígitos de controlo e é a fonte de nome, datas e n.º do documento. O texto da frente cruza-se com ela: se nome ou datas não baterem, o campo fica "A confirmar" com os dois valores visíveis (3.8); nunca se escolhe um sozinho. Não se lê a filiação.
   - 4.19 Dado campos lidos automaticamente, Então existe a **revisão final** obrigatória antes de exportar: os campos lidos aparecem destacados com origem e, quando vêm de imagem, o recorte do documento ao lado; o mediador confirma por campo ou com "Confirmar todos os lidos" (que exclui conflitos e vazios). Campos sem validação possível (n.º de utente, n.º de SS) têm também de ser confirmados.
   - 4.20 Dado imagem rodada, Então endireita-se pela MRZ se for possível (decisão 15); se a MRZ não for lida, aparece "Foto ilegível" com "Pedir de novo" já com esse motivo preenchido.
   - 4.21 Dado o conjunto de teste sintético (CC de espécime ou gerado, **nunca dados reais**), Então a MRZ é lida e validada em ≥ 85% de 20 imagens (decidido no gate 1) e menos de 20 s por imagem, com relatório por imagem (qualidade, rotação, resultado, tempo). Se o spike não o cumprir, o CC fica manual na 004a (decisão 8) e este critério passa a "não aplicável".
   - 4.23 Dado itens de saúde (exames e relatórios médicos, questionário clínico), Então a app **nunca os lê**: não se executa extração nem OCR e o documento mostra "Documento de saúde: não é lido pela app" (minimização de dados, RGPD); a ficha de saúde fica manual.
   - 4.25 Dado a carta de condução e o DUA em foto (OCR), Então cada um só entra na 004a se o spike medir, no conjunto sintético desse documento, campos-chave certos em ≥ 80% e < 5% de campos errados (lidos com valor diferente do real); passa só um dos dois, só esse entra, e o outro fica manual com a mensagem de 4.5, sem mudar a spec. Quando entram: valores sempre "A confirmar" com o recorte; se nome ou data de nascimento da carta não baterem com a MRZ do CC, conflito visível (3.8); VIN inválido (não 17 caracteres, ou com I, O, Q) não preenche o campo (4.3).
   - 4.24 Dado um documento da tabela, Então o tipo reconhece-se pelo texto do próprio ficheiro e não pelo item onde foi carregado (um item livre acrescentado pelo mediador também é lido); documento de tipo desconhecido segue 4.5.
   - 4.22 Dado o OCR, Então corre só em memória no navegador: não se guarda texto bruto do OCR nem recortes, só os valores na ficha e a caixa (página e coordenadas) para redesenhar o recorte ao abrir o ficheiro; a memória é libertada ao fechar a revisão (verificado no qa).
   - 4.12 Dado as condições particulares (CP) de qualquer seguradora em PDF com texto, Então a camada genérica lê pares rótulo-valor com um **dicionário de rótulos por campo**, comum a todas as seguradoras (ex.: "Capital Edifício", "Capital do Imóvel", "Valor do Edifício" para capital do edifício; "Prémio Total", "Prémio Anual" para prémio), e normaliza valores (€ e espaços, milhares com ponto, decimais com vírgula, datas dd/mm/aaaa e aaaa-mm-dd). Campos: seguradora, n.º da apólice, tomador, datas de início e fim, prémio, capitais, coberturas, franquias e o objeto (veículo ou imóvel).
   - 4.13 Dado as CP, Então a seguradora identifica-se pelo texto (nome ou NIF da seguradora no PDF) e mostra-se "Seguradora: <nome>"; não identificada, mostra "Seguradora não reconhecida" e usa só a camada genérica.
   - 4.14 Dado a tabela de coberturas (Automóvel, Multirriscos Habitação, Vida), Então cada linha lida com nome numa **lista canónica por tipo** (por sinónimos) fica com o nome canónico, capital e franquia; a que não reconhece fica "Não reconhecida, associar" com o texto lido, e o mediador escolhe a cobertura canónica ou "Ignorar". Valores sem rótulo reconhecível não se atribuem a nenhum campo.
   - 4.15 Dado que o mediador corrige ou associa um valor ou cobertura lida de CP de uma seguradora conhecida, Quando carrega "Guardar para esta seguradora", Então grava-se a regra (rótulo do documento, campo ou cobertura canónica, tipo de seguro, seguradora) sem qualquer valor, e o mediador vê a regra criada ("Na <seguradora>, 'X' é <campo>") e pode apagá-la.
   - 4.16 Dado um perfil guardado, Quando abro outro documento da mesma seguradora e tipo, Então os campos que a regra cobre saem preenchidos certos (sem nova correção) e marcados "Lido de <documento>"; no conjunto de teste isto verifica-se com um 1.º documento corrigido e um 2.º do mesmo layout.
   - 4.17 Dado o conjunto de teste de CP, Então o relatório automático indica, por seguradora, a % dos campos-chave (seguradora, n.º da apólice, datas, prémio, capital principal) lidos certos antes e depois de ensinar o perfil; meta: ≥ 80% só com o dicionário e 100% depois do perfil, nas seguradoras do conjunto. Sem CP reais anonimizadas, usam-se sintéticas e a cobertura real **não fica provada**.

5. Como mediador, quero exportar a ficha em PDF e Excel, para a introduzir nas plataformas das seguradoras.
   - 5.1 Dado a ficha, Quando carrego "Exportar PDF" ou "Exportar Excel", Então descarrega-se um ficheiro `<tipo>-<data>.pdf|.xlsx` (sem nome do cliente no nome do ficheiro).
   - 5.2 Dado campos **lidos automaticamente** (origem documento) ainda "A confirmar", Então "Exportar PDF/Excel" fica bloqueado com "Confirme os n campos lidos" e leva à revisão final (4.19); o servidor recusa registar a exportação nesse caso.
   - 5.3a Dado os restantes pontos por resolver (obrigatórios em falta, em conflito, itens por rever), Então aparece "A ficha tem n pontos por resolver. Exportar mesmo assim?" e, se confirmo, esses campos saem marcados "Em falta" ou "Em conflito".
   - 5.3 Dado o PDF, Então tem: cabeçalho (tipo, escritório, data), os 3 blocos com rótulo, valor e origem em letra pequena, lista "Documentos recebidos" (nome, data, estado) e nota de pontos por resolver; A4, texto selecionável, 1 a 3 páginas num pedido típico.
   - 5.4 Dado o Excel (.xlsx), Então tem a folha "Ficha" (Bloco, Campo, Valor, Origem, Estado) e a folha "Documentos"; NIF e telefone como texto (sem perder zeros), euros como número com formato, datas como data.
   - 5.5 Dado uma célula que começa por `=`, `+`, `-` ou `@`, Então é escrita como texto literal (sem injeção de fórmulas).
   - 5.6 Dado a exportação, Então regista-se auditoria (quem, quando, formato, n.º de pontos por resolver), só INSERT; o pedido mostra "Exportado em <data>" sem alterar a etapa. O servidor recalcula os pontos por resolver antes de registar.
   - 5.7 Dado texto longo e caracteres como `ç`, `ã`, `€`, `º`, Então quebram linha sem cortar e aparecem corretos nos dois ficheiros.

6. Como mediador, quero avançar o pedido, para o cliente saber em que ponto está.
   - 6.1 Dado a etapa 2 com todos os itens "Aceite" ou cobertos por condições particulares, Quando carrego "Passar a em análise", Então a etapa passa a 3 (atómico, servidor); com itens por rever, "Faltam n itens por rever".
   - 6.2 Dado a etapa 3 e uma exportação feita, Quando carrego "Marcar como enviado às seguradoras", Então passa a 4 com confirmação; sem exportação, desativado com "Exporte a ficha primeiro".
   - 6.3 Dado a etapa 4, Então a ficha e os itens ficam em leitura e a exportação continua possível; não há recuo de etapa (decisão 3).
   - 6.4 Dado cada passagem, Então o cliente recebe 1 notificação ("O seu pedido de <tipo> está em análise" / "foi enviado às seguradoras") e a etapa muda na sua lista; auditoria (quem, quando, de, para).
   - 6.5 Dado a lista de Clientes, Então a "etapa mais avançada" e as etiquetas refletem as etapas 3 e 4.
   - 6.6 Dado dois mediadores a agir em simultâneo, Então o segundo vê "O pedido já mudou de estado" e a vista recarrega, sem duplicados.

## Extração: documentos × campos (versão mínima)

Fonte por ordem de fiabilidade: (a) texto do cliente nos itens Dado (3.5, sem leitura de estrutura); (b) PDFs digitais com camada de texto, regras por tipo de documento; (c) OCR local no navegador, requisito para o CC (MRZ como fonte de confiança) e condicionado ao spike para a matrícula (decisão 8). Os formatos exatos (regras, regex) só se fecham com amostras reais ou anonimizadas do Henrique; esta tabela é o compromisso de âmbito.

| Documento | Formato lido | Campos extraídos | Validação | Entra na 004a? (Sim / Depois / Manual) |
| --- | --- | --- | --- | --- |
| Cartão de Cidadão, formatos aceites: foto da frente + foto do verso; **uma foto com os dois lados**; PDF (digital ou digitalizado, 1 ou 2 lados por página: digitalizado renderiza-se para imagem e faz OCR); `.docx` com imagens (convertido no cliente, 2.16) | Segue as 3 linhas do CC abaixo | (ver abaixo) | (ver abaixo) | Sim |
| Cartão de Cidadão (PDF digital da autenticação.gov, se o cliente o tiver) | PDF com texto | nome completo, NIF, data de nascimento, n.º do documento, validade | checksum NIF, datas | Sim |
| Cartão de Cidadão, **verso** (foto/digitalização; fonte obrigatória) | OCR local: MRZ (fonte de confiança) e texto | MRZ: nome, n.º do documento, data de nascimento, validade, sexo, nacionalidade; texto: NIF, n.º de Segurança Social, n.º de utente de saúde | dígitos de controlo da MRZ; NIF por checksum; SS e utente sem validação, sempre "A confirmar" | Sim (requisito); sujeito ao critério do spike (decisão 8) |
| Cartão de Cidadão, **frente** (foto/digitalização) | OCR local, cruzado com a MRZ | nome(s) e apelido(s), sexo, nacionalidade, data de nascimento, n.º do documento, validade | igualdade com a MRZ; se nome ou datas não baterem, fica "A confirmar" com o conflito visível | Sim (requisito) |
| Caderneta predial (PDF das Finanças) | PDF com texto | morada do imóvel, área (m²), ano de construção, n.º do artigo matricial | área e ano plausíveis | Sim (Multirriscos Habitação) |
| DUA / certificado de matrícula (PDF) | PDF com texto | matrícula, marca, modelo, data da matrícula | formato da matrícula PT, datas | Sim (Automóvel) |
| Filiação (nome dos pais) do CC | n/a | nenhum | n/a | Não: não serve para a ficha (minimização de dados) |
| Condições particulares da apólice atual (PDF com texto, qualquer seguradora) | Dicionário de rótulos + perfil da seguradora (4.12 a 4.16) | seguradora, n.º da apólice, datas de início e fim, prémio; Automóvel: marca, modelo, matrícula, capitais, coberturas e franquias; Multirriscos: morada, capital edifício e recheio, coberturas e franquias; Vida: capital seguro, prazo, coberturas | datas, euros, matrícula PT, soma de prémio não validada | Sim, é fonte principal (versão mínima: campos-chave e coberturas canónicas) |
| **Automóvel** · Declaração de tempo de seguro / sinistralidade da seguradora anterior (PDF com texto) | Dicionário + perfil da seguradora (como as CP) | seguradora, anos sem sinistros, n.º de sinistros com culpa, data de emissão | datas, inteiros plausíveis | **Sim**: dá o bónus e vem em PDF; só se houver amostras, senão Depois |
| Automóvel · Carta de condução (foto, formato UE com campos numerados 4a, 4b, 5, 9; verso com a tabela de categorias) | OCR no navegador do mediador | nome, data de nascimento, n.º da carta, validade; data da 1.ª emissão da categoria B (verso, coluna 10 da tabela de categorias) | datas plausíveis; nome e data de nascimento cruzados com a MRZ do CC (se não baterem, conflito visível); sem checksum próprio | **Sim, se o spike passar** (decisão 9); senão manual |
| Automóvel · DUA / certificado de matrícula em foto | OCR no navegador do mediador | matrícula, marca, modelo, data da matrícula, VIN | formato da matrícula PT; VIN com 17 caracteres sem I, O nem Q; datas plausíveis | **Sim, se o spike passar** (decisão 9); senão manual |

Fotos de carta e DUA (OCR): valores sempre "A confirmar" com o recorte (4.19); a verificação no envio do cliente não os bloqueia (só 2.7 e 2.8).
| Automóvel · Carta verde / certificado internacional (PDF) | PDF com texto | seguradora, apólice, validade, matrícula | datas, matrícula PT | **Depois**: repete o que as CP já dão |
| Habitação · Certidão permanente do registo predial (PDF com texto) | Regras por rótulo (estrutura semifixa, texto longo) | descrição, artigo, ónus/hipoteca, credor | n/a | **Depois**: parte útil (ónus e credor) é texto livre difícil de fixar; manual agora |
| Habitação · Licença de utilização | PDF (muito variável por câmara) | ano, área | plausibilidade | **Depois**: a caderneta já dá ano e área |
| Habitação/Vida · Declaração do banco (capital em dívida, credor hipotecário) | PDF por banco | capital em dívida, credor | euros | **Depois**: um perfil por banco; reutiliza o mecanismo dos perfis |
| Vida · FINE, simulação ou contrato de mútuo | PDF por banco | banco, capital, prazo, taxa, n.º de titulares | euros, meses, inteiros | **Depois** (004c ou 004b): alto valor para Vida Habitação mas layouts por banco; manual agora (itens Dado do cliente) |
| Comum · Comprovativo de IBAN | PDF com texto | IBAN, titular, banco | mod 97 | **Depois**: a ficha da 004a não tem IBAN; só faz falta com débito direto |
| Comum · Certidão de domicílio fiscal / comprovativo de morada (Finanças) | PDF com texto, estrutura fixa | morada, NIF | checksum NIF | **Sim** se houver amostra: o CC atual não traz morada e a morada é campo obrigatório |
| Comum · Recibo de prémio da apólice atual | PDF por seguradora | prémio, fracionamento | euros | **Depois**: o prémio já vem das CP; o fracionamento é opcional |
| Recibos de vencimento, plantas, orçamentos, caderno de encargos | n/a | nenhum | n/a | **Manual** |
| **Questionário clínico, exames e relatórios médicos** | n/a | **nenhum, nunca lidos** (4.23) | n/a | **Manual, sempre**: dados de saúde, minimização RGPD |

Os "Sim" são todos PDFs com texto de estrutura fixa ou por seguradora (perfis), de forma a manter a 004a realista; o OCR fica no CC. Um "Sim" sem amostras reais passa a "Depois". A leitura reconhece o tipo pelo texto (4.24), por isso os "Depois" ganham-se acrescentando regras sem mexer no modelo.

Fora das CP, capitais, coberturas, franquias, profissão, prazo e saúde **não** se extraem: vêm do cliente (3.5) ou do mediador. Dependência do Henrique: **CP reais anonimizadas de pelo menos 4 a 5 seguradoras por tipo** (Automóvel, Multirriscos, Vida; ex.: Fidelidade, Allianz, Tranquilidade, Ageas, Generali) para construir o dicionário e os testes; sem elas só há sintéticos.

## Campos da ficha

Genéricos (todos os tipos): **Tomador**: nome completo*, sexo, nacionalidade, NIF*, data de nascimento*, morada*, n.º do documento de identificação, validade, n.º de Segurança Social, n.º de utente de saúde, email, telefone. **Seguro**: tipo, data de início pretendida, apólice atual (seguradora, n.º, início, fim, prémio), tabela de coberturas (nome, capital, franquia), observações. (* obrigatório)

Específicos:
- **Automóvel**: matrícula*, VIN (17 caracteres), marca e modelo*, data da matrícula*, n.º e data da carta de condução* (e data da 1.ª emissão da categoria B), anos sem sinistros e sinistros com culpa (da declaração da seguradora anterior), coberturas pretendidas*, franquias (danos próprios), condutor diferente do tomador (sim/não; nome, data de nascimento, n.º de carta).
- **Multirriscos Habitação**: morada do risco* (se diferente), área em m²*, n.º de assoalhadas, n.º de WC, ano de construção*, ano das obras, capital do edifício*, capital do recheio*.
- **Vida**: capital seguro ou em dívida*, profissão*, prazo (anos)*, fumador (sim/não), nota de saúde (só texto do mediador, não obrigatória).

Os outros 10 tipos: só os genéricos mais "Dados do pedido" (um campo por item Dado do catálogo, rótulo do catálogo).

## Fora de âmbito

- IA, LLM, sugestões "inteligentes", análise por IA, qualquer chamada a terceiros (004b).
- Verificação de autenticidade, fraude, adulteração ou identidade (a verificação no envio só avalia legibilidade e tipo); bloquear por dúvida (só defeitos certos bloqueiam, decisão 16); verificação no servidor; `.doc` antigo, `.odt` e outros formatos de texto (recusados com mensagem).
- Comparar propostas ou apólices (006; a tabela de coberturas canónica prepara-o); perfis partilhados entre escritórios (decisão 12);
- OCR geral de imagens e digitalizações (o OCR do CC é a exceção, 4.18); filiação do CC; leitura de carta de condução, recibos, plantas, exames; interpretar texto livre do cliente.
- Templates por escritório ou da plataforma, mapeamento por seguradora (fase 2); catálogo do admin.
- Campos específicos dos outros 10 tipos; campos configuráveis.
- Pré-visualização do PDF exportado na app; envio da ficha por email; histórico de versões da ficha.
- Editar itens do pedido, comentários livres, chat; recuar etapa; propostas (006).

## Estados a cobrir

| Estado | Comportamento |
| --- | --- |
| Vazio | Pedido sem respostas: "Ainda sem respostas"; ficha sem valores: campos vazios "Em falta"; "O que falta" vazio: "Ficha completa"; documento sem campos lidos: "Lido (0 campos)". |
| A carregar | Skeleton nos itens e na ficha; cliente: "A verificar…" por ficheiro, sem bloquear o ecrã; por documento "A ler"; "A gerar PDF/Excel" com botão bloqueado; "A preparar" ao abrir ficheiro; botões de etapa com indicador. |
| Erro | PT-PT formal, "Tentar novamente", sem perder o escrito: falha ao guardar ("Não guardado"), ao exportar, ao pedir de novo (nada muda), conflito de etapa (6.6), URL expirada ("Abrir de novo"), leitura falhada (4.5, nunca bloqueia); verificação do cliente falhada ou lenta: sem aviso nem bloqueio e envio livre (2.14); **bloqueio** de um ficheiro: motivo, o que fazer e "Fale com o seu mediador", sem perder os restantes ficheiros do item (2.11); `.docx` sem imagens ou `.doc` (2.16). |
| Offline | Aviso visível; ficha editável com "Por guardar" que grava ao voltar a ligação; extração de ficheiros já descarregados pode terminar, mas gravar, aceitar, pedir de novo, exportar e mudar etapa ficam bloqueados; nunca mostrar guardado o que o servidor não confirmou; cliente offline: a verificação funciona (é local), o envio segue as regras da 003. |
| Sem permissão | Outro escritório ou concessão retirada: "Sem acesso", sem revelar existência nem motivo (D1 da 002); admin e anónimo: 0 linhas; cliente: sem ficha; etapa 1: sem revisão nem ficha. |
| Conteúdo longo | Nomes de ficheiro truncados; notas e observações com quebra de linha; ficha longa com scroll e "O que falta" sempre acessível; PDF e Excel sem cortar texto. |
| Responsivo | Telemóvel, tablet e desktop: revisão e ficha em ecrãs sequenciais no telemóvel, documento ao lado da ficha no desktop; a extração funciona nos três (mais lenta no telemóvel, nunca bloqueante); cliente no telemóvel: avisos e bloqueios legíveis num ecrã pequeno, ações "Carregar outra" e "Enviar assim" com área de toque suficiente. |

## Dados e permissões

| Dado | Lido por | Escrito por | Regra (RLS) | Novo? |
| --- | --- | --- | --- | --- |
| Revisão do item (estado, nota, autor, data) e histórico | Mediadores do escritório com concessão ativa; cliente só estado e nota do **seu** item reaberto | Mediador com concessão ativa, por função de servidor (etapa 2 ou 3) | 0 linhas para admin, anónimo, outro escritório e concessão retirada; sem DELETE | Novo |
| Ficha (campos, valor, origem, estado, candidatos, ref. documento) | Só mediadores do escritório com concessão ativa (decisão 1) | Mediador com concessão ativa, etapa 2 ou 3 (inclui o resultado da extração feita no seu navegador); servidor revalida formato dos campos validados e rejeita origem `ia` | Retirada oculta de imediato; cliente e admin sem acesso | Novo |
| Texto bruto do OCR e recortes de imagem | Ninguém (só memória do navegador do mediador durante a revisão) | n/a | Nunca se gravam em base de dados, Storage, registos ou métricas; só valores da ficha e a caixa (página, coordenadas) | Novo |
| Perfil de seguradora (rótulo, campo/cobertura canónica, seguradora, tipo) | Mediadores do escritório dono (decisão 12) | Mediador com concessão ativa **a qualquer cliente do escritório** (a regra não tem dados de cliente); servidor rejeita valores ou texto com mais de 100 caracteres | Do escritório: 0 linhas para outro escritório, admin e cliente; sem dados de clientes | Novo |
| Estado da leitura por documento (lido, n campos, erro) | Mediadores do escritório | Mediador com concessão ativa | Igual à ficha; sem valores do ficheiro | Novo |
| Métrica de extração (contagens por pedido e tipo de documento) | Mediadores (o seu pedido); admin só agregado | Servidor, a partir da ficha | Sem valores nem dados pessoais | Novo |
| Exportação (quem, quando, formato, pendentes) | Mediadores do escritório | Só servidor | Só INSERT; sem conteúdo | Novo |
| Ficheiro gerado (PDF/Excel) | O mediador que exporta | Gerado a pedido no navegador, não guardado | Sem Storage nem URL pública | Novo |
| Etapa (2 para 3, 3 para 4) | Cliente e mediadores | Só função de servidor, com transições válidas | Cliente não altera a etapa | Alteração |
| Marca "Enviado com aviso" (tipo de aviso) e contagens de verificação | Cliente (o seu item); mediadores do escritório (só da etapa 2+); admin só agregado | Cliente, junto da resposta do item, na etapa 1 ou item reaberto (aviso informativo, não é prova: o servidor não o usa para decidir) | Mesma regra da resposta da 003; sem texto lido nem valores | Alteração |
| Notificações ao cliente | Só o cliente destinatário | Só servidor | 0 linhas para outros; sem dados de saúde | Alteração |
| Auditoria (revisão, etapa, exportação) | Mediadores do escritório; cliente o que lhe diz respeito | Só servidor | Só INSERT | Alteração |

Matriz de isolamento (qa, contra a base de dados, como 001 a 003): MA com concessão ativa lê e escreve revisão, ficha e leitura do pedido de C1 em etapa 2 ou 3; recusado em etapa 1, para C3 (pendente), C4 (retirada), C2 destinado a B, MB, admin, anónimo; C1 não escreve ficha nem etapa e só lê estado e nota do seu item reaberto; origem `ia` recusada; transições inválidas ou com itens por rever recusadas. Após retirada, MA obtém 0 acessos no pedido seguinte. Uma divergência bloqueia o fecho.

## 004b (próxima, só planeada)

Âmbito previsto: **IA por cima da extração da 004a**, para o que as regras não leem (digitalizações, documentos sem estrutura, texto livre do cliente): edge function UE com Claude Haiku, chave só no servidor; análise antes de exportar (em falta, inconsistências); limites por pedido e por dia; tabela de uso (tokens, custo, sem conteúdo); modo "sem IA" por pedido. Condicionada à chave, ao parecer jurídico e à amostra real. A métrica da 004a (% automático, % corrigido) é a linha de base para comparar.

Preparado na 004a, sem migração destrutiva:
- Campo com origem (`documento`, `cliente`, `mediador`, `ia` já permitida no modelo mas recusada pelo servidor até à 004b), estado, referência ao documento e página, e candidatos.
- Chaves de campo estáveis (por tipo e campo, não o rótulo), válidas para mapear por seguradora.
- Extração por tipo de documento como módulo com interface comum (documento entra, campos com valor/página/confiança saem), para a IA ser outro módulo sem mexer na ficha.
- Contagens de métrica por tipo de documento, comparáveis campo a campo com a IA.
- A 004b acrescenta as suas próprias tabelas (uso de IA); nada na 004a as exige.

## Decisões do gate 1 (30/11)

Decididas na 1.ª parte do gate: 1 o cliente não vê a ficha; 2 a etapa fica em 2 com itens reabertos; 3 sem recuo de etapa; 4 PDF e Excel gerados no cliente; 5 tipos Automóvel, Multirriscos Habitação e Vida; 6 aceitar um documento não confirma os campos lidos dele.

**Decisões 7 a 15 (abaixo): fechadas, o Henrique aceitou a opção A em todas (30/11).** Em 8, se o spike de OCR falhar, o CC fica manual na 004a. Critério do spike: MRZ lida e validada em ≥ 85% de 20 imagens e menos de 20 s por imagem. Em 9, a tabela acima (com os "Sim / Depois / Manual") é o âmbito de leitura; a lista alargada de documentos acrescentada depois do gate segue a recomendação da tabela e o Henrique pode ajustá-la.

| Decisão | A | B | C | Recomendação |
| --- | --- | --- | --- | --- |
| 7. Onde corre a extração | No navegador do mediador ao abrir a revisão: os dados não saem do navegador nem do Supabase; sem custo de servidor; mais lenta em telemóvel e depende do PDF.js/biblioteca no web | Em edge function: resultado igual para todos e menos peso na app, mas as funções têm pouco tempo de CPU, não servem para OCR e os ficheiros passam por mais um sítio | Híbrido: PDFs digitais no servidor, OCR no navegador | A. Melhor para o RGPD e simples; B só se a medição mostrar que o navegador é lento ou falha em demasia |
| 8. OCR na 004a (requisito do Henrique: o CC é fonte obrigatória) | OCR local no navegador (tesseract.js, idioma `por`) **só para o CC** (frente e verso), com a MRZ como fonte de confiança; **spike como 1.ª tarefa técnica**; matrícula em foto só entra se o mesmo spike a provar, senão manual. Critério do spike (fechado no gate 1): MRZ lida e validada (dígitos de controlo) em ≥ 85% de 20 imagens sintéticas/espécime de qualidade razoável (foto de telemóvel, ≥ 8 MP, rotação até 15º, sem reflexos fortes) e < 20 s por imagem no portátil de gama média; campos de texto da frente ≥ 75% | OCR geral de todas as imagens e digitalizações (carta, CP digitalizadas): mais peso e erros, sem estrutura fiável | Se o spike falhar o critério: OCR no servidor próprio (contentor na UE, sem terceiros), mais custo e manutenção, ou voltar o CC a manual com verificação humana | A. A MRZ tem dígitos de controlo; o resto da frente cruza-se com ela. Se o spike falhar, o lead leva a escolha entre C e manual ao Henrique antes de implementar |
| 9. Tabela documentos × campos | A tabela acima: **Sim** = CC (PDF e OCR), caderneta predial, DUA em PDF, CP, declaração de sinistralidade e domicílio fiscal (os dois últimos só com amostras); **Sim se o spike passar** (≥ 80% certos e < 5% errados) = carta de condução e DUA em foto (OCR, 4.25); os restantes **Depois** ou **Manual**; saúde nunca | Só CC, DUA e CP, tudo o resto manual | Incluir já também carta de condução, certidão do registo predial, FINE e declaração do banco | A. Os "Sim" são PDFs de estrutura fixa ou por seguradora; carta de condução em foto, certidão, FINE e bancos têm layouts variáveis ou sem checksum e entram depois, quando houver amostras e perfis. Depende de amostras reais para fechar as regras |
| 12. Âmbito dos perfis de seguradora | Do escritório: cada escritório ensina e vê só os seus; zero risco de um escritório influenciar outro, mas cada um repete o ensino | Da plataforma, partilhados entre escritórios: aprende-se uma vez para todos, mas um perfil errado afeta todos e exige moderação (e liga ao catálogo de templates da fase 2) | Do escritório, com opção de "propor à plataforma" revista pelo admin (só rótulos) | A na 004a (isolamento simples, igual ao resto). B/C com o catálogo da fase 2, quando houver mais escritórios que justifiquem. Em qualquer opção os perfis só guardam rótulos |
| 13. Mínimo das coberturas | Lista canónica por tipo (Auto, MRH, Vida) por sinónimos; o resto "Não reconhecida, associar" (4.14) | Só capital e coberturas principais (ex.: capital edifício, responsabilidade civil), sem tabela | Ler tudo e deixar o mediador limpar | A. Alimenta os perfis e prepara a comparação (006); a lista canónica define-se com as CP reais, até lá uma lista curta provisória do designer/Henrique |
| 10. Confirmar em bloco | "Confirmar todos os lidos" na revisão final (3.3 e 4.19), excluindo conflitos e vazios | Só campo a campo | Um botão "Confirmar tudo" na ficha sem revisão final destacada | A. Poupa tempo sem confirmar à pressa: a revisão final mostra cada campo lido com origem e recorte |
| 14. Exportar com campos lidos por confirmar | A: bloqueada enquanto houver campos lidos automaticamente por confirmar (5.2) | B: exportar com aviso, campos marcados "A confirmar" | C: bloqueada só para dados de identificação (CC), aviso para o resto | A. Pedido do Henrique: verificação final humana obrigatória; campos manuais ou sem valor não bloqueiam, só o aviso de 5.2 |
| 16. Verificação no envio do cliente: bloqueia? (**decidido pelo Henrique: C**) | A: nunca bloqueia, só avisa | B: bloqueia sempre que há defeito, com falsos positivos a travar o cliente | **C: bloqueia só defeitos certos** (corrompido, protegido, em branco, abaixo de resolução mínima, CC fora de validade pela MRZ validada, CC com só um lado em todos os ficheiros, PDF com texto de outro tipo com confiança alta); avisa nas dúvidas; nunca bloqueia se a verificação não correu | C (decidida). Saída para o falso positivo: "Fale com o seu mediador". Métrica de bloqueios por motivo para afinar. Risco: um limiar mal fixado trava um cliente; o spike exige 0 bloqueios indevidos nos bons |
| 17. Formatos de upload do cliente | **A (assumida do pedido do Henrique):** além de PDF/JPG/PNG/HEIC, aceita `.docx` convertido no cliente em JPG (2.16); `.doc` recusado | B: só PDF e imagens, Word recusado com orientação | C: aceitar Word e guardá-lo tal como está | A. O mediador vê as imagens no navegador e o Storage fica só com PDF/imagens (menos dados e risco). Altera 003 2.1: o seletor passa a incluir .docx; **registar a diferença na spec da 003** (decisions.md) |
| 15. Foto rodada ou ilegível | A: endireitar pela MRZ se for barato; se a MRZ não for lida, "Foto ilegível" e pedir de novo ao cliente (reaproveita 1.3) | B: só pedir de novo | C: o mediador roda a imagem manualmente na revisão | A. Mais poupança de tempo; C como apoio se o spike mostrar muitas fotos rodadas |
| 11. Valor que falha a validação | Fica só como candidato, campo vazio (4.3) | Preenche o campo marcado "inválido" | Descarta sem mostrar | A. Evita um NIF errado passar despercebido, mas o mediador vê o que foi lido |
