# 02 Spec: 007 Apagar a conta

**Problema:** o cliente não consegue apagar a conta nem os dados que a plataforma guarda dele, e sem isso não se pode abrir o registo a pessoas reais (RGPD, art. 17.º).

**Objetivo:** o cliente apaga a conta sozinho, com uma confirmação forte e uma carência, e a plataforma apaga ou anonimiza tudo o que não tem de conservar, deixando prova mínima e sem dados pessoais legíveis.

Valores por defeito abaixo = recomendações das Decisões em aberto (D1 a D8); mudam se o Henrique escolher outra opção. **[parecer]** = depende do jurista.

## Fases

- **007a (cliente):** stories 1 a 6. Novo: tarefa agendada, função de servidor, ecrã, emails.
- **007b (só se D4 ≠ A):** mediador e admin. Fora da 007a.
- Depende da 006b (tabelas de ofertas e escolhas) estar aplicada para a função de apagamento as cobrir.

## User stories

1. Como cliente, quero pedir o apagamento da minha conta, para sair da plataforma e levar os meus dados.
   - Dado um cliente com sessão iniciada, Quando abre "A minha conta" e escolhe "Apagar a minha conta", Então vê o que vai ser apagado, o que fica e porquê, e quantos escritórios, pedidos e ficheiros tem (contagens, sem nomes de documentos).
   - Dado o ecrã de consequências, Quando escreve a palavra pedida ("APAGAR") e toca no botão destrutivo, Então o pedido só avança com sessão iniciada há menos de 10 minutos (senão pede novo link por email) e o botão fica "A pedir…" sem duplo envio.
   - Dado o pedido aceite, Quando o servidor responde, Então a conta passa a "em apagamento" com a data prevista, e o cliente vê essa data e "Cancelar o apagamento".
   - Dado um mediador ou admin, Quando abre a sua conta, Então não vê esta opção (007a).

2. Como cliente, quero poder desistir durante a carência, para corrigir um engano.
   - Dado "em apagamento", Quando toca em "Cancelar" (na app ou no link do email), Então a conta volta ao normal, as concessões já retiradas **não** voltam (tem de dar acesso de novo) e é enviado email "Apagamento cancelado".
   - Dado o início da carência, Então de imediato: sessões noutros aparelhos terminam, todas as concessões ativas e pendentes passam a retiradas (motivo `conta_apagada`), pedidos públicos abertos são cancelados e ofertas por escolher descartadas, pedidos que ainda não foram enviados ao escritório são cancelados.
   - Dado "em apagamento", Quando inicia sessão, Então só vê o ecrã da carência (data, cancelar, sair); nada mais é acessível.

3. Como cliente, quero que no fim da carência os meus dados desapareçam, para ter a certeza de que saí.
   - Dado o fim do prazo, Quando a tarefa agendada corre, Então numa só operação atómica e repetível: apaga os objetos do Storage e as linhas dos meus ficheiros, respostas, rascunhos, notificações, pedidos públicos (respostas, resumo, marcas, ofertas), e anonimiza o perfil.
   - Dado o perfil anonimizado, Então o nome passa a "Conta apagada", o email deixa de existir em claro (substituído por identificador sem relação com o original), `auth.users` é apagado e o email original pode registar-se de novo como conta nova.
   - Dado o que se **conserva** (D2, **[parecer]**): aceitações do aviso de privacidade e registos de consentimento (`privacy_notice_acceptances`, `consent_audit`, só identificadores e versões, fundamento: prova do consentimento) e as auditorias de pedidos (`request_audit`, `public_request_audit`: ações e datas, sem conteúdo). Quando falhar uma etapa, Então nada fica meio apagado: repete-se na corrida seguinte e a falha fica registada.
   - Dado o apagamento concluído, Então uma verificação automática confirma 0 linhas com o meu identificador fora das conservadas e 0 objetos no Storage.

4. Como cliente, quero saber o que acontece nos escritórios, para decidir com informação.
   - Dado o ecrã de consequências, Então diz, em linguagem simples: os escritórios deixam de ver os meus dados logo que peço; o que um escritório já descarregou ou exportou fica com ele e posso pedir-lhe diretamente que o apague **[parecer]**; pedidos já em análise ou enviados às seguradoras seguem a regra de D3.
   - Dado um escritório com concessão ativa, Quando a carência começa, Então o mediador deixa de ver o cliente e os ficheiros (como numa retirada), e recebe uma notificação sem dados pessoais ("Um cliente retirou o acesso", como na retirada da 001; sem nome nem email).
   - Dado um pedido em curso (documentos enviados, em análise), Quando começa a carência, Então o escritório vê "Sem acesso" e não consegue abrir ficheiros novos; o histórico de contagens mantém-se, anonimizado.
   - Dado um pedido nascido de uma oferta escolhida (006b) à espera do prémio firme, Quando a carência começa, Então fica "Terminou: o cliente já não está na plataforma", sem dados do cliente.
   - Dado um pedido público com ofertas, Quando a carência começa, Então os escritórios que já deram oferta veem "Pedido terminado" (sem motivo) e a oferta deixa de ser editável.

5. Como cliente, quero receber email em cada passo, para ter prova e poder reagir.
   - Dado o pedido aceite, Então recebe no email da conta, em minutos: data prevista, o que será apagado e o que fica, e o link "Cancelar" (válido até ao fim da carência, uso único).
   - Dado o fim do apagamento, Então recebe um último email "Conta apagada" (único tratamento do email depois de apagado; não é guardado em lado nenhum).
   - Dado o envio falhar, Então o pedido mantém-se válido, a falha é repetida (3 tentativas) e a app mostra o estado "em apagamento" na mesma; sem email o cancelamento continua possível na app.
   - Dado o prazo, Então o apagamento definitivo ocorre no máximo 1 mês depois do pedido (por defeito 7 dias, D1); nunca antes do fim da carência.

6. Como responsável pela plataforma, quero registo e isolamento, para provar o que foi feito sem expor dados.
   - Dado qualquer passo (pedido, cancelamento, retirada de concessões, conclusão, falha), Então fica uma linha em `account_deletion_audit` (novo) só com identificador pseudónimo, ação, contagens e data; sem nome, email, nem conteúdo.
   - Dado qualquer utilizador autenticado, Quando lê a auditoria ou o estado de apagamento de outro, Então 0 linhas; o cliente só vê o seu estado; o admin vê só contagens agregadas (pedidos, concluídos, falhados), nunca identificadores.
   - Dado um anónimo, Então não pode chamar nenhuma função desta feature; a função de apagamento definitivo só corre com a service role.
   - Dado uma tabela nova com coluna de cliente (de uma feature futura), Quando corre o teste de cobertura, Então falha se não estiver tratada pela função de apagamento (regra para a 006b e seguintes).

## Fora de âmbito

- Apagar contas de mediador e de admin, e apagar um escritório (007b, D4).
- Exportar os dados do cliente (portabilidade, art. 20.º) (D7).
- Reativar uma conta depois da carência; recuperar dados apagados.
- Apagamento parcial (só ficheiros, só um escritório): já existe nas 001 e 003.
- Forçar os escritórios a apagar cópias já descarregadas ou exportadas.
- Painel de admin com pedidos de apagamento; avisos push.
- Apagar dados em cópias de segurança do fornecedor antes da sua rotação normal (declarar no texto de consequências **[parecer]**).

## Estados a cobrir

| Estado | Comportamento |
| --- | --- |
| Vazio | Conta sem escritórios, pedidos nem ficheiros: o ecrã diz "Não há nada guardado além da conta" e o fluxo é o mesmo |
| A carregar | As contagens do ecrã de consequências carregam com esqueleto; o botão destrutivo só ativa depois de carregar e de escrever a palavra; "A pedir…" depois |
| Erro | Falha ao pedir: nada mudou, "Não foi possível pedir o apagamento. Pode tentar de novo: não fica repetido."; falha a meio da execução: repete-se sozinha e fica na auditoria |
| Offline | Ecrã legível; botão destrutivo desativado com "Precisa de ligação para apagar a conta"; nunca fica na fila local |
| Sem permissão | Mediador e admin não veem a opção; link de cancelamento caducado, usado ou de outra conta: "Este link já não é válido" sem dizer porquê |
| Conteúdo longo | Muitos escritórios, pedidos ou ficheiros: contagens, nunca listas completas; email de cliente muito longo cortado com reticências no ecrã |
| Em apagamento | Só o ecrã da carência: data, "Cancelar o apagamento", "Sair"; link mágico novo leva a esse ecrã |
| Concluído | Sessão terminada; o link antigo leva a "Conta apagada"; novo registo com o mesmo email é uma conta nova |

## Dados e permissões

| Dado | Lido por | Escrito por | Regra (RLS) | Novo? |
| --- | --- | --- | --- | --- |
| Estado do apagamento (`account_deletions`: pedido, data prevista, estado, token de cancelamento em hash) | O próprio cliente (estado); ninguém mais | Só funções `request/cancel_account_deletion` (cliente) e a tarefa (service role) | RLS ativo; SELECT só `client_id = auth.uid()`, sem INSERT/UPDATE diretos; sem EXECUTE para anon | Novo |
| Auditoria do apagamento (`account_deletion_audit`) | Ninguém pela app; admin só agregados por função | Só funções (INSERT); imutável como `consent_audit` | RLS sem políticas; trigger contra UPDATE/DELETE | Novo |
| `profiles`, `auth.users` | O próprio | Função de apagamento (anonimiza e apaga) | Perfil anonimizado mantém o `id` para as FKs `restrict` dos registos conservados | Alterado |
| `client_files` e objetos do bucket `request-files` | Cliente; mediador com concessão | Função de apagamento (service role para o Storage) | Apagados no fim; retirados do acesso do escritório no início | Existente |
| `requests`, `request_items`, `request_files`, `request_item_answers`, `request_submissions`, `request_recipients`, rascunhos e fichas (004a: reviews, form_fields, readings, exports) | Cliente; escritório destinatário com concessão | Função de apagamento | Pedidos não enviados: apagados. Enviados ao escritório: D3 **[parecer]** | Existente |
| `consent_grants`, `client_office_notes` | Cliente; escritório | Função (retira concessões já no início) | Notas do escritório sobre o cliente: D2 **[parecer]** | Existente |
| `public_requests` (respostas, resumo, marcas), ofertas e escolhas (006b), `client_request_batches`, `notifications` | Titular; escritório só o resumo | Função de apagamento | Apagados; ofertas dos escritórios ficam sem cliente e sem resumo | Existente (ofertas: novo na 006b) |
| `privacy_notice_acceptances`, `consent_audit`, `request_audit`, `public_request_audit` | Cliente lê as suas aceitações enquanto existir; auditorias ninguém | Só INSERT, já imutáveis | Conservados sem dados pessoais legíveis; prazo D2 **[parecer]** | Existente |
| `private.pending_registrations`, `register_attempts`, `send_throttle` | Ninguém | Funções | Registos pendentes do utilizador apagados; contadores de hash já expiram em 1 dia | Existente |

## Decisões em aberto

| Decisão | A | B | C | Recomendação |
| --- | --- | --- | --- | --- |
| D1. Prazo de carência | Apagar já: sem arrependimento, nada a gerir | 7 dias com cancelamento: o acesso dos escritórios cai logo, os dados saem ao fim; cobre engano e sessão roubada; exige tarefa agendada | 30 dias: mais folga, perto do limite legal de 1 mês (risco de falhar o prazo) | **B** (7 dias) |
| D2. O que conservar e por quanto tempo **[parecer]** | Só prova de consentimento e aviso (identificadores e versões) + auditorias sem conteúdo, 5 anos; notas do escritório apagadas | Como A mas com o prazo máximo de prescrição que o jurista indicar (ex.: 10 anos); notas conservadas pelo escritório | Nada: apagar tudo, incluindo prova de consentimento. Contra: perde defesa em litígio e prova ao regulador | **A** com o prazo a confirmar pelo jurista (pergunta 6) |
| D3. Pedidos já enviados ao escritório (etapas 2 a 4) **[parecer]** | Apagar tudo na plataforma; o escritório fica com o que já descarregou ou exportou (coerente com a retirada da 001). Contra: pode colidir com deveres de conservação do mediador | Conservar o pedido e os ficheiros do pedido 30 dias para o escritório exportar a ficha, depois apagar | Conservar o pedido anonimizado (sem cliente, sem ficheiros) só com contagens e datas, e apagar os ficheiros | **A** até ao parecer (perguntas 5 e 7); mudar para B ou C só se o jurista o exigir |
| D4. Mediador e admin também podem apagar | Fora de âmbito: o admin remove-os à mão; têm vínculo ao escritório e deveres próprios | 007b: o mediador pede, o escritório mantém os dados do cliente e transfere ou anonimiza a autoria. Mais trabalho | Admin apaga qualquer conta num painel. Contra: o admin não deve ver dados | **A** agora; reavaliar na fase B do piloto com mediadores externos |
| D5. Confirmação forte | Palavra "APAGAR" + sessão recente (10 min) + email com cancelamento | Link por email obrigatório antes de começar (prova de posse da caixa de correio). Contra: depende do Brevo logo no 1.º passo | Palavra + palavra-passe | **A** (clientes não têm palavra-passe; a carência e o email cobrem o resto) |
| D6. Se os escritórios são avisados | Notificação neutra "um cliente retirou o acesso", igual à retirada (sem dados) | Mensagem explícita "conta apagada" com a data. Contra: revela um facto sobre o cliente a quem já o conhecia, útil para o escritório cumprir os seus deveres | Nenhum aviso: o escritório vê só "Sem acesso" | **A** (coerente com 001; B só se o parecer exigir) |
| D7. Exportar os meus dados antes de apagar | Fora de âmbito (o arquivo já permite descarregar ficheiros um a um) | Botão "Descarregar tudo" (zip) antes de confirmar. Contra: peso e superfície de ataque, a sessão de apagamento deixa de ser curta | Obrigatório antes de apagar. Contra: fricção, contra o espírito do art. 17.º | **A** agora; B depois se o parecer o pedir (art. 20.º) |
| D8. Ofertas dadas por escritórios a pedidos que terminam | Mantidas sem resumo nem cliente, só contagens (métrica da 006c) | Apagadas junto do pedido | Mantidas 30 dias para o escritório ver o resultado | **B** (sem cliente, a oferta não tem uso; contadores ficam agregados) |
