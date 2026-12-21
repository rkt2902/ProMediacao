# 02 Spec: 008 Os meus seguros

**Problema:** o cliente só usa a app quando tem um pedido em curso, e a plataforma não sabe que seguros ele já tem nem quando renovam, o único motivo natural para voltar.

**Objetivo:** o cliente declara os seguros que já tem (tipo, seguradora, renovação) e é avisado 60 e 30 dias antes, com um caminho neutro para pedir propostas pelos fluxos que já existem.

**Base assumida (opção B do 01-business, gate 1 por aprovar):** V1 sem partilha com o escritório (D2) e só sino, sem email (D3). Cada decisão em aberto diz o que muda se for trocada.

## User stories

1. Como cliente, quero registar um seguro que já tenho, para a app me lembrar da renovação.
   - 1.1 Dado "Adicionar seguro", Quando preencho tipo (lista dos 13 tipos ativos de `insurance_types`), seguradora (lista de referência da 004a + "Outra" com texto até 60 caracteres) e data de renovação, Então o seguro fica guardado e aparece na lista. Estes 3 campos são obrigatórios; prémio anual (€, > 0 e ≤ 99 999,99) e nota (até 200 caracteres, sem `<` nem `>`) são opcionais.
   - 1.2 Dado a data, Quando é anterior a hoje menos 1 ano ou posterior a hoje mais 2 anos, Então o campo mostra o erro "Confirme a data de renovação" e não grava. Uma data já passada (até 1 ano) grava, com o aviso "Esta data já passou".
   - 1.3 Dado o formulário, Então o texto junto à data diz "Data indicada por si. A app não a confirma com a seguradora."
   - 1.4 Dado "Guardar", Quando toco duas vezes, Então grava uma só vez (botão "A guardar…"); o limite é 30 seguros por cliente, e ao 31.º a mensagem é "Chegou ao limite de 30 seguros. Apague um para adicionar outro."

2. Como cliente, quero ver os meus seguros ordenados pela renovação, para saber o que renova primeiro.
   - 2.1 Dado a lista, Então cada cartão mostra tipo, seguradora e "Renova em {N} dias" (N ≥ 2), "Renova amanhã", "Renova hoje" ou "Data passada há {N} dias", com a data completa ("12 de março de 2027", sem partir a data a meio).
   - 2.2 Dado vários seguros, Então a ordem é a data de renovação mais próxima primeiro; os de data passada ficam no fim, sob "Data a atualizar".
   - 2.3 Dado nenhum seguro, Então vê o vazio (estados) com "Adicionar seguro".

3. Como cliente, quero ver, editar e apagar um seguro, para manter os dados certos.
   - 3.1 Dado um seguro, Quando o abro, Então vejo os dados, "Editar", "Apagar" e, por baixo, "Pedidos do mesmo tipo" (os pedidos e pedidos públicos do cliente desse tipo, cada um a abrir o ecrã que já existe; sem redesenho, sem ofertas duplicadas).
   - 3.2 Dado "Editar", Quando mudo a data de renovação, Então os avisos desse seguro recomeçam para a data nova (4.4).
   - 3.3 Dado "Apagar", Quando confirmo na folha de confirmação ("Apagar este seguro? Deixa de receber avisos dele. Os seus pedidos não são afetados."), Então o seguro e os seus avisos por ler desaparecem de vez.
   - 3.4 Dado um seguro de outro cliente (id adivinhado), Quando o abro por URL, Então vejo "Este seguro já não existe" (nunca "sem permissão", para não confirmar que existe).

4. Como cliente, quero ser avisado antes da renovação, para decidir com tempo.
   - 4.1 Dado um seguro com renovação daqui a 60 dias, Quando a tarefa agendada corre, Então recebo 1 notificação no sino (kind `renovacao_60`): "O seu seguro {tipo} renova em 60 dias" / "Data indicada por si: {data}. Veja ou atualize os dados."
   - 4.2 Dado 30 dias, Então recebo 1 notificação `renovacao_30` com o texto equivalente.
   - 4.3 Dado um seguro registado já a menos de 60 dias da renovação, Então recebe só o aviso ainda aplicável (o de 30 se faltarem 30 dias ou menos, senão o de 60), nunca os dois no mesmo dia, e nunca um aviso de uma data passada.
   - 4.4 Dado a mesma data, Quando a tarefa corre outra vez ou o seguro é editado sem mudar a data, Então não há aviso repetido. Dado a data alterada, Então os avisos desse seguro voltam a poder sair.
   - 4.5 Dado a notificação, Quando a abro, Então vai ao seguro (3.1). Se o seguro foi apagado, vê "Este seguro já não existe" e a lista.
   - 4.6 Dado uma conta em carência de apagamento (007a), Então não recebe avisos.

5. Como cliente, quero pedir propostas a partir de um seguro, sem ser empurrado para ninguém.
   - 5.1 Dado o seguro, Quando toco "Pedir propostas", Então abre a escolha do caminho já existente (006a, `/cliente/pedir`) com o tipo pré-escolhido; sem tipo suportado pelo pedido público (hoje só Automóvel e Multirriscos Habitação), só aparece o caminho "a um escritório com acesso", e sem nenhum escritório a página diz "Para este tipo de seguro, precisa de dar acesso a um escritório primeiro" (**novo**: o parâmetro `tipo` na escolha e no novo pedido da 005a).
   - 5.2 Dado o ecrã, Então não há ordenação nem destaque de escritório, nem frases de poupança ou preço. Texto fixo: "Pode pedir propostas a um escritório à sua escolha ou publicar um pedido. A decisão é sua. Não é aconselhamento." (texto sujeito ao jurista, ASF).
   - 5.3 Dado os limites da 006c, Então "Pedir propostas" passa por eles tal como um pedido normal, com os mesmos erros.

6. Como cliente, quero registar o seguro logo que fecho um pedido, para não ter de escrever o tipo outra vez.
   - 6.1 Dado um pedido concluído (005a) ou um pedido público com escolha confirmada (006b), Então vejo "Já tenho este seguro" (discreto, não bloqueia nada), que abre o formulário com o tipo preenchido e a seguradora preenchida se vier da oferta escolhida; data e prémio ficam por preencher.
   - 6.2 Dado esse atalho, Quando já existe um seguro do mesmo tipo e seguradora, Então pergunta "Já tem este seguro registado. Quer abri-lo?" (sem duplicar sem avisar).

## Ecrãs e rotas (novas; o design decide a posição da entrada, ao lado de "Os meus pedidos")

- Lista `/cliente/seguros`; formulário `/cliente/seguros/novo` (aceita `?tipo=` e `?seguradora=` do atalho) e edição; detalhe `/cliente/seguros/:id`.
- Telemóvel: lista em coluna, formulário e detalhe em ecrã inteiro. Tablet e desktop: lista com detalhe ao lado (folha lateral ou painel), formulário em folha lateral. Notificação abre o detalhe.

## Fora de âmbito

- Partilha com o escritório e qualquer vista do mediador ou do admin (D2).
- Email e push (D3); extração da apólice; "Comparar preços"; "Pedir alteração"; PDF da apólice ligado ao seguro.
- Valor segurado, coberturas, matrícula e outros campos; cálculo automático da renovação seguinte; várias renovações por seguro.
- Avisos de documentos a atualizar; qualquer destaque de escritório.

## Estados a cobrir

| Estado | Comportamento |
| --- | --- |
| Vazio | "Ainda não registou nenhum seguro. Registe os que já tem para ser avisado antes da renovação." + "Adicionar seguro". Sem ilustração obrigatória. |
| A carregar | Esqueleto de 3 cartões (lista) e de uma folha (detalhe); o formulário abre logo. |
| Erro | Falha a ler: mensagem na página com "Tentar de novo", sem perder a navegação. Falha a gravar: o formulário mantém o que foi escrito e mostra o erro por cima do botão. |
| Offline | Barra offline existente; a lista mostra o último estado lido (se houver) sem editar; "Guardar" e "Apagar" ficam desativados com "Sem ligação". Sem gravação em fila. |
| Sem permissão | Sem sessão: vai a Entrar e volta aqui. Perfil mediador ou admin: a rota não existe (redireciona ao seu início). Seguro de outro: ver 3.4. Conta em carência: só o ecrã da carência (007a). |
| Conteúdo longo | Seguradora "Outra" e nota quebram em várias linhas no detalhe e cortam com reticências no cartão (1 linha); 30 seguros em lista rolável; datas nunca partidas a meio. |

## Dados e permissões

| Dado | Lido por | Escrito por | Regra (RLS) | Novo? |
| --- | --- | --- | --- | --- |
| `client_insurances` (id, client_id, tipo, seguradora, seguradora_outra, renovação, prémio anual opcional, nota, criado, atualizado, marcas de avisos 60/30 com a data a que se referem) | só o próprio cliente | só o próprio cliente (inserir, editar, apagar) | `client_id = auth.uid()` em todas as operações; tipo com FK a `insurance_types`; validações 1.1/1.2 e limite de 30 também em CHECK/função, não só na app; mediador e admin: sem nenhuma política (zero acesso, nem por função de leitura; o admin só pode ver contagens agregadas, se alguma vez for preciso) | Novo |
| Avisos `renovacao_60` e `renovacao_30` (tabela `notifications` existente; `object_type` `client_insurance`) | destinatário (política existente) | só o servidor | idempotentes pelas marcas da linha; ao apagar o seguro apagam-se os por ler; título e corpo sem prémio nem seguradora | Novo (kinds) |
| Gerar avisos | n/a | tarefa agendada existente (pg_cron, a de 007a/006c) ou uma nova no mesmo molde, 1 vez por dia (ex. 08:00 UTC) | função `security definer` com `search_path` fixo, sem `execute` para `anon`/`authenticated`; ignora contas em apagamento; só olha para datas a exatamente 60 ou 30 dias (ou a primeira corrida aplicável, 4.3) | Novo |
| Apagar a conta (007a) | n/a | função de apagamento da 007a | **dependência**: a 007a tem de passar a apagar `client_insurances` no fim da carência (junto das respostas e rascunhos) e a verificação "0 linhas com o meu identificador" tem de a incluir; durante a carência os seguros ficam escondidos e sem avisos; "Cancelar o apagamento" devolve-os intactos; o ecrã de consequências passa a contar "N seguros registados" | Alteração à 007a |
| Pedidos e pedidos públicos do mesmo tipo (3.1) | o cliente (políticas existentes) | n/a | só leitura pelas políticas existentes; nada novo | Existente |
| `08-juridico.md` | n/a | n/a | juntar o novo tratamento (seguros declarados, "Saúde" tratado como dado normal) ao briefing do jurista | Pendente jurídico |

## Métrica de sucesso (do 01-business, piloto de 3 a 5 mediadores, amostra pequena)

- Ativação: 40% ou mais dos clientes do piloto com 1 seguro ou mais com data nas 2 primeiras semanas; abaixo de 20% a feature morre ou volta a vista por tipo.
- Retorno: 1 em 5 avisos leva a abrir a app em 7 dias; 1 em 10 termina num pedido novo até à data. Sem email, o retorno esperado é menor: o piloto deve saber.
- Medição (agregada, sem ler seguros): contagens de clientes com seguros e de avisos abertos, no servidor (novo, a definir no plano).

## Decisões em aberto

| Decisão | A | B | C | Recomendação |
| --- | --- | --- | --- | --- |
| D1. Recorte (gate 1) | Só vista por tipo: reagrupa pedidos, sem dados novos; não traz retorno | **B desta spec**: seguros declarados e avisos | Como o roadmap, com extração da apólice: depende da 004b com IA e do parecer; esforço 5 em 5 | **B**. Se for A, descartam-se as histórias 1 a 4 e 6; se C, B é a base e junta-se a extração depois |
| D2. Partilha com o escritório | V1 sem partilha: só o cliente vê (esta spec) | Partilha opcional por seguro, com consentimento novo | Partilha automática com escritórios com acesso | **A**: evita consentimento novo e parecer. Se for B, juntar uma coluna de partilha, política de leitura do escritório e fluxo de consentimento; as histórias 1 a 6 não mudam; muda "fora de âmbito" e a tabela de dados; nota ao piloto: o mediador não ganha nada diretamente |
| D3. Canal dos avisos | Só sino até haver Brevo (esta spec) | Sino e email desde já | Adiar a feature até haver email | **A**, com a ressalva do retorno menor. Se for B, juntar o envio por email ao mesmo passo da tarefa (marcas já separam por canal se a coluna for por canal; ver plano) |
| D4. Seguradora | Lista de referência + "Outra" com texto (esta spec) | Texto livre sempre | Só a lista | **A**: dados limpos sem bloquear seguradoras fora da lista |
| D5. Renovação já passada | O cliente atualiza à mão, com marca "Data a atualizar" (esta spec; a app não calcula datas) | Avançar sozinha 1 ano | Apagar o seguro | **A**: o 01-business exclui o cálculo automático (data errada gera avisos errados). Pode custar seguros "esquecidos" na lista |
| D6. Tipo "Saúde" | Incluído, tratado como dado normal (esta spec) | Excluído da V1 | Incluído com texto de privacidade extra | **A**, e levar ao jurista; mudar para B é filtrar um tipo na lista |
