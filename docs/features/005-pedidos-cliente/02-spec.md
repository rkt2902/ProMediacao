# 02 Spec: 005 O cliente inicia pedidos (ligação do escritório, registo sem convite, vários escritórios, ecrã por pedido)

**Problema:** Só o mediador cria pedidos e só convida quem já conhece; o cliente não pode pedir sozinho, nem chegar a um escritório novo, nem pedir a mais do que um sem reenviar tudo.

**Objetivo:** O cliente chega a um escritório pela ligação que o mediador partilha, pede um ou vários seguros a um ou mais escritórios, dá o consentimento de cada um antes de o pedido sair, e vê num ecrã por pedido a quem foi enviado e em que estado está.

Pressupostos (gate 1; decisão de 03/12 sobre o âmbito completo): **D2** ligação/código por escritório, sem diretório nem pesquisa (007); **D3** registo sem convite só por essa ligação, com confirmação de email e limites (o registo público geral continua desligado); **D4** cada escritório vê só o seu destinatário, nunca os outros. Propostas ficam na 006. Clientes reais só depois do parecer jurídico; email real (Brevo) e parecer não bloqueiam a construção, são pré-requisitos de uso real (Riscos).

Já existe (não se especifica): `requests.origin` com `'cliente'`, `request_recipients`, `proposals` (só estrutura), `consent_grants` (ativa/retirada, `reaccept_grant`), pedidos, itens, respostas, arquivo e envio (002/003), "Os meus pedidos" e ecrã do pedido (`lib/features/client_requests/`), link mágico e convite (001), sino. **Novo:** ligação do escritório, função de registo por ligação, criar pedido pelo cliente, consentimento dado pelo cliente a um escritório novo, limites, ecrã agregado por pedido.

## Modelo (resumo, sem esquema)

- **Ligação do escritório**: código aleatório (não adivinhável), 1 ativo por escritório, o mediador copia, regenera (revoga a anterior) ou pausa.
- **Pedido do cliente**: tipos de seguro (1 ou mais) + nota opcional + escritórios (1 a 3). Cria 1 pedido por tipo e escritório (`origin = 'cliente'`, 1 destinatário), ligados pelo mesmo `batch_id`. Cada escritório só vê o seu pedido (decisão 1).
- **Ecrã por pedido** (cliente): agrupa os pedidos do mesmo envio e tipo; mostra a cada escritório o estado (etapa 1 a 4 da 002/003), e um espaço reservado "Propostas" (vazio até à 006).

## Fases de entrega propostas

| Fase | Conteúdo | Stories |
| --- | --- | --- |
| 005a | Cliente existente cria pedido a escritório(s) onde já tem concessão ativa; ecrã por pedido com "a quem foi enviado" | 1, 5 |
| 005b | Ligação do escritório, registo por ligação, consentimento a escritório novo, limites e travões | 2, 3, 4, 6 |
| 005c | Pedido a vários escritórios no mesmo envio, incluindo cola de uma 2.ª ligação | 1 (3 escritórios), 3.3 |

Sem dependências cruzadas entre 005a e 005b; a 005c precisa de ambas. Cada fase passa por QA e gate próprio. Matriz de isolamento (story 7) cresce a cada fase.

## User stories

1. **Cliente existente, novo pedido.** Como cliente com conta, quero criar um pedido a um ou mais escritórios, para não esperar que o mediador o crie.
   - 1.1 Dado "Os meus pedidos", Então há "Novo pedido"; Quando o abro, escolho 1 ou mais tipos (catálogo da 002), nota opcional (máx. 500) e os escritórios.
   - 1.2 Dado a escolha de escritórios, Então só listo aqueles com concessão ativa **comigo** (e, na 005b/c, o que entro por ligação); não há pesquisa nem lista de outros escritórios.
   - 1.3 Dado um escritório sem concessão ativa (pendente, recusada ou retirada), Então não é escolhível e diz porquê ("Sem acesso ativo"; retirada: oferece `reaccept_grant`, com o texto de consentimento, antes de poder escolher).
   - 1.4 Dado "Enviar pedido" com pelo menos 1 tipo e 1 escritório, Então o servidor revalida tudo (concessão ativa, limites 6.1 a 6.3) e cria os pedidos atomicamente; sem confirmação do servidor não aparece como enviado; duplo toque não duplica.
   - 1.5 Dado o envio, Então cada mediador do escritório destinatário com concessão ativa recebe 1 notificação ("<Cliente> iniciou um pedido de <tipo>") sem dados de saúde; o pedido aparece-lhe com a etiqueta "Pedido pelo cliente"; auditoria como na 002.
   - 1.6 Dado o pedido criado, Então o cliente fica no ecrã por pedido e responde aos itens como na 003 (os itens vêm do catálogo do tipo; documentos já no arquivo são sugeridos como na 003 4.1, o que poupa reenviar a cada escritório).

2. **Mediador, ligação do escritório.** Como mediador, quero uma ligação para partilhar com clientes, para os trazer à plataforma sem convite individual.
   - 2.1 Dado Clientes (grupo "A sua conta e o escritório"), Então vejo a ligação, "Copiar", "Regenerar", "Pausar/Retomar" e o número de registos e pedidos vindos dela (agregado, sem nomes).
   - 2.2 Dado "Regenerar", Então confirmação ("A ligação anterior deixa de funcionar"); a anterior responde "Ligação inválida" de imediato.
   - 2.3 Dado "Pausar", Então a ligação não aceita registos nem novos pedidos de quem a usa, mas clientes já ativos não são afetados.
   - 2.4 Dado um pedido vindo da ligação, Então o mediador só vê o seu pedido e o cliente (nome, email, após consentimento); nunca que existem outros pedidos do cliente a outros escritórios (D4).
   - 2.5 Dado uma recusa (decisão 3), Então o cliente vê no seu pedido "Este escritório não pode aceitar este pedido", sem motivo.

3. **Cliente novo pela ligação.** Como pessoa sem conta, quero abrir a ligação do escritório e registar-me, para pedir um seguro sem esperar convite.
   - 3.1 Dado a ligação válida, Quando a abro sem sessão, Então vejo só o nome do escritório, o que acontece aos meus dados e "Continuar com o email"; nada mais do escritório é revelado. Ligação inválida, pausada ou regenerada: "Esta ligação já não está disponível. Peça outra ao escritório", sem distinguir os casos.
   - 3.2 Dado o email e o nome, Então recebo um link mágico; o registo cria sempre o papel cliente (nunca mediador nem admin; um email já existente de mediador/admin recebe a mesma resposta neutra e nenhuma ligação ao escritório). Resposta idêntica exista ou não conta (sem enumeração de emails).
   - 3.3 Dado o link mágico confirmado (confirmação de email obrigatória), Então entro na app, vejo o texto de consentimento com o **nome do escritório** (versão atual), e só ao aceitar fica a concessão ativa; sem aceitar não há pedido, nem o escritório me vê. "Recusar" cancela e nada fica visível ao escritório.
   - 3.4 Dado cliente já existente (mesmo email), Quando abre a ligação de um escritório novo, Então entra com sessão (ou link mágico) e passa direto ao consentimento desse escritório; mesma conta, sem duplicar.
   - 3.5 Dado o consentimento, Então abre "Novo pedido" com esse escritório já escolhido; o cliente pode ainda escolher outros onde tem concessão (005c).
   - 3.6 Dado uma 2.ª ligação, Quando o cliente cola o código/ligação em "Adicionar escritório", Então vê o consentimento desse escritório, e o escritório passa a ser escolhível; um código inválido dá a mensagem de 3.1.

4. **Consentimento por escritório.** Como cliente, quero decidir escritório a escritório, para ser sempre dono dos meus dados.
   - 4.1 Dado um pedido a 2 ou 3 escritórios, Então nenhum pedido sai para um escritório sem concessão ativa nesse momento; o pedido a vários nunca dá acesso cruzado.
   - 4.2 Dado "Com quem partilho" (001), Então lista todos os escritórios, com retirada por escritório (tudo ou nada, decisão de 25/11); retirar a um não afeta os outros pedidos nem o outro escritório.
   - 4.3 Dado a retirada a meio, Então o ecrã do pedido mostra esse escritório como "Sem acesso" e deixa de mostrar o estado, sem tocar nos pedidos dos outros.

5. **Ecrã por pedido.** Como cliente, quero ver a quem enviei cada pedido e em que estado está, para saber o que falta e quem já respondeu.
   - 5.1 Dado um envio, Então o ecrã mostra o tipo, a data e uma linha por escritório (nome, estado: "Por responder", "Documentos enviados", "Em análise", "Enviado às seguradoras", ou "Sem acesso"/"Recusado").
   - 5.2 Dado um escritório, Então abrir a sua linha leva ao ecrã de resposta da 003 desse pedido (progresso e envio por escritório; enviar a um não envia aos outros).
   - 5.3 Dado o ecrã, Então tem a secção "Propostas" vazia ("Ainda sem propostas") reservada à 006; sem dados de propostas nesta feature.
   - 5.4 Dado "Os meus pedidos", Então os pedidos do mesmo envio e tipo aparecem agrupados (1 cartão com "n escritórios"), não em linhas soltas.

6. **Limites contra abuso.** Como equipa, quero travões, para que o registo aberto por ligação não gere spam nem suporte a mais.
   - 6.1 Por cliente: máx. **5 envios por 24 h** (cada envio com até 3 escritórios e 5 tipos), máx. **10 pedidos abertos** (etapa menor que 4), nota até 500 caracteres. Excedido: "Atingiu o limite de pedidos por hoje. Tente amanhã", nada criado.
   - 6.2 Por escritório (clientes vindos da ligação): máx. **10 registos por hora** e **50 por dia**, e **30 pedidos de clientes por dia**; excedido, o registo/pedido recebe "O escritório não está a aceitar novos pedidos neste momento", o mediador é notificado uma vez e a ligação mantém-se.
   - 6.3 Por origem: máx. **5 pedidos de registo por hora por IP** e **3 links mágicos por hora por email**; resposta neutra (3.2) mesmo quando limitado.
   - 6.4 Dado um pedido de cliente cujo email não foi confirmado, Então não é criado; sem sessão confirmada nada sai.
   - 6.5 Dado os limites, Então estão no servidor (não só na app), são constantes numa só configuração e cada bloqueio é auditado (sem dados pessoais) para o admin.
   - 6.6 Dado o admin, Então vê contagens agregadas por escritório (registos, pedidos, bloqueios) e pode **desativar a ligação de um escritório** em caso de abuso; nunca vê clientes nem pedidos.

7. **Isolamento (matriz testada contra a base de dados).**
   - Dados: escritórios A e B, MA, MB, C1 (ativa com A), C2 (ativa com A e B), C3 (pendente com A), C4 (retirada com A), C5 (sem concessão), admin, anónimo.

   | Quem | Ação | Esperado |
   | --- | --- | --- |
   | C2 | criar pedido a A e B no mesmo envio | permitido: 2 pedidos, cada um com 1 destinatário |
   | C1 | criar pedido a B (sem concessão), ou C3/C4/C5 a A | recusado |
   | C1 | criar o 6.º envio em 24 h; ou pedido em nome de outro cliente | recusado |
   | MA | ler pedidos de C2 destinados a B, ou saber que existem | 0 linhas |
   | MA | ler `request_recipients`, `batch_id` ou outras concessões de C2 com B | 0 linhas / sem informação cruzada |
   | MB | ler pedidos destinados a A | 0 linhas |
   | MA | gerir a ligação de B; ver ligação de outro escritório | recusado |
   | Anónimo | resolver código válido | só o nome do escritório; nada mais |
   | Anónimo | resolver >N códigos por minuto | limitado; nunca revela se um código existiu |
   | Anónimo / C5 | ler tabelas diretamente | recusado |
   | Registo por ligação | criar papel mediador ou admin | impossível |
   | Admin | ler pedidos, respostas, clientes, nomes ou emails | 0 linhas; só agregados |
   | C1 | retirar consentimento a A | pedidos a A deixam de ser legíveis por MA; os de C1 a outros escritórios mantêm-se |

   - Uma divergência bloqueia o fecho. Reutiliza as funções de concessão ativa da 001/003.

## Fora de âmbito

- Diretório, pesquisa de escritórios, anúncio aberto, escolha "automática" de escritórios (007).
- Propostas, comparação, aceitar proposta (006); só o espaço reservado (5.3).
- Registo público geral (continua desligado), login social, palavras-passe novas além das da 001.
- Mostrar a um mediador que o cliente pediu a outros, incluindo o número (D4).
- Cobrança por pedido, plano pago, qualificação do cliente ("lead score").
- Email e push de marketing; o email transacional (Brevo) segue a configuração da 002/003.
- Fundir contas, pedir a escritórios cujo código se perdeu (o cliente pede nova ligação ao mediador).
- Moderação central de clientes pelo admin (só desativar a ligação, 6.6).

## Estados a cobrir

| Estado | Comportamento |
| --- | --- |
| Vazio | "Os meus pedidos" sem pedidos: "Ainda não pediu nenhum seguro" com "Novo pedido". Sem escritório com concessão: "Ainda não tem escritórios. Use a ligação que o seu mediador lhe enviou" com "Adicionar escritório". Mediador sem registos pela ligação: "Ainda ninguém usou a ligação". Propostas: "Ainda sem propostas" |
| A carregar | Skeleton na lista de tipos e de escritórios; "A enviar…" no botão (bloqueado) até o servidor confirmar; ligação a validar: "A verificar a ligação…"; ecrã por pedido com skeleton por linha de escritório |
| Erro | PT-PT formal, sem termos técnicos, "Tentar de novo" no próprio elemento, sem perder o que foi escolhido: ligação inválida/pausada (3.1), limite atingido (6.1, 6.2), sem concessão a meio, tipo ou escritório já indisponível, falha de envio (nada criado), link mágico expirado ("Peça outro link"), consentimento recusado (4.2: sem pedido). Mensagens de limite/registo nunca revelam se o email existe |
| Sucesso | "Pedido enviado" só depois da confirmação do servidor, no ecrã por pedido (estado visível no elemento, sem toast repetido); registo: "Enviámos um link para o seu email" |
| Offline | Faixa `OfflineBar`; "Enviar pedido", "Copiar/Regenerar/Pausar" e o registo ficam bloqueados com a explicação na faixa; o que foi escolhido mantém-se; nunca mostrar como enviado o que o servidor não confirmou |
| Sem permissão | Pedido ou escritório sem concessão: "Sem acesso", sem revelar existência; mediador/admin que abra a ligação de cliente: só vê o ecrã neutro 3.1 |
| Conteúdo longo | Nome de escritório e nota com quebra de linha e reticências; muitos pedidos com scroll e botão "Enviar" sempre visível; "Os meus pedidos" paginado |
| Responsivo | Telemóvel, tablet e desktop; ecrã de ligação sem sessão utilizável nos três; admin só desktop e tamanho pequeno |

## Dados e permissões

| Dado | Lido por | Escrito por | Regra (RLS) | Novo? |
| --- | --- | --- | --- | --- |
| Ligação do escritório (código, estado, contadores) | Mediadores do próprio escritório; admin só agregados | Mediador do escritório (regenerar, pausar) via função; admin (desativar) | Código nunca devolvido a outro escritório; anónimo só resolve por função que devolve o nome | Novo |
| Resolução de código (anónimo) | Qualquer pessoa, só o nome do escritório | Função com limite de taxa | Resposta igual para inválido/pausado/revogado; sem listagem | Novo |
| Registo por ligação | n/a | Função de servidor (cria cliente, envia link mágico) | Papel fixo cliente; limites 6.2/6.3; resposta neutra | Novo |
| Concessão dada pelo cliente a um escritório novo | Cliente; mediador do escritório (só a sua) | Cliente (após ver o texto), via função | 1 aberta por cliente e escritório (índice 001); só com email confirmado e ligação válida | Alteração (001) |
| Pedido `origin = 'cliente'` + destinatário | Cliente titular; mediador do destinatário com concessão ativa | Cliente, via função (limites e concessão validados) | Mediador de B nunca lê pedido de A; `batch_id` não revela irmãos a mediadores | Alteração (002) |
| Ecrã por pedido (agrupamento) | Cliente titular | Derivado, só leitura | Só linhas do próprio cliente | Novo (leitura) |
| Notificação ao mediador de pedido novo | Mediador destinatário | Servidor | 0 linhas para cliente, admin, outro escritório | Alteração (003) |
| Auditoria (criação, registo, bloqueio de limite) | Mediadores do escritório (o seu); cliente (o seu); admin agregado | Só servidor | Só INSERT; sem dados de saúde | Alteração |
| Contadores de limite | Admin (agregado) | Servidor | Sem dados pessoais | Novo |

## Riscos e pré-requisitos de uso real

- Parecer jurídico (consentimento por escritório, dados de saúde, pedido a vários): sem ele, só dados de teste (regra em vigor).
- Email real (Brevo, domínio): sem ele o link mágico a clientes novos não sai fora de contas de teste; o Send Email Hook ainda por fechar.
- Suporte: pedidos frios chegam a mediadores sem triagem (mitiga: limites, pausa, recusa). O admin não vê dados e não consegue ajudar em casos concretos.
- Confiança dos mediadores: confirmar com os da fase B que aceitam clientes de outra ligação, antes de abrir a 005b/c a clientes reais.
- Métrica (bizdev): 005a 30% dos pedidos novos de clientes recorrentes nascem do cliente e >=3 clientes diferentes em 60 dias; 005b/c 2 de 3 a 5 mediadores aceitam e 20% dos clientes com mais de uma ligação pedem a um 2.º escritório em 90 dias.

## Decisões em aberto

| Decisão | A | B | C | Recomendação |
| --- | --- | --- | --- | --- |
| 1. Modelo do pedido a vários escritórios | 1 pedido por tipo e escritório, ligados por `batch_id` (RLS da 002/003 intacta; D4 por construção; o cliente responde a cada um, ajudado pelo arquivo) | 1 pedido com N destinatários e estado por destinatário (responde uma vez; mexe nas regras de ficheiros e etapas da 003, custo e risco de fuga maiores) | 1 pedido com N destinatários mas o envio copia as respostas | A. Mais seguro e barato; o "sem reenviar tudo" fica nas sugestões do arquivo. Rever na 006 se as propostas pedirem um pedido único |
| 2. Ligação do escritório | Código aleatório longo, sem prazo, regenerável e pausável | Expira em 30 dias e renova-se | Uma ligação por convite (uso único) | A. Simples de partilhar por cartão/WhatsApp; os limites do 6 cobrem o abuso |
| 3. Recusa do pedido pelo mediador | "Recusar" por pedido, sem motivo, o cliente vê o estado (2.5) | Também "Bloquear cliente" (impede novos pedidos desse cliente ao escritório) | Sem recusa; o mediador ignora | A na 005b. B só se aparecer abuso real |
| 4. Verificação humana no registo | Só email confirmado e limites do 6 | Acrescentar captcha (Cloudflare Turnstile) na página da ligação | Aprovação manual do mediador para cada cliente novo | A. Turnstile (B) se os limites falharem; C mata o ganho de autonomia |
| 5. Ordem das fases | 005a, 005b, 005c por gates separados | 005a+005b juntas, 005c depois | Tudo num só gate | A. Ordem do bizdev: a 005a prova valor na fase A sozinha, e a 005b/c abre superfície de abuso e fica atrás do parecer jurídico |
