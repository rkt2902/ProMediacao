# 02 Spec: 006 Pedido público com ofertas

**Problema:** Um cliente sem relação com nenhum escritório da plataforma não tem como pedir um seguro, e quem já tem não consegue comparar sem entregar os seus dados a todos.

**Objetivo:** O cliente regista-se sozinho, publica um pedido com um resumo semi-anonimizado que vê antes de publicar, recebe até 3 ofertas indicativas de escritórios aderentes, compara-as e só então dá acesso aos seus dados ao escritório que escolhe, que confirma o prémio firme.

Pressupostos (decisões do Henrique a 03/12 e recomendações A do bizdev, D1 a D5, a confirmar no gate 1, ver Decisões): só **Automóvel** e **Multirriscos Habitação** (D1); zona = **distrito** (D2); cada escritório adere e escolhe tipos e distritos (D3); **máx. 3 ofertas cegas**, pedido aberto **5 dias**, escolha até **14 dias** (D4); preço firme acima do intervalo com motivo, aviso acima de +10% e retirar acesso (D5). Sem cobrança por lead nem comissão. A ligação por escritório (005b/005c) foi cortada. Clientes reais só depois do parecer jurídico.

Já existe (não se especifica): `consent_grants` e texto de consentimento versionado, retirada e `reaccept_grant` (001); pedidos, itens, `request_recipients`, `proposals` (só estrutura, sem uso), catálogo `insurance_types`/`insurance_type_items` (002); resposta e arquivo (003); "Novo pedido" do cliente a escritórios com acesso, `create_client_requests` com envio (`client_request_batches`) e ecrã por pedido (005a, em construção); link mágico, sino. **Novo:** tudo o resto, marcado na tabela de dados.

## Modelo (resumo, sem esquema)

- **Pedido público**: 1 tipo, 1 cliente, as respostas do formulário (só escolhas de lista e faixas) e o **resumo** gerado pelo servidor a partir delas. O resumo é imutável depois de publicado. Nada vem do perfil, do arquivo nem de documentos.
- **Oferta indicativa**: de 1 escritório para 1 pedido público. Os escritórios nunca veem as ofertas dos outros.
- **Escolher**: numa só operação, o servidor cria a concessão ao escritório da oferta (texto de consentimento com o nome dele) e um pedido normal `origin = 'cliente'` a esse escritório pelo caminho da 005a (1 envio, 1 tipo, 1 escritório). Esse pedido leva o resumo como contexto só de leitura; as respostas aos itens fazem-se como na 003 (não há pré-preenchimento a partir das faixas, desvio ao 01).
- **Estados do pedido público** (contados no servidor; um prazo vencido nunca aceita uma ação, mesmo que nenhuma tarefa agendada tenha corrido):

| Estado | Entra quando | Cliente vê | Escritório elegível vê |
| --- | --- | --- | --- |
| À espera de ofertas | publica | "À espera de ofertas, até {data}" | resumo, "Ofertas: 0 de 3" |
| Com ofertas | 1.ª ou 2.ª oferta | ofertas, pode escolher já | resumo, "Ofertas: n de 3" |
| Para escolher | 3.ª oferta ou 5 dias | "Escolha até {data}" (14 dias) | deixa de ver o pedido; a sua oferta fica em "As minhas ofertas" |
| Escolhido | o cliente escolhe | "À espera da confirmação de {escritório}" | escolhido: "Escolhida"; os outros: nada até fechar |
| Confirmado | o escritório confirma o prémio | indicativo e firme lado a lado | escolhido: pedido normal; os outros: "Não escolhida" |
| Sem ofertas | 5 dias sem ofertas | "Nenhum escritório respondeu" | n/a |
| Cancelado / Expirado | o cliente cancela; 14 dias sem escolha | "Cancelado" / "Terminou sem escolha" | "Não escolhida" (sem motivo) |

## Resumo por tipo (lista fechada)

Só estes campos, por esta ordem. Cada um é uma escolha de lista ou faixa; **não há texto livre**. O formulário do cliente pergunta exatamente isto e nada mais.

| # | Automóvel | Valores |
| --- | --- | --- |
| A1 | Distrito do risco | 18 distritos, R.A. Açores, R.A. Madeira |
| A2 | Idade do tomador | 18-24, 25-29, 30-39, 40-49, 50-59, 60-69, 70 ou mais |
| A3 | Anos de carta | menos de 2, 2 a 4, 5 a 9, 10 ou mais |
| A4 | Veículo | marca e modelo da lista de modelos comuns, ou segmento: citadino, familiar, SUV, comercial ligeiro |
| A5 | Ano da matrícula | faixa de 2 anos (ex.: 2019-2020); antes de 2005: "antes de 2005" |
| A6 | Combustível | gasolina, gasóleo, híbrido, elétrico |
| A7 | Uso | particular, profissional |
| A8 | Garagem | sim, não |
| A9 | Sinistros nos últimos 3 anos | 0, 1, 2 ou mais |
| A10 | Cobertura pretendida | responsabilidade civil; com danos próprios (com franquia); todos os riscos |
| A11 | Mês de renovação (opcional) | jan a dez, ou "não indicado" |

| # | Multirriscos Habitação | Valores |
| --- | --- | --- |
| M1 | Distrito do risco | como A1 |
| M2 | Zona | urbana, rural |
| M3 | Tipo de imóvel | apartamento, moradia isolada, moradia geminada ou em banda |
| M4 | Área | faixas de 25 m² até 300; "mais de 300 m²" |
| M5 | Ano de construção | por década; "antes de 1950" |
| M6 | Regime | proprietário, arrendatário |
| M7 | Capital do edifício (só proprietário) | faixas de 25.000 € até 500.000 €; "mais de 500.000 €" |
| M8 | Capital do recheio | faixas de 5.000 € até 100.000 €; "mais de 100.000 €" |
| M9 | Obras de canalização ou eletricidade | nos últimos 30 anos, há mais de 30 anos, não sabe |
| M10 | Alarme ou segurança | sim, não |
| M11 | Idade do tomador | como A2 |

- **Nunca entra**, em nenhum tipo: nome, email, telefone, morada, código postal, concelho, matrícula, chassis, NIF, CC, carta (n.º), datas exatas, fotografias, documentos, texto livre, condutor habitual diferente do tomador, qualquer dado de saúde. A data de publicação aparece aos escritórios só como "há n dias".
- **Generalização no servidor** (regras fixas numa só configuração): modelo fora da lista passa a segmento; nos distritos de baixa densidade da lista configurada, "moradia isolada" passa a "moradia" e o modelo passa a segmento; os extremos das faixas fecham em "X ou mais". O cliente vê o resultado já generalizado.
- Tipos públicos: marca por tipo no catálogo (`público sim/não`); abrir outro tipo é dados e conteúdo, não código. A lista de modelos comuns e a de distritos de baixa densidade são conteúdo (pré-requisito, ver Riscos).

## Fases de entrega

| Fase | Conteúdo | Stories | O que prova sozinha |
| --- | --- | --- | --- |
| 006a | Registo aberto (Turnstile, email confirmado, limites de registo), escolha do caminho no "Novo pedido", formulário, pré-visualização e publicação, cancelar, adesão do escritório, lista e resumo do lado do mediador (sem ofertas), limites de publicação | 1, 2, 3.1-3.3, 4.1-4.3, 5.1-5.5, 7.1 | Que o registo aberto não cria papéis nem contas sem verificação, que um cliente publica sem ajuda e vê exatamente o que é publicado, e que o mediador lê o resumo **e nada mais** (matriz do resumo a 0 FAIL). Mede o preenchimento |
| 006b | Ofertas (criar, editar 1 vez, filtro da nota, máx. 3, cegas), comparação, escolher e partilhar, confirmação do prémio firme e desvio, "Recusar", "Bloquear cliente", notificações | 3.4-3.9, 5.6-5.10, 6, 7.3 | O ciclo completo com 1 escritório: tempo por oferta, desvio indicativo/firme, conversão em partilha (métrica da fase A) |
| 006c | Contadores do escritório e do admin, suspensão de escritório, limite de leitura de resumos por hora, lembretes e fecho por tarefa agendada, retenção (apagar resumos), fusível global | 4.4, 5.11, 7.2, 7.4, 8 | Que a plataforma está pronta para clientes reais do seu lado (com o parecer e o apagamento de conta) |

006b depende da 006a; 006c da 006b. Cada fase tem QA, gates 2 a 4 próprios e faz crescer a matriz (story 9). Nenhuma fase vai a clientes reais antes da 006c e do parecer.

## User stories

1. **Cliente novo, registo.** Como pessoa sem conta, quero registar-me sozinho, para pedir um seguro sem convite.
   - 1.1 Dado a página de entrada sem sessão, Então vejo o que é a plataforma, o que acontece aos meus dados (aviso de privacidade da plataforma, versão em vigor, rascunho até ao parecer), a verificação Turnstile e "Continuar com o email".
   - 1.2 Dado email e nome com Turnstile válido, Então recebo um link mágico; a resposta é idêntica exista ou não a conta (sem enumeração). Token em falta, inválido ou reutilizado: "Não foi possível verificar. Tente de novo", sem conta nem link. Turnstile com os modos `ativo`/`teste`/`desligado` da 005 3.8; produção sem chave válida falha fechado.
   - 1.3 Dado o registo, Então o papel é sempre cliente; um email de mediador ou admin recebe a mesma resposta neutra e nada muda na conta. Um email já registado entra na mesma conta (sem duplicar), mesmo que esteja bloqueado por algum escritório.
   - 1.4 Dado o link confirmado, Então entro em "Os meus pedidos" vazio com "Novo pedido"; sem email confirmado nada é publicado (servidor).

2. **Cliente, publicar.** Como cliente, quero descrever o que preciso sem me identificar e ver o que os escritórios vão ver, para decidir se publico.
   - 2.1 Dado "Novo pedido" com pelo menos 1 escritório com acesso ativo, Então escolho entre "A escritórios com acesso aos seus dados" (005a, sem mudanças) e "Pedido público"; sem nenhum, abre logo o pedido público com a explicação "Ainda não partilha dados com nenhum escritório. Pode receber ofertas sem se identificar.". Os dois caminhos são independentes: o mesmo tipo pode estar pedido nos dois.
   - 2.2 Dado o pedido público, Então só Automóvel e Multirriscos Habitação são escolhíveis (1 tipo por pedido); os outros tipos aparecem com "Ainda não disponível em pedido público. Pode pedi-lo a um escritório com acesso." quando há algum.
   - 2.3 Dado o tipo, Então o formulário pergunta só os campos da lista fechada, todos de escolha, sem caixa de texto; tudo obrigatório exceto A11. O que escrevi não se perde ao voltar atrás nem com erro de rede.
   - 2.4 Dado "Ver como os escritórios o veem", Então o servidor gera o resumo e eu vejo exatamente os campos e valores que serão publicados, já generalizados (com "Simplificámos isto para não ser reconhecido" junto de cada campo alterado), mais "Visível para escritórios aderentes que recebem pedidos de {tipo} em {distrito}" e "Não é visto por escritórios que já têm acesso aos seus dados" (P3).
   - 2.5 Dado a pré-visualização, Quando carrego "Publicar", Então tenho de aceitar o texto de consentimento da publicação (versão registada); o servidor revalida limites (story 7) e email confirmado; só com confirmação do servidor vejo "Pedido publicado" e o estado "À espera de ofertas, até {data}". Duplo toque não duplica.
   - 2.6 Dado um pedido sem escolha, Quando carrego "Cancelar pedido" (confirmação), Então fica "Cancelado", os escritórios deixam de o ver e as ofertas deixam de poder ser escolhidas.

3. **Cliente, ofertas e escolha.** Como cliente, quero comparar as ofertas e escolher a quem dou os meus dados, para só partilhar com quem me interessa.
   - 3.1 Dado "Os meus pedidos", Então o pedido público aparece com a etiqueta "Pedido público", o tipo, o estado e a data limite (tabela de estados).
   - 3.2 Dado o ecrã do pedido público, Então vejo o meu resumo (o mesmo da pré-visualização) e as ofertas.
   - 3.3 Dado 0 ofertas aos 5 dias, Então o estado é "Sem ofertas", sou avisado e posso "Fazer novo pedido público" (conta para os limites) ou, se tiver, pedir a escritórios com acesso.
   - 3.4 Dado ofertas, Então cada uma mostra: escritório (nome, distrito, n.º de registo ASF; sem mediador nem contactos), seguradora, "de {mín} a {máx} € por ano (cerca de {mín/12} a {máx/12} € por mês)", coberturas, franquia, "Válida até {data}", nota, e o selo fixo "Indicativo, sujeito a confirmação com os dados completos". Nunca "proposta" nem "orçamento".
   - 3.5 Dado 2 ou 3 ofertas, Então comparo-as lado a lado (largo) ou em lista (compacto), por **ordem de chegada**, sem ordenar por preço, sem "melhor" nem "mais barata", sem destaque de nenhum escritório (incluindo o do Henrique). Oferta fora da validade: "Expirada", não escolhível.
   - 3.6 Dado "Escolher esta oferta", Então vejo o que vou partilhar e o texto de consentimento com o **nome do escritório** (versão em vigor; variante "voltar a dar acesso" se houver uma concessão retirada); só ao aceitar o servidor cria, atomicamente, a concessão ativa e o pedido normal a esse escritório (1 envio da 005a). Falha: nada criado, a escolha mantém-se, "Tentar de novo". Depois abro o ecrã de resposta desse pedido (como a 005a com 1 escritório).
   - 3.7 Dado uma escolha feita, Então não posso escolher outra enquanto o escritório tem 3 dias úteis (seg. a sex., sem feriados) para confirmar; passado esse prazo sem confirmação, ou se o escritório recusar (6.3), posso escolher outra oferta válida. Ao fazê-lo, a app pergunta, com dois botões iguais, se retiro o acesso ao primeiro escritório.
   - 3.8 Dado o prémio confirmado, Então vejo lado a lado "Indicativo: {mín} a {máx} €. Confirmado: {firme} €." e, acima do máximo, "{n}% acima do máximo" e o motivo do escritório.
   - 3.9 Dado o firme mais de 10% acima do máximo, Então aviso claro e "Retirar acesso e voltar às ofertas" (retirada da 001, sem perder as outras ofertas válidas).

4. **Mediador, adesão.** Como mediador, quero escolher se e de onde recebo pedidos públicos, para só ver o que me interessa.
   - 4.1 Dado "A sua conta e o escritório", Então há "Receber pedidos públicos", **desligado por defeito**, para todo o escritório (qualquer mediador do escritório gere).
   - 4.2 Dado ligar, Então indico o distrito do escritório e o n.º de registo ASF (obrigatórios; formato validado), escolho os tipos (entre os públicos) e os distritos (por defeito o do escritório; vários) e aceito os termos dos escritórios (versão registada: sem contactos na nota, sem tentar identificar o cliente, sem captura automática, ofertas honestas).
   - 4.3 Dado desligar, Então deixa de ver pedidos públicos de imediato; as ofertas já dadas mantêm-se até à validade e pode confirmar as escolhidas.
   - 4.4 Dado o escritório suspenso pelo admin, Então vê "A receção de pedidos públicos está suspensa. Fale com a ProMediacao." e não pode religar.

5. **Mediador, pedidos públicos e ofertas.** Como mediador, quero ver os pedidos da minha zona e dar uma oferta indicativa, para chegar a clientes novos.
   - 5.1 Dado "Pedidos públicos", Então vejo só os pedidos abertos (À espera ou Com ofertas) dos tipos e distritos do meu escritório, de clientes sem concessão ativa com o meu escritório e que não bloqueei; filtro por tipo e distrito; ordem do mais recente.
   - 5.2 Dado um pedido, Então vejo a referência aleatória do pedido (não sequencial, diferente por pedido), o tipo, os campos do resumo, "há n dias", "Ofertas: n de 3" e o prazo. **Nunca** nome, email, telefone, documentos, outros pedidos do mesmo cliente, nem as ofertas de outros escritórios.
   - 5.3 Dado o resumo, Então não há exportar nem copiar tudo; a leitura de resumos tem limite por escritório e por hora (7.4).
   - 5.4 Dado um pedido novo elegível, Então cada mediador do escritório recebe 1 notificação no sino: "Novo pedido público: {tipo}, {distrito}" (sem mais nada).
   - 5.5 Dado a fase 006a, Então o pedido é só de leitura (sem "Dar oferta").
   - 5.6 Dado "Dar oferta", Então preencho: seguradora (lista da 004a + "Outra"), prémio anual mínimo e máximo (máx. ≤ 1,35 × mín., ambos > 0), coberturas da lista do tipo (Automóvel: RC, danos próprios, quebra de vidros, assistência em viagem, veículo de substituição; Multirriscos: incêndio, danos por água, fenómenos sísmicos, roubo, RC familiar), franquia de lista, validade 7 a 30 dias, nota opcional até 200 caracteres.
   - 5.7 Dado a nota com telefone, email, URL ou pedido de contacto ("ligue-me" e variantes), Então o servidor recusa com "A nota não pode ter contactos. O cliente vê os seus contactos depois de escolher a sua oferta."
   - 5.8 Dado "Enviar oferta", Então o servidor recusa se o pedido já não está aberto, se já há 3 ofertas, se o escritório já deu uma, ou se já não é elegível ("Este pedido já não aceita ofertas"); 1 oferta por escritório, **editável 1 vez** enquanto o pedido está aberto e sem escolha.
   - 5.9 Dado "As minhas ofertas", Então vejo as do escritório com estado: Enviada, Escolhida, Não escolhida, Expirada, Cancelado pelo cliente (sem motivo nem quem foi escolhido).
   - 5.10 Dado a minha oferta escolhida, Então recebo "A sua oferta foi escolhida: {tipo}, {distrito}" e o pedido normal aparece com a etiqueta "Pedido pelo cliente" e o bloco "Pedido público" (resumo e a minha oferta); a partir daqui vejo o cliente pelas regras da 001.
   - 5.11 Dado o escritório (006c), Então vejo os meus números: ofertas dadas, escolhidas, confirmadas, confirmadas acima do máximo, tempo mediano entre abrir o resumo e enviar a oferta.

6. **Mediador, depois da escolha.** Como mediador, quero confirmar o prémio ou recusar, e afastar clientes abusivos.
   - 6.1 Dado o pedido nascido de uma escolha, Então há "Confirmar prémio": prémio anual firme; se acima do máximo da oferta, motivo obrigatório da lista (os dados completos diferem do resumo, histórico de sinistros, agravamento da seguradora, outro). Uma só vez.
   - 6.2 Dado 3 dias úteis sem confirmação, Então o pedido mostra "Prazo de confirmação passado" e o cliente pode escolher outra oferta (3.7); confirmar depois ainda é possível enquanto o cliente não escolher outra.
   - 6.3 Dado "Recusar" (005 2.5, sem motivo, final), Então o cliente vê "Este escritório não pode aceitar este pedido" e pode escolher outra oferta válida.
   - 6.4 Dado "Bloquear cliente" no resumo de um pedido público ou na ficha do cliente (005 2.6 a 2.9), Então o escritório deixa de ver os pedidos públicos desse cliente (abertos e futuros), as ofertas abertas desse escritório a esse cliente passam a "Já não disponível" para o cliente, e o cliente não lhe pode fazer pedidos da 005a ("Este escritório não está a aceitar novos pedidos seus neste momento"). Bloquear pelo resumo **não revela** a identidade ao mediador; o desbloqueio só existe na ficha, se houver concessão, e para bloqueios feitos pelo resumo numa lista "Bloqueados por pedido público" com a referência e o tipo. Auditado sem motivo.

7. **Limites contra abuso** (no servidor, uma só configuração, cada recusa auditada sem dados pessoais; valores de partida).
   - 7.1 Cliente: email confirmado; máx. **2 pedidos públicos em curso por tipo** (antes de Confirmado, Cancelado, Expirado ou Sem ofertas) e **5 publicações por 30 dias**. Registo: **5 por hora por IP**, **3 links mágicos por hora por email**, resposta neutra. Excedido: "Atingiu o limite de pedidos públicos. Pode voltar a publicar a {data}.", nada criado.
   - 7.2 Fusível global: máx. de publicações e de registos por hora no total; excedido, "De momento não é possível publicar. Tente mais tarde." e o admin é avisado.
   - 7.3 Ofertas: 1 por escritório e pedido, máx. 3 por pedido, 1 edição, nota filtrada (5.6 a 5.8).
   - 7.4 Leitura: máx. **300 resumos abertos por escritório e por hora**; excedido, "Atingiu o limite de consultas. Tente daqui a pouco." e conta para o admin.

8. **Admin.** Como admin, quero acompanhar o mercado sem ver dados, para saber se funciona e travar abusos.
   - 8.1 Dado o painel, Então vejo só contagens por período, tipo e distrito: registos, publicações, ofertas, escolhas, confirmações dentro e acima do máximo, sem ofertas, cancelados, recusas por limite; e por escritório: ofertas, escolhas, confirmações acima do máximo, tempo mediano por oferta. Nunca resumos, ofertas, nomes, emails nem pedidos.
   - 8.2 Dado os escritórios aderentes, Então vejo nome, distrito, n.º ASF, tipos e distritos, e posso **suspender/reativar** a receção de pedidos públicos (auditado); a suspensão aplica-se de imediato.
   - 8.3 Dado um escritório com mais de 30% das confirmações acima do máximo depois de pelo menos 10, Então aparece marcado no painel (sem efeito automático).

9. **Isolamento (matriz contra a base de dados).** Dados: escritórios A e B (aderentes, Automóvel, Braga), D (aderente, Multirriscos, Lisboa), E (não aderente), F (aderente Automóvel Braga, com concessão ativa de C1); MA, MB, MD, ME, MF; C1 (publica Automóvel em Braga), C2; admin; anónimo.

   | Quem | Ação | Esperado |
   | --- | --- | --- |
   | MA, MB | ler o pedido público de C1 | só a referência, o resumo, "há n dias", "n de 3", prazo |
   | MA | ler perfil, email, `client_id`, pedidos, itens, ficheiros ou concessões de C1 antes da escolha | 0 linhas |
   | MA | ligar 2 pedidos públicos de C1 entre si | impossível (sem identificador comum) |
   | MD, ME, MF | ler o pedido público de C1 | 0 linhas |
   | MA | ler a oferta de B, ou saber de quem são as outras | 0 linhas; só a contagem |
   | MA | 2.ª oferta, 2.ª edição, 4.ª oferta do pedido, oferta a pedido fechado/cancelado, intervalo > 1,35, nota com contacto | recusado |
   | MA | criar oferta em nome de B; confirmar prémio no pedido de B | recusado |
   | MA (bloqueou C1) | ler pedidos públicos de C1; C1 pede-lhe pela 005a | 0 linhas; recusado. MB não é afetado |
   | C2 | ler o pedido público, o resumo ou as ofertas de C1 | 0 linhas |
   | C1 | escolher oferta de outro pedido, expirada ou "Já não disponível"; 2.ª escolha antes do prazo de 3.7 | recusado |
   | C1 | escolher a oferta de A | concessão ativa a A + 1 pedido `origin = 'cliente'` a A; B continua sem acesso a nada de C1 |
   | MB (depois da escolha de A) | saber que A foi escolhido | 0 linhas; só "Não escolhida" quando o pedido fecha |
   | C1 | 3.º pedido em curso do mesmo tipo; 6.ª publicação em 30 dias; publicar com email por confirmar | recusado |
   | C1 | retirar o acesso a A | MA deixa de ver os dados (001); as outras ofertas válidas continuam visíveis a C1 |
   | Registo aberto | criar mediador ou admin; registar sem Turnstile | impossível; recusado sem conta nem link |
   | Admin | ler respostas do formulário, resumos, ofertas, nomes ou emails | 0 linhas; só agregados |
   | Anónimo | ler qualquer tabela ou função desta feature | recusado |
   | MA | 301.º resumo na mesma hora | limitado |
   | Qualquer um | ler um resumo depois da retenção | 0 linhas |

   - Uma divergência bloqueia o fecho da fase. Regressão das matrizes 001 a 005a em cada fase.

## Fora de âmbito

- Vida, Vida Habitação, Doenças Graves, Saúde, Acidentes Pessoais e de Trabalho, Multirriscos Negócio, RC, Obras, Pets no pedido público (Saúde e Acidentes de Trabalho na onda 2, depois do parecer).
- Concelho e código postal; texto livre no resumo; pré-preencher respostas dos itens a partir das faixas.
- "Alargar a zona" a distritos vizinhos quando não há ofertas (P6).
- Ordenar por preço, "melhor oferta", classificações, avaliações, perfil público ou diretório de escritórios.
- Anexos nas ofertas, chat antes da escolha, push, email aos mediadores por pedido novo.
- Indicador "este cliente já escolheu antes" (liga pedidos do mesmo cliente); "Ocultar pedido" pelo mediador; denúncias (P5).
- Ligação/código por escritório e registo por ligação (cortados a 03/12); propostas formais nos pedidos da 005a (a secção reservada "Propostas" da 005a deve sair ou passar a "Ofertas" só no pedido público, a decidir com o designer).
- Qualquer pagamento, destaque pago, prioridade para algum escritório; aquisição de tráfego; registo de "apólice fechada" (a métrica da fase B mede-se à mão).
- Apagar a conta pelo cliente (P4).

## Estados a cobrir

| Estado | Comportamento |
| --- | --- |
| Vazio | Cliente: "Os meus pedidos" sem pedidos com "Novo pedido"; pedido público "À espera de ofertas" com a data limite e "Os escritórios da zona foram avisados"; "Sem ofertas" com as saídas de 3.3. Mediador: adesão desligada ("Ainda não recebe pedidos públicos" + "Receber pedidos públicos"); lista vazia "Sem pedidos públicos nos seus tipos e distritos" com "Alterar tipos e distritos"; "As minhas ofertas" vazia. Admin: zeros, nunca linhas vazias de pessoas |
| A carregar | Skeleton nas listas, no resumo e nas ofertas; "A gerar o resumo…" na pré-visualização; botões "A publicar…", "A enviar a oferta…", "A partilhar…", "A confirmar…" bloqueados até o servidor responder |
| Erro | PT-PT formal, sem termos técnicos, "Tentar de novo" no elemento, nada perdido do que foi preenchido: Turnstile (1.2), limite (7.x), pedido já fechado ou oferta já não disponível, nota com contactos (5.7), intervalo inválido ("O máximo não pode passar de {1,35 × mín} €"), falha na escolha (nada criado), link mágico expirado. Nunca revela se um email existe nem se um cliente foi bloqueado |
| Sucesso | Só depois da confirmação do servidor e no próprio elemento (regra "Feedback e estados"): "Pedido publicado", "Oferta enviada", "Acesso dado a {escritório}. Pedido feito.", "Prémio confirmado" |
| Offline | `OfflineBar`; Publicar, Enviar oferta, Escolher, Confirmar, Cancelar, Bloquear e o registo bloqueados com a razão; o formulário e a oferta preenchidos mantêm-se; nada aparece como feito sem servidor |
| Sem permissão | Pedido público fechado, de outro cliente ou fora da adesão: "Este pedido já não está disponível", sem distinguir os casos; escritório suspenso (4.4); mediador ou admin na página de registo: só o ecrã neutro |
| Conteúdo longo | Nome do escritório longo e nota de 200 com quebra (nunca corta o nome); 3 ofertas lado a lado só em largo, em médio e compacto em lista; muitas coberturas em linhas; lista de pedidos públicos paginada; muitos distritos na adesão com contagem ("7 distritos") |
| Responsivo | Telemóvel, tablet e desktop para cliente e mediador; página de registo sem sessão utilizável nos três; admin só desktop e tamanho pequeno |

## Dados e permissões

| Dado | Lido por | Escrito por | Regra (RLS) | Novo? |
| --- | --- | --- | --- | --- |
| Registo aberto do cliente e aceitação do aviso de privacidade (versão) | Cliente (o seu) | Função de servidor com Turnstile e limites | Papel fixo cliente; resposta neutra; reabre o registo sem convite no Auth | Novo (altera Auth da 001) |
| Tipo público sim/não e listas de campos, modelos comuns, distritos de baixa densidade | Todos autenticados | SQL / service role | Conteúdo, sem dados pessoais | Novo (altera catálogo 002) |
| Respostas do formulário do pedido público | Só o cliente titular | Cliente, via função | Mediador, admin, outros clientes: 0 linhas; nunca expostas, só o resumo | Novo |
| Resumo publicado | Cliente titular; mediadores de escritórios aderentes, não suspensos, com o tipo e o distrito, sem concessão ativa do cliente, sem bloqueio, enquanto aberto | Só o servidor (gerado na publicação, imutável) | Lido por função que nunca devolve `client_id`, datas exatas nem identificador comum entre pedidos; limite por hora; admin 0 linhas | Novo |
| Pedido público (estado, prazos, cliente) | Cliente titular; mediador elegível só estado e "n de 3" | Cliente (publicar, cancelar), servidor (prazos) | `client_id` nunca exposto a mediadores | Novo |
| Consentimento da publicação (versão, data) | Cliente | Cliente ao publicar | Só INSERT; texto versionado como na 001 | Novo |
| Oferta indicativa | Escritório autor; cliente titular | Mediador do escritório, via função (1 por pedido, 1 edição, validações 5.6 a 5.8) | Outros escritórios: 0 linhas; admin só contagens; usar `proposals` ou tabela nova é decisão do supabase-dev | Novo (estende `proposals`) |
| Escolha (concessão + pedido normal + ligação à oferta) | Cliente; escritório escolhido | Cliente, via função atómica | Concessão pela regra da 001 (1 aberta por cliente e escritório); pedido pelo caminho da 005a; outros escritórios nada sabem | Alteração (001, 005a) |
| Confirmação do prémio firme e motivo | Cliente; escritório escolhido; admin só contagens | Mediador do escritório escolhido, 1 vez | Só no pedido nascido da sua oferta | Novo |
| Adesão do escritório (ligada, tipos, distritos, distrito do escritório, n.º ASF, termos aceites) | Mediadores do escritório; admin | Mediadores do escritório, via função; admin suspende | Outro escritório: 0 linhas | Novo (altera `offices`) |
| Bloqueio cliente-escritório | Só mediadores desse escritório | Mediador desse escritório, via função | Cliente e admin: 0 linhas; aplicado no servidor ao listar resumos, ao escolher e ao pedir (005a) | Novo (era 005b) |
| Recusa do pedido nascido da escolha | Cliente (estado); escritório | Mediador do escritório, via função | Final, sem motivo | Novo (era 005b) |
| Notificações (pedido novo, oferta recebida, escolhida, confirmada, prazos) | Destinatário | Servidor | Sem valores, nomes nem dados de saúde; email ao cliente só "tem uma oferta nova" | Alteração |
| Auditoria (publicar, cancelar, oferta, escolha, confirmação, bloqueio, suspensão, recusas por limite) | Escritório o seu; cliente o seu; admin agregado | Só servidor | Só INSERT; sem conteúdo do resumo nem da oferta | Alteração |
| Contadores e tempos por escritório | Escritório o seu; admin todos (só números) | Servidor | Sem dados de clientes | Novo |
| Retenção | n/a | Tarefa agendada | Respostas, resumo e ofertas não escolhidas apagados 30 dias depois de fechar sem escolha; com escolha, o resumo e a oferta escolhida seguem as regras do pedido (002); ficam só contadores | Novo |

## Riscos e pré-requisitos

- **Parecer jurídico** (bloqueia o lançamento, não a construção): o resumo é dado pessoal para os escritórios; a plataforma como responsável pelo tratamento do resumo; base legal e texto do consentimento da publicação; aviso de privacidade do registo aberto; ASF pergunta 11 (ofertas lado a lado vs comparador e atos preparatórios) e 14 (cobrar acesso a pedidos públicos). Até lá, só dados de teste e textos marcados como rascunho.
- **Fase B**: com 1 escritório não se prova a comparação nem a adesão de escritórios; precisa de 3 na mesma zona. **Procura**: sem canal de tráfego o mercado fica vazio (teste de porta falsa recomendado pelo bizdev, fora desta spec).
- **Conteúdo por fazer**: lista de modelos comuns, lista de distritos de baixa densidade, listas de franquias, termos dos escritórios. Sem elas, a 006a não fecha.
- **Email real (Brevo, domínio)** e **chave Turnstile**: o registo aberto não funciona fora de contas de teste sem ambos.
- **Apagamento de conta (RGPD)** tem de existir antes de abrir o registo a pessoas reais (P4).
- **Reidentificação** reduzida, não eliminada (P2); **isco de preço** reduzido e visível, não eliminado; **espionagem de preços** por falsos clientes só encarecida.
- **Confiança dos mediadores**: o escritório do Henrique recebe nas mesmas regras e o admin não vê conteúdo; perguntar aos da fase B antes de investir em aquisição.
- Tempos (10 a 20 min por oferta), ±20% e limiares são estimativas do bizdev, por medir na fase A.

## Decisões em aberto

| Decisão | A | B | C | Recomendação |
| --- | --- | --- | --- | --- |
| P1. D1 a D5 do bizdev (tipos, zona, quem recebe, 3 ofertas/5/14 dias, preço firme) | Confirmar todas as A, como nesta spec | Alterar alguma (mexe no âmbito: ex. D1 B abre saúde) | Adiar D5 para a 006c | **A**: é o desenho mais pequeno e sem saúde; mudar depois é configuração (D1, D3, D4) |
| P2. Combinações raras (reidentificação) | Generalizar sempre no servidor por regras fixas e mostrar ao cliente o que mudou; publica sempre. Pró: simples e testável. Contra: não apanha toda a raridade | A + bloquear e propor "pedir a escritórios com acesso" em combinações raras. Pró: mais seguro. Contra: precisa de um critério de raridade que não temos (dados de mercado) | Só bloquear. Contra: o cliente fica sem saída | **A** na v1; B quando o parecer ou os dados reais o pedirem |
| P3. Escritórios que já têm concessão ativa do cliente veem o seu pedido público? | Não (excluídos sem o cliente o perceber). Pró: não reconhecem o próprio cliente; o caminho com acesso já existe. Contra: o escritório habitual não entra na comparação | Sim, sem saber que é cliente. Contra: reconhece-o facilmente | Sim, e sabe. Contra: quebra a semi-anonimização | **A**; o cliente pede-lhe em paralelo pela 005a |
| P4. Apagar conta pelo cliente (RGPD) | Feature própria, pequena, antes de abrir o registo a pessoas reais. Pró: serve também a 001 a 005a | Dentro da 006c. Contra: a 006 cresce | Manual, a pedido, pelo Henrique. Contra: o admin não vê dados; não escala | **A** |
| P5. Pedidos falsos | Só "Bloquear cliente" por escritório e limites. Pró: já decidido, barato. Contra: o cliente falso continua para os outros | Denúncia com motivo e limitação automática depois de 3 escritórios diferentes. Contra: com 1 escritório nunca dispara | Admin desativa contas. Contra: exige ver identidade | **A** na fase A; B antes da fase B |
| P6. Sem ofertas aos 5 dias | Sem "alargar a zona": novo pedido ou 005a. Pró: menos código; com 1 escritório é inútil | "Alargar a distritos vizinhos" uma vez por pedido (tabela de vizinhança). Contra: mais estados e conteúdo | O cliente escolhe vários distritos alvo no formulário. Contra: mais um campo e mais exposição | **A** na v1; B na fase B se houver pedidos sem ofertas |
