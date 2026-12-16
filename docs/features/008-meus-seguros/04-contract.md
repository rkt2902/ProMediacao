# 04 Contrato 008: Os meus seguros (servidor para a app)

Servidor da 008: migração `supabase/migrations/20261216120000_008_client_insurances.sql` (**NÃO APLICADA** até o lead a aplicar no gate 3). Testes: `supabase/tests/008_isolation_matrix.sql` (28 linhas; local a 16/12: 28 PASS, 0 FAIL). Spec: `02-spec.md`; plano: `04-plan.md` (tarefa S1).

## Regras comuns

- Todas as RPCs: `SECURITY DEFINER`, `search_path` vazio, 1 só assinatura, sem EXECUTE para `anon`; `authenticated` com EXECUTE. Chamar pelo `rpc()` normal (POST).
- Identidade sempre de `auth.uid()`; nenhuma RPC recebe o id do cliente.
- A app **não tem acesso direto** à tabela `client_insurances` (nem leitura): tudo por RPC.
- Erros: a app decide pelo `message` do `PostgrestException` (código estável em inglês); `code` = SQLSTATE; `details` = campo ou valor quando indicado. Nunca mostrar `message` ao utilizador.
- Papéis: só `cliente`. Mediador e admin: as **leituras** devolvem 0 linhas e as **ações** dão `not_authorized`. As rotas `/cliente/seguros*` não existem para eles (spec, "Sem permissão").
- Conta em carência (007a): o pré-pedido da API já recusa tudo com HTTP 403 e `account_deletion_pending` (como hoje). As RPCs desta feature também o fazem por si (mesmo código). A app trata-o como hoje: vai para o ecrã da carência.
- Datas: `date` = dia de **Lisboa**, sem hora. A app nunca calcula "hoje" nem os dias: usa `days_left` e `needs_update`, que vêm do servidor.
- Dinheiro: `numeric` com 2 casas, em euros. Sem prémio = `null`.

### Erros

| message | SQLSTATE | details | Quando | Texto na app |
| --- | --- | --- | --- | --- |
| `not_authorized` | 42501 | | sem sessão, não é cliente, conta apagada | (não acontece nas rotas do cliente) |
| `account_deletion_pending` | 42501 | | conta em carência | ir para o ecrã da carência |
| `not_found` | P0002 | | id inexistente, nulo ou **de outro cliente** (igual nos três casos, 3.4) | "Este seguro já não existe" + lista |
| `invalid_input` | 22023 | `type` \| `insurer` \| `insurer_other` \| `renewal_date` \| `annual_premium` \| `note` \| `idempotency_key` | campo inválido (ver regras abaixo) | erro no campo (`renewal_date`: "Confirme a data de renovação") |
| `idempotency_key_reused` | 22023 | | a mesma chave de criação com outro conteúdo | gerar chave nova e voltar a guardar (erro de programação) |
| `insurance_limit` | 54000 | `30` (o limite) | criar o 31.º seguro | "Chegou ao limite de 30 seguros. Apague um para adicionar outro." |

Ordem das verificações: papel/carência → existência do seguro (editar, apagar, ler) → campos → chave → limite. Num seguro de outro cliente a resposta é sempre `not_found`, mesmo com dados inválidos.

## Linha de seguro (CLIENT_INSURANCE_ROW)

| coluna | tipo | notas |
| --- | --- | --- |
| `insurance_id` | uuid | id do seguro (rota `/cliente/seguros/:id`) |
| `type_code` | text | código de `insurance_types` (o mesmo de pedidos e pedidos públicos) |
| `type_name` | text | "Automóvel", "Saúde", … |
| `insurer` | text | código da lista ou `outra` |
| `insurer_label` | text | rótulo da lista, ou o nome escrito quando `outra` (mostrar sempre este) |
| `insurer_other` | text \| null | o nome escrito com `outra`; null nos outros |
| `renewal_date` | date | data indicada pelo cliente ("12 de março de 2027") |
| `days_left` | int | `renewal_date` − hoje (Lisboa). ≥ 2: "Renova em {N} dias"; 1: "Renova amanhã"; 0: "Renova hoje"; < 0: "Data passada há {−N} dias" |
| `needs_update` | bool | `true` quando a data já passou (`days_left < 0`): secção **"Data a atualizar"** (2.2) e aviso "Esta data já passou" no formulário (1.2) |
| `annual_premium` | numeric \| null | prémio anual em € |
| `note` | text \| null | nota (já aparada) |
| `created_at`, `updated_at` | timestamptz | |

## RPCs

### `get_client_insurance_options()`

→ 1 linha: `(types jsonb, insurers jsonb, max_insurances int, insurances_count int, insurer_other_max int, note_max int, premium_max numeric, today date, renewal_min date, renewal_max date)`

- `types`: `[{value, label, public_request}]` os tipos ativos (hoje 13), pela ordem do catálogo. `public_request = true` só em Automóvel e Multirriscos Habitação (para o "Pedir propostas", 5.1).
- `insurers`: `[{value, label}]` as seguradoras de referência (hoje 20, incluindo Real Vida, MetLife, BNP Paribas Cardif e Médis) e `outra` ("Outra") sempre no fim. É dado do servidor: a app não tem lista própria.
- `max_insurances` 30, `insurances_count` (quantos o cliente já tem: a app pode desativar "Adicionar seguro" no limite), `insurer_other_max` 60, `note_max` 200, `premium_max` 99999.99.
- `today`, `renewal_min` (= hoje − 1 ano), `renewal_max` (= hoje + 2 anos): limites do seletor de data (Lisboa).
- Não cliente: 0 linhas.

### `list_my_client_insurances()`

→ `setof CLIENT_INSURANCE_ROW`, já na ordem da lista (2.2): primeiro as datas de hoje em diante, a mais próxima primeiro; depois as passadas (`needs_update = true`), a que passou há menos tempo primeiro. A app só separa o bloco "Data a atualizar" no ponto em que `needs_update` passa a `true`. Sem paginação (máx. 30). 0 linhas = vazio (2.3). Não cliente: 0 linhas.

### `get_my_client_insurance(p_id uuid)`

→ 1 linha CLIENT_INSURANCE_ROW. `not_found` se não existe, é nulo ou é de outro cliente (3.4, 4.5).

### `create_client_insurance(p_idempotency_key uuid, p_type_code text, p_insurer text, p_insurer_other text, p_renewal_date date, p_annual_premium numeric default null, p_note text default null)`

→ CLIENT_INSURANCE_ROW + `replayed boolean`

- `p_idempotency_key`: gerada **uma vez ao abrir o formulário** e reenviada igual em "Tentar de novo" e no toque duplo (1.4). A mesma chave com o mesmo conteúdo devolve o mesmo seguro com `replayed = true` (sem criar outro, mesmo no limite). Com outro conteúdo: `idempotency_key_reused`.
- Regras (servidor; a app pode validar antes, mas o servidor decide):
  - `p_type_code`: tipo ativo (`type`).
  - `p_insurer`: código ativo da lista (`insurer`). Com `outra`, `p_insurer_other` é obrigatório: aparado, espaços seguidos juntos, 1 a 60 caracteres, sem `<` nem `>` (`insurer_other`). Com outro código, `p_insurer_other` é ignorado.
  - `p_renewal_date`: obrigatória, entre hoje − 1 ano e hoje + 2 anos, inclusive, dias de Lisboa (`renewal_date`). Data passada dentro do intervalo grava (a linha vem com `needs_update = true`: mostrar "Esta data já passou").
  - `p_annual_premium`: opcional; > 0, ≤ 99 999,99 e no máximo 2 casas decimais (`annual_premium`).
  - `p_note`: opcional; aparada (só espaços = sem nota), até 200 caracteres, sem `<` nem `>` (`note`).
  - Limite: 30 seguros por cliente (`insurance_limit`, details `30`), contado no servidor com bloqueio por cliente.

### `update_client_insurance(p_id uuid, p_type_code text, p_insurer text, p_insurer_other text, p_renewal_date date, p_annual_premium numeric default null, p_note text default null)`

→ CLIENT_INSURANCE_ROW + `date_changed boolean`

- Substitui **todos** os campos editáveis (a app manda o formulário inteiro; `null` em prémio ou nota apaga-os).
- `not_found` antes de qualquer validação (seguro de outro, inexistente ou apagado).
- As mesmas regras da criação, com uma exceção: um tipo, seguradora ou **data que não mudam** não são revalidados (um seguro com a data passada há mais de 1 ano pode ter a nota editada; mudar a data obriga ao intervalo −1/+2 anos).
- `date_changed = true`: os avisos desse seguro recomeçam para a data nova (3.2, 4.4). Editar sem mudar a data não repete avisos.

### `delete_client_insurance(p_id uuid)`

→ `(insurance_id uuid, deleted boolean, notifications_deleted int)`

- Apaga de vez o seguro e os seus avisos **por ler** (3.3). Os avisos já lidos ficam no sino; abri-los dá `not_found` ("Este seguro já não existe", 4.5).
- Repetir (toque duplo, rede) dá `not_found`: a app trata `not_found` depois de "Apagar" como sucesso.

### `find_my_client_insurances(p_type_code text, p_insurer text default null, p_insurer_other text default null)`

→ `setof CLIENT_INSURANCE_ROW` (mesma ordem da lista). Para o atalho "Já tenho este seguro" (6.2): 1 linha ou mais = perguntar "Já tem este seguro registado. Quer abri-lo?" (abrir a primeira).

- Compara tipo e seguradora. `p_insurer` null = qualquer seguradora do tipo (pedido concluído da 005a, sem seguradora). `outra` com `p_insurer_other`: o nome sem maiúsculas nem espaços nas pontas; `outra` sem nome = qualquer "Outra".
- Pré-preenchimento (6.1): o código da seguradora da oferta escolhida (006b, `insurer`/`insurer_other` da oferta) é o mesmo desta lista e pode ir tal como está para `?seguradora=`.
- Não cliente, ou `p_type_code` nulo: 0 linhas.

## "Pedidos do mesmo tipo" (3.1)

Nada de novo no servidor: `list_my_requests` (002/005a) e `list_my_public_requests` (006a/006b) já devolvem `type_code`; a app filtra pelo `type_code` do seguro e abre os ecrãs que já existem.

## Avisos no sino (story 4)

| kind | Quando | Título | Corpo | object |
| --- | --- | --- | --- | --- |
| `renovacao_60` | a primeira corrida diária com a renovação a 31 a 60 dias (em uso normal: exatamente aos 60) | "Renovação a {data}: {tipo}" (ex. "Renovação a 9 jan 2027: Automóvel") | "Data indicada por si. Abra o seguro para ver ou atualizar os dados." | `object_type = 'client_insurance'`, `object_id` = id do seguro |
| `renovacao_30` | a primeira corrida com a renovação a 0 a 30 dias (normal: aos 30) | igual ao de 60 | igual | igual |

- Tarefa `client-insurances-tick`, 1 vez por dia às 08:07 UTC. No máximo 1 aviso por seguro em cada corrida; cada aviso sai uma só vez por data de renovação. Um seguro registado já a menos de 60 dias recebe só o aviso aplicável (4.3). Nunca para datas passadas. Contas em carência não recebem (4.6).
- `{data}`: data curta do DESIGN.md, dia sem zero à esquerda e mês abreviado ("9 jan 2027"). `{tipo}`: nome do tipo. Sem contagem de dias (gate 2, DD1 A: não fica errado se for lido dias depois). Os avisos **não** têm prémio, seguradora nem nota.
- Abrir: `object_type = 'client_insurance'` → `/cliente/seguros/{object_id}`; com `not_found` mostrar "Este seguro já não existe" e a lista (4.5).
- Lidos e por ler pelas RPCs do sino que já existem (`list_my_notifications`, `set_notification_read`).

## Alterações à 007a (apagar a conta)

- `get_account_deletion_preview()` ganha a coluna **`insurances int`** no fim (as outras colunas não mudam): "N seguros registados" na página de consequências (0 = sem a linha).
- Durante a carência os seguros ficam escondidos (tudo recusado com `account_deletion_pending`) e sem avisos; "Cancelar o apagamento" devolve-os intactos.
- No fim da carência o servidor apaga os seguros e os seus avisos e inclui-os na verificação "0 linhas". Nada muda em `get_my_account_deletion()` (as contagens do momento do pedido continuam as mesmas).
- Textos da página de consequências: com a linha "Seguros registados" e a frase "Os avisos de renovação dos seus seguros param." (03-design.md), a versão do texto passa a **`v0.2`** (migração `20261216130000_008b_deletion_text_v02.sql`, decisão do lead B). A app continua a ler `consequences_version` de `get_account_deletion_preview()` e a mandá-la igual; nada a mudar no código. Pedidos já em carência com `v0.1` não são afetados.
