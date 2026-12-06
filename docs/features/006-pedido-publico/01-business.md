# 01 Negócio: 006 Pedido público com ofertas

Avaliação a 2026-12-03. Entradas: `context.md`, `roadmap.md` (revisão de 03/12), `research/08-juridico.md`, `research/02-receita-concorrentes.md`, `005-pedidos-cliente/01-business.md`, `decisions.md` e o catálogo da 002 (`supabase/migrations/20261127120000_002_requests.sql`, linhas 330 a 434).

Pesquisa web: 2 pesquisas, inconclusivas (ver fim). Nenhuma decisão aqui depende delas; as dúvidas legais vão para o jurista.

## Objetivo de negócio

Dar ao cliente que **não tem relação com nenhum escritório da plataforma** uma razão para entrar: lança um pedido, recebe ofertas indicativas, compara e só então decide a quem entrega os dados. Dá aos escritórios um canal de clientes novos, sem cobrança por lead nem comissão. É o primeiro passo que traz valor a **mais do que um escritório**, e é o que justifica a plataforma como rede e não só como ferramenta do Henrique.

Duas coisas que esta feature **não** resolve e que o Henrique tem de ter presentes:

1. **Procura.** Um pedido público só existe se alguém o lançar. Hoje não há canal de aquisição de clientes (nem site, nem domínio, nem orçamento). A feature constrói a "montra" e o mercado, não traz o tráfego. Sem tráfego, é um mercado vazio.
2. **Oferta.** Com um só escritório (o do Henrique, fase A), o cliente nunca compara nada. O valor "comparar" só se testa com 3 escritórios ou mais na mesma zona, ou seja, na fase B.

## O que já existe (lido no código e nas decisões)

- `insurance_types` (13 tipos) e `insurance_type_items` (itens por tipo, marcados `D` documento ou `I` informação) na 002. Os itens `I` são a base natural do resumo. Hoje são texto livre por item, não campos estruturados com faixas: **o resumo exige campos estruturados novos**, não se aproveita o que está.
- `consent_grants` (concessão do cliente a um escritório), `requests.origin = 'cliente'`, `request_recipients` e `proposals` (tabela preparada na 002, não usada). A 005a, em construção, cria o pedido do cliente a escritórios com concessão ativa. O passo "escolher e partilhar" da 006 reaproveita isso: concessão mais pedido normal no mesmo envio.
- Registo sem convite está desativado no Auth desde 26/11. A 006 reabre-o (decidido a 03/12).
- Admin só vê agregados. Mantém-se: as métricas de qualidade das ofertas têm de ser contagens, nunca conteúdo.

## 1. Resumo semi-anonimizado por tipo de seguro

Princípio: o resumo é montado a partir de **campos estruturados escolhidos pelo cliente num formulário próprio**, nunca de texto livre e nunca copiado do perfil ou dos documentos. Cada campo é uma lista de opções ou uma faixa. O cliente vê **exatamente o que vai ser publicado** antes de confirmar.

Nunca entra, em nenhum tipo: nome, email, telefone, morada, matrícula, NIF, número de CC, data de nascimento exata, fotografias, documentos, texto livre, nome de quem vai ser segurado além do tomador, qualquer dado de saúde (nem "fumador", nem "doença pré-existente").

Zona: **distrito** em todos os tipos, mais "urbano ou rural" quando o tipo precisar. Código postal de 4 dígitos e concelho ficam de fora na v1 (decisão D2): em concelhos pequenos identificam uma rua ou uma pessoa, e sozinhos já são dado pessoal quando cruzados com o resto.

| Tipo (catálogo 002) | Campos que entram e granularidade | O que nunca entra | Chega para uma oferta indicativa útil? | Pedido público? |
| --- | --- | --- | --- | --- |
| **Automóvel** | Distrito. Faixa etária do tomador (18-24, 25-29, 30-39, 40-49, 50-59, 60-69, 70+). Anos de carta (menos de 2, 2-5, 5-10, mais de 10). Marca e modelo **só de uma lista de modelos comuns**; fora da lista entra o segmento (citadino, familiar, SUV, comercial ligeiro). Ano da matrícula por faixa de 2 anos. Combustível (gasolina, gasóleo, híbrido, elétrico). Uso (particular, profissional). Garagem sim/não. Sinistros nos últimos 3 anos (0, 1, 2 ou mais). Cobertura pretendida (responsabilidade civil, +danos próprios com franquia, todos os riscos). Mês de renovação (opcional). | Matrícula, nº de chassis, nome, morada, CC, carta de condução (nº), data de nascimento exata, condutor habitual diferente do tomador (cai para o pedido completo) | **Sim, com intervalo largo (cerca de ±20%).** O preço automóvel depende muito do código postal e da idade exata; com distrito e faixas, o mediador consegue um intervalo, não um preço. É útil para o cliente comparar ordens de grandeza. | **Sim, v1** |
| **Multirriscos Habitação** | Distrito e urbano/rural. Tipo de imóvel (apartamento, moradia isolada, moradia geminada ou em banda). Área em faixas de 25 m². Ano de construção por década. Regime (proprietário, arrendatário). Capital do edifício em faixas de 25.000 €. Capital do recheio em faixas de 5.000 €. Obras recentes de canalização ou eletricidade (sim, não, há mais de 30 anos). Alarme ou segurança (sim/não). Faixa etária do tomador. | Morada do risco, caderneta predial, CC, NIF, número de assoalhadas e de WC exatos | **Sim, bem.** O prémio depende sobretudo do capital, da área e da zona, e as faixas chegam. É o melhor candidato com o automóvel. | **Sim, v1** |
| **Vida** | (Idade em faixa, capital, prazo, categoria profissional.) | Saúde, hábitos (fumador), profissão exata | **Não.** O prémio de vida depende de idade exata e saúde; sem isso o intervalo seria tão largo que engana. "Fumador" é saúde para o RGPD. | **Fora** (rever depois do parecer) |
| **Vida Habitação** | (Capital em dívida, prazo, faixa etária.) | Saúde, banco, contrato de crédito | **Não.** Mesmas razões; além disso é muitas vezes decidido pelo banco. | **Fora** |
| **Doenças Graves** | (Idade em faixa, capital.) | Saúde | **Não.** O produto existe por causa da saúde. | **Fora** |
| **Saúde** | Faixa etária de cada pessoa a incluir (máx. 5 pessoas), distrito, nível de cobertura (ambulatório, internamento, completo), sem ou com atual seguro de saúde há mais de 2 anos (carências). | Nomes, datas de nascimento, doenças | **Em parte.** O prémio de saúde depende sobretudo da idade e do plano, por isso dá indicativo. Mas a escolha é sensível (a composição familiar mais o distrito identificam) e o jurista tem de dizer se a inferência de saúde pesa. | **Onda 2**, só depois do parecer |
| **Acidentes Pessoais** | Faixa etária, categoria de risco da profissão (escritório, manual, risco elevado), coberturas. | Profissão exata | Sim, mas o prémio é baixo e nenhum escritório gasta tempo nisto. | **Fora** (baixo valor) |
| **Acidentes de Trabalho (fixo e variável)** | Distrito, divisão do CAE (2 dígitos), nº de trabalhadores em faixa, massa salarial anual em faixa. | Nome da empresa, NIF, nomes dos trabalhadores, recibos | **Sim**, e o prémio é alto e o seguro obrigatório, o que interessa aos escritórios. Pessoas coletivas não são dado pessoal em si, mas o empresário em nome individual é. Em concelhos pequenos um CAE raro identifica a empresa. | **Onda 2**, com regra de generalização |
| **Multirriscos Negócio, Responsabilidade Civil, Obras, Pets** | – | – | **Não.** Muito heterogéneos (atividade, capital, plantas, orçamentos); o indicativo seria arbitrário. Pets: prémio demasiado baixo. | **Fora** |

**Conclusão da tabela:** na v1, só **Automóvel e Multirriscos Habitação**. São os que têm mais volume, campos comparáveis e nenhum dado de saúde. O mecanismo é por tipo (`público sim/não` no catálogo), por isso abrir mais tipos é configuração e conteúdo, não código novo.

### Reidentificação

- **O risco real:** veículo raro ou moradia isolada num distrito pequeno (por exemplo Portalegre ou Bragança), mais faixa etária. Um vizinho ou um mediador local pode reconhecer a pessoa.
- **Mitigações, por ordem de custo:**
  1. Modelos só de uma lista de comuns; o resto vira segmento (grosso modo, o modelo exato só entra se o par modelo e faixa de ano existe com volume suficiente no mercado).
  2. Zona sempre no distrito. A mesma regra de generalização vale para moradia isolada em distrito pequeno: mostra-se "moradia" sem mais.
  3. Sem texto livre (impede que o cliente se identifique sem querer).
  4. Sem datas exatas nem horas: mostrar "há 2 dias" e não o instante.
  5. Os escritórios veem o resumo só depois de aderirem aos termos (não é público na web) e não podem exportá-lo nem fazer capturas automáticas (limite de leitura por escritório e por hora).
  6. Se a combinação for demasiado rara, a app avisa o cliente: "Este pedido pode ser reconhecido. Prefere pedir só a escritórios que já conhece?" e não publica.
- **Pseudonimizado não é anónimo.** A plataforma guarda o ligação ao cliente e por isso, para ela, o resumo é sempre dado pessoal. Para o escritório, é possível que não seja (depende de os meios para reidentificar serem razoáveis), mas **não se constrói assumindo isso**: trata-se como dado pessoal em todo o lado.

## 2. A oferta indicativa

**Conteúdo** (estruturado, sem texto livre além de uma nota curta):

- Escritório (nome, distrito, nº de registo ASF), para o cliente saber a quem vai dar os dados. Sem nome de mediador nem contactos.
- Seguradora.
- Prémio anual em **intervalo obrigatório** (mínimo e máximo; o máximo não pode passar de 1,35 vezes o mínimo, para impedir intervalos vazios de sentido) e equivalente mensal, sempre mostrado como "de ... a ...".
- Cobertura e franquia, escolhidas de uma lista por tipo (Automóvel: RC, danos próprios, quebra de vidros, assistência em viagem, veículo de substituição; Multirriscos: incêndio, danos por água, fenómenos sísmicos, roubo, RC familiar). Não é texto livre.
- Validade (mínimo 7 dias, máximo 30).
- Nota de até 200 caracteres. Filtro automático que recusa telefone, email, URL e "ligue-me" (para impedir que a oferta sirva para saltar a plataforma antes de o cliente decidir).
- Selo fixo, sempre visível: **"Indicativo, sujeito a confirmação com os dados completos"**. Não lhe chamar "proposta" nem "orçamento" no texto da app (a palavra proposta tem sentido jurídico em seguros).

**Quantas ofertas por pedido:** máximo de **3** (decisão D4). Razão: cada oferta custa ao mediador cerca de 10 a 20 minutos (simulação no portal da seguradora, estimativa minha, a medir). Se 5 escritórios responderem e o cliente escolher 1, gastaram-se 4 vezes o tempo em vão e eles queixam-se da plataforma. Com 3, o desperdício é limitado e o cliente tem escolha. Cada escritório faz **uma oferta por pedido**, editável uma vez. Escritórios veem "ofertas dadas: 1 de 3" mas **não veem** as ofertas dos outros (ofertas cegas), para não haver corrida ao mais baixo.

**Prazo do pedido público:** aberto a ofertas durante **5 dias**; fecha mais cedo com a 3.ª oferta. Depois o cliente tem até **14 dias** para escolher (enquanto as ofertas estiverem válidas). Sem ofertas ao fim dos 5 dias: o cliente é avisado e pode alargar a zona (distritos vizinhos) ou pedir a escritórios que já conhece.

**Escolher e confirmar:** o cliente escolhe uma oferta, lê o que vai partilhar e dá consentimento a **esse escritório** (o texto da 005a, com o nome do escritório). A plataforma cria a concessão e o pedido normal no mesmo passo. O escritório tem **3 dias úteis** para confirmar o prémio firme; se não o fizer, o cliente pode escolher outra oferta. As outras ofertas ficam visíveis até à validade.

**Quando o preço firme difere do indicativo** (é o risco de confiança número um: isco de preço baixo e depois outro valor):

- O escritório tem de registar o prémio firme e, se for **acima do máximo do intervalo**, escolher um motivo de uma lista (os dados completos diferem do resumo, histórico de sinistros, agravamento da seguradora, outro).
- O cliente vê lado a lado: "Indicativo: 380 a 450 €. Confirmado: 520 €. 16% acima do máximo."
- Se passar o máximo em mais de **10%**, o cliente recebe um aviso claro e a opção de **retirar o acesso** e voltar às outras ofertas, sem perder nada.
- A plataforma conta, por escritório, ofertas dadas, escolhas e confirmações acima do máximo. O próprio escritório vê o seu número; o admin vê só agregados e nunca o conteúdo. **Sem classificação pública na v1** (é arriscado para os mediadores e para a plataforma); com um escritório reincidente (mais de 30% das confirmações acima do máximo, depois de pelo menos 10), o Henrique fala com ele, e em último caso retira-o.

## 3. Quem vê o pedido público

- **Não "todos"; cada escritório escolhe** os tipos e os distritos em que quer receber (decisão D3). Por defeito, o distrito do escritório. Razão: um escritório de Faro não quer ver pedidos de Bragança; filtra o ruído e baixa o spam.
- O escritório tem de aderir a uma opção explícita "Receber pedidos públicos" (desligada por defeito), com os termos próprios (sem enviar contactos pela nota, sem tentar identificar o cliente, sem captura automática, ofertas honestas).
- **Dentro do escritório, todos os mediadores veem** (coerente com a partilha por escritório já decidida).
- Um escritório com o cliente bloqueado (o "Bloquear cliente" da 005) não vê mais pedidos desse cliente.
- Pedidos de clientes com mais de N recusas ou denúncias ficam limitados (ver abuso).

**Como se testa o valor com um só escritório (fase A):**

O que se consegue testar com o escritório do Henrique, e o que não:

| Pergunta | Testa-se na fase A? | Como |
| --- | --- | --- |
| Há quem lance um pedido público e preencha o resumo? | Sim | O Henrique leva 10 a 20 pessoas conhecidas (fora da sua carteira) ao formulário e mede o preenchimento |
| O cliente aceita partilhar dados depois de ver uma oferta indicativa? | Sim, em parte | Conversão da oferta única em "partilhar". Um só escritório não prova comparação |
| O mediador consegue dar um indicativo útil com estes campos? | **Sim, e é a prova mais valiosa** | Cronometrar o tempo por oferta e comparar o indicativo com o prémio firme: diferença mediana |
| O cliente prefere comparar a pedir a um escritório? | **Não** | Exige 3 escritórios na mesma zona (fase B) |
| Os escritórios aderem e respondem? | **Não** | Idem |

Dois testes baratos antes da fase B: (1) **Teste de porta falsa agora**: uma página com o formulário (2 tipos) cuja receção é o Henrique à mão, durante 30 dias, para ver quantos pedidos entram sem investir em aquisição; (2) **Fase B light**: 2 colegas de confiança na mesma zona do Henrique, com os mesmos critérios de passagem.

## 4. Versão mínima que prova valor

**Entra (v1):**
- Formulário de pedido público para **Automóvel e Multirriscos Habitação**, campos estruturados e faixas da secção 1, ecrã de pré-visualização do que será publicado.
- Registo aberto do cliente: email confirmado, Cloudflare Turnstile, limites (2 pedidos públicos abertos por tipo, 5 por 30 dias e por cliente; 5 registos por hora e por IP).
- Opção "Receber pedidos públicos" no escritório, com tipos e distritos; ecrã de pedidos públicos para o mediador com o resumo.
- Oferta indicativa estruturada (seguradora, intervalo, coberturas da lista, validade, nota filtrada), máximo 3 por pedido, cegas entre escritórios.
- Estado do cliente "À espera de ofertas", ecrã de comparação de até 3 ofertas lado a lado, com ordem de chegada por defeito (sem "melhor oferta" nem ordenar por preço na v1: neutralidade face à ASF).
- Escolher e partilhar: concessão e pedido normal criados juntos (reaproveita a 005a), o pré-preenchimento do pedido a partir do resumo, o escritório confirma o prémio firme.
- Comparação indicativo vs firme (secção 2), avisos e botão "retirar acesso" que já existe.
- "Recusar" e "Bloquear cliente" no pedido público (já decididos).
- Contadores para o Henrique (admin, só agregados): pedidos públicos, ofertas, escolhas, confirmações acima do máximo.

**Corta ou adia:**
- Vida, Vida Habitação, Doenças Graves, Acidentes Pessoais, Multirriscos Negócio, RC, Obras, Pets (secção 1). Saúde e Acidentes de Trabalho na onda 2, depois do parecer.
- Anexos PDF nas ofertas, chat entre cliente e escritório antes da escolha, notificações push (email chega; a notificação no portal já existe).
- Classificação ou avaliações públicas de escritórios, diretório e perfil público de escritório (o escritório aparece só com nome, distrito e registo ASF).
- Ordenar por preço e etiquetas "mais barata" (risco de parecer comparador e de promover isco).
- Pagamento de qualquer espécie, destaque pago de escritório, prioridade para o escritório do Henrique.
- Concelho e código postal na zona.
- Aquisição paga de tráfego (primeiro mede-se com o canal do Henrique).

**Alternativa mais barata, se o Henrique quiser provar a procura antes de construir tudo:** o teste de porta falsa da secção 3 (1 página, 2 tipos, receção manual, 30 dias). Não substitui a 006, mas diz se vale a pena o investimento em aquisição. Recomendo fazê-lo em paralelo, não em vez de.

## 5. Riscos

### RGPD
- **Quem é o responsável do resumo?** O briefing assume a plataforma como subcontratante e cada escritório como responsável. No pedido público, **é a plataforma que publica o resumo** a pedido do cliente, antes de haver escritório. Neste ponto a plataforma é provavelmente **responsável pelo tratamento** (pergunta 3 do briefing, agora mais pesada). Implicações: informação ao cliente (art. 13.º), registo de atividades, base legal própria e apagamento dos resumos ao fim do pedido.
- **Base legal para publicar o resumo:** hipótese, a confirmar: **diligências pré-contratuais a pedido do titular** (art. 6.º, n.º 1, al. b)) ou **consentimento** (al. a)) dado no ecrã de pré-visualização. Recomendo consentimento explícito e específico ("Autorizo que este resumo seja visto pelos escritórios aderentes em [distritos]"), por ser o que o jurista e o cliente entendem melhor, e que se pode retirar a qualquer momento (o pedido fecha).
- **Dados de saúde:** o desenho exclui-os de propósito. A restrição aos 2 tipos da v1 e o "nunca entra" são a principal defesa. A onda 2 (Saúde) reabre a questão do art. 9.º por inferência.
- **Retenção:** o resumo não identificado apaga-se ou fica só como agregado 30 dias depois de o pedido fechar sem escolha. O que foi escolhido passa a pedido normal, com as regras da 002.
- **Registo aberto:** a pergunta 3 (arquivo pessoal antes de partilhar) passa a ser o caso comum, não a exceção.
- Perguntas novas ao jurista (acrescentar ao briefing): (a) o resumo com faixas e distrito é dado pessoal para os escritórios? (b) a plataforma é responsável pelo tratamento do resumo? (c) qual a base legal? (d) o texto de consentimento do resumo. **Como a regra é "clientes reais só depois do parecer", isto não bloqueia a construção, mas bloqueia o lançamento.**

### ASF (pergunta 11, agora mais séria)
- A pergunta 11 do briefing já cobria o anúncio aberto. A 006 vai mais longe: **mostra ofertas de preço de vários escritórios lado a lado** e o cliente "escolhe". Isso parece mais um comparador, e a distribuição de seguros inclui "propor" e "praticar atos preparatórios" (Lei 7/2019, segundo as notas das sociedades de advogados; ver fontes). A plataforma não propõe nem aconselha, quem oferece é o escritório registado, mas **a linha é fina** e só o jurista a fecha.
- Mitigações no desenho (o jurista confirma): a oferta é do escritório (nome e registo ASF visíveis), a plataforma não classifica nem recomenda, sem ordenar por preço, sem "melhor oferta", selo "indicativo", o aconselhamento e a análise de necessidades continuam a ser do mediador depois da escolha, e sem receita ligada à escolha.
- **Cliente não identificado:** o mediador faz uma oferta sem saber quem é o cliente nem as suas necessidades. O texto deve ser "estimativa de prémio" e não "recomendação", e o mediador só aconselha no passo com dados completos. Tipos de mediador: um agente vinculado a uma seguradora só pode oferecer essa; a oferta mostra a seguradora, por isso o cliente vê.
- **Modelo de receita:** mantém-se mensalidade fixa sem lead nem comissão. **Atenção:** se mais tarde se cobrar um plano superior "com pedidos públicos", é um preço de acesso a leads. Perguntar ao jurista (pergunta 14) antes de cobrar; na fase A e no piloto é grátis.

### Abuso
- **Pedidos falsos** (para ver preços, inclusive de um escritório concorrente que se faz passar por cliente): email confirmado, Turnstile, limites por cliente e por IP, ofertas cegas entre escritórios. O espionar de preços de concorrentes não se elimina, só se encarece; incluir nos termos dos escritórios e deixar o Henrique bloquear contas.
- **Escritórios a fazer ofertas baixas só para captar:** intervalo obrigatório com amplitude máxima, comparação com o firme visível ao cliente, contagem de confirmações acima do máximo, 1 oferta por escritório, sem contactos na nota. Honestamente, **não se elimina o isco**; reduz-se e torna-se visível.
- **Spam de ofertas** (escritórios a responder a tudo para aparecerem): máximo de 3 ofertas por pedido já limita; o escritório que dê muitas ofertas sem nunca ser escolhido é só um problema dele.
- **Ataque de scraping dos resumos:** limite de leitura por escritório e por hora, sem exportação.
- **Cliente que lança pedido e nunca escolhe:** custa tempo a 3 mediadores. Limite de 2 pedidos abertos por tipo e rastreio (escritório vê um indicador "cliente já escolheu antes: sim/não" só como contagem). Sem isto, os mediadores desistem.

### Confiança dos mediadores
- **O dono da plataforma é também um escritório concorrente.** Num mercado de pedidos públicos isto é a maior objeção que um colega do Henrique vai levantar: "ele vê os meus preços e os meus clientes". Mitigações obrigatórias, a dizer ao colega antes de aderir: o admin não vê o conteúdo; o escritório do Henrique recebe os pedidos nas **mesmas regras** (mesmo limite de 3 ofertas, sem prioridade, sem ver as ofertas dos outros); o acesso de serviço à base de dados é auditado (já no briefing).
- **Tempo gasto sem retorno.** Dar o indicativo custa tempo e só 1 em 3 é escolhido, no melhor caso. Os escritórios precisam de ver, no seu painel, ofertas dadas, escolhidas e confirmadas, para decidir se compensa. Se a taxa de escolha for baixa, o canal morre por desinteresse deles.
- **Pergunta aos 3 a 5 mediadores da fase B antes de investir em aquisição:** "Dava ofertas indicativas a clientes sem os conhecer, em Automóvel e Multirriscos, se o máximo fossem 3 por pedido?"

### Custo de suporte
- Cada pedido público gera dúvidas (de clientes não identificados, que o admin não vê, e que também não vê dados). O Henrique fica sem forma de os ajudar sem o cliente ou o mediador. Mitigação: textos claros, estado sempre explícito ("À espera de ofertas, termina a 8 dez"), botão "Cancelar pedido" simples.
- Registo aberto traz contas que nunca voltam, spam de email de confirmação e pedidos de apagamento. Limites e Turnstile ajudam; um fluxo de apagar conta tem de existir (RGPD) antes de lançar.

### Custo e esforço
- **Esforço estimado: 5 em 5.** Tabelas novas (resumo público, ofertas, visibilidade por escritório e distrito), RLS nova e delicada (leitura semi-anónima por escritório sem expor o cliente), fluxo de escolha e partilha, reabertura do registo com Turnstile, expiração de pedidos (tarefa agendada), e ecrãs novos dos dois lados. É maior do que a 005a e deve ter fases com gates próprios (sugestão: 006a registo aberto e resumo, 006b ofertas e escolha, 006c qualidade e limites).
- **Impacto: 4 se houver tráfego e mais de 2 escritórios; 1 na fase A.**

## 6. Métrica de sucesso

**Fase A (um escritório, 60 dias a contar de haver parecer jurídico e o primeiro pedido público real):**
- Pelo menos **15 pedidos públicos completos** de pessoas que **não** eram clientes do escritório (medido por tráfego do Henrique: rede pessoal, clientes a indicar).
- Pelo menos **60%** recebem a oferta em **2 dias úteis**.
- Pelo menos **30%** dos que recebem oferta escolhem partilhar os dados.
- Tempo mediano do mediador por oferta indicativa **inferior a 15 minutos**.
- Prémio firme dentro do intervalo indicativo em pelo menos **70%** dos casos, e desvio mediano acima do máximo inferior a 10%.

**Fase B (3 escritórios na mesma zona, 90 dias):**
- Pelo menos **40 pedidos públicos**, com média de **2 ofertas ou mais** por pedido.
- Pelo menos **30%** dos pedidos com oferta escolhem alguém, e pelo menos **8 apólices** confirmadas pelo cliente como fechadas a partir de pedidos públicos.
- Pelo menos **2 dos 3** escritórios dizem que continuariam a receber pedidos públicos.
- Menos de **2 contactos de suporte** por 10 pedidos públicos.

**Critérios de paragem:** menos de 6 pedidos públicos em 60 dias com o canal do Henrique, **não se investe em aquisição** e a feature fica parada a esperar tráfego; menos de 15% de escolha, **rever o formulário e a oferta** antes de gastar mais; mais de 30% das confirmações acima do máximo, **rever as regras de intervalo**.

## Decisões para o Henrique

**D1. Que tipos de seguro entram no pedido público na v1?**
- A) **Recomendado:** só Automóvel e Multirriscos Habitação.
- B) A mais Saúde e Acidentes de Trabalho.
- C) Todos menos os de vida.
Razão: A não tem saúde, tem os campos que comparam e o maior volume. B e C abrem risco de saúde por inferência e de reidentificação, e o parecer ainda não existe. Abrir mais tipos é configuração.

**D2. Que zona mostra o resumo?**
- A) **Recomendado:** distrito (mais urbano ou rural no Multirriscos).
- B) Concelho.
- C) Código postal de 4 dígitos.
Razão: B e C dão ofertas mais certeiras, sobretudo no automóvel, mas em concelhos pequenos identificam pessoas. Com A, o intervalo é mais largo (cerca de ±20%), que é aceitável para um indicativo. Reavaliar com o parecer e com os números reais de desvio.

**D3. Quem recebe o pedido público?**
- A) **Recomendado:** cada escritório escolhe os tipos e os distritos que quer receber, com adesão explícita (desligada por defeito).
- B) Todos os escritórios aderentes, qualquer distrito.
- C) Só escritórios que o Henrique aprova um a um.
Razão: A filtra o ruído e dá controlo aos mediadores. C é válido na fase B (3 escritórios) e é o mesmo que A com um passo manual de adesão.

**D4. Quantas ofertas e durante quanto tempo?**
- A) **Recomendado:** máximo 3 ofertas cegas, pedido aberto 5 dias (fecha com a 3.ª), cliente escolhe até 14 dias.
- B) Máximo 5 ofertas, 7 dias.
- C) Sem limite.
Razão: cada oferta custa 10 a 20 minutos de um mediador; mais ofertas aumentam o desperdício e baixam a vontade de responder. Com 1 só escritório na fase A o limite nem se nota.

**D5. O que acontece se o preço firme passar do intervalo indicativo?**
- A) **Recomendado:** o escritório indica o motivo; o cliente vê lado a lado; acima de +10% do máximo há aviso claro e opção de retirar o acesso e voltar às outras ofertas; contagem por escritório (sem classificação pública).
- B) Bloquear: o escritório não pode confirmar acima do máximo.
- C) Sem regra, só o cliente decide.
Razão: B é rigoroso mas irrealista (os dados completos podem mudar o prémio, e o mediador deixa de confirmar). C destrói a confiança no primeiro isco de preço. A é o equilíbrio.

## Veredicto

**Avançar mais pequeno.** Construir (o Henrique já decidiu) a v1 de 2 tipos, 3 ofertas cegas e escolha com partilha, em 3 fases com gates, **sem lançar a clientes reais antes do parecer**. Dois avisos honestos: (1) com um só escritório, a fase A só prova se há procura e se o indicativo é útil, **não prova a comparação**, que exige 3 escritórios na mesma zona; (2) **não há canal de aquisição**, e é aí que a feature mais provavelmente falha. Recomendo o teste de porta falsa (1 página, receção manual, 30 dias) em paralelo, e que o Henrique decida o canal de tráfego antes da fase B.

## Fontes das pesquisas (2026-12-03)

Duas pesquisas, ambas sem texto legal decisivo. Servem só para sustentar a hipótese de a definição de distribuição incluir propor e atos preparatórios; a confirmação é do jurista.

- [Lei n.º 7/2019 no Diário da República](https://diariodarepublica.pt/dr/detalhe/lei/7-2019-117821873)
- [PLMJ: novo regime da distribuição de seguros e resseguros](https://www.plmj.com/xms/files/v1_antigos_anteriores_a_abr2019/newsletters/2019/fevereiro/NL_Novo_regime_juridico_da_distribuicao_de_seguros_e_resseguros.pdf)
- [MLGTS: legal alert sobre a Lei 7/2019](https://mlgts.pt/xms/files/site_2018/Newsletters/2019/2019.01.17_Novo_Regime_Juridico_da_Distribuicao_de_Seguros_e_Resseguros_-_Legal_Alert.PDF)
- Não encontrei regras específicas da ASF sobre comparadores ou simuladores de seguros automóvel e habitação em Portugal. A única referência é o comparador de PPR da própria ASF ([Observador, 2025](https://observador.pt/2025/05/07/ppr-regulador-dos-seguros-e-fundos-de-pensoes-a-asf-lanca-comparador-para-aumentar-transparencia-e-disciplinar-mercado/)). Fica como pergunta ao jurista.
- Os tempos por oferta (10 a 20 minutos), os intervalos de ±20% e os limiares percentuais são estimativas minhas, sem medição.
