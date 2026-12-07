# Funções de servidor (edge functions)

Publicadas no projeto `aboducqavmsmlzslrseu` com verificação de JWT. `resend-request` foi republicada a 2026-11-26 (bug 5 do qa: campo `delivered`); sem JWT responde `401`.

| Função | Quem chama | O que faz |
| --- | --- | --- |
| `invite-mediator` | admin | `{ email, office_id, full_name? }`: cria o utilizador mediador, perfil, pertença ao escritório e envia o convite |
| `create-client` | mediador | `{ full_name, email }`: cria o cliente (se não existir) e a concessão pendente do escritório do mediador e envia o pedido |
| `resend-request` | mediador ou cliente | `{ grant_id }` (mediador, "Reenviar pedido") ou `{ email }` (cliente, link novo no ecrã de entrada) |
| `send-request-email` (002, publicada a 27/11) | mediador | `{ batch_id }`: email curto ao cliente titular com os pedidos de uma criação; serve também o "Reenviar email" |
| `sign-file-url` (003b, POR PUBLICAR) | mediador ou cliente | `{ file_id, download? }`: URL assinada de 60 s para "Abrir"/"Descarregar" um ficheiro de um pedido |

## `register-client` (feature 006a, tarefa 1b; publicada a 04/12 em modo `teste`, **fechada desde 05/12** sem `TURNSTILE_MODE`; versão 006a2 por publicar no gate 3): registo aberto do cliente

Contrato completo no cabeçalho de `register-client/index.ts`; decisões puras em `register-client/logic.ts` (teste: `node --experimental-strip-types supabase/tests/006a_register_check.mjs`). Base de dados: migrações `20261204130000_006a1b_register.sql` e `20261205120000_006a2_qa_fixes.sql` (aplicar a 006a2 e publicar a função logo a seguir: a 006a2 remove `register_client_account`, que a versão antiga chama).

Chamar **sem sessão**, com a chave anon: `functions.invoke('register-client', body: ...)`.

- `{ "action": "notice" }` → `200 { "ok": true, "notice": { "version", "content", "is_draft", "needs_legal_review" } }`: o aviso de privacidade em vigor ("Ler o aviso de privacidade", "Versão {version} · rascunho").
- `{ "email", "full_name", "privacy_version", "turnstile_token" }` (`action` = `"register"` por defeito) → **sempre** `200 { "ok": true, "resend_after_seconds": 60 }`: conta nova, cliente existente, mediador, admin e acima dos limites recebem exatamente isto. Depois de responder grava-se só um registo pendente (`register_client_pending`, caduca em 24 h) e envia-se o link mágico; o perfil (papel fixo `cliente`) e a aceitação da versão só nascem quando a pessoa entra pelo link (trigger em `auth.users`, 006a2, R4 do QA). Mediador e admin: nada é criado, alterado nem enviado. "Enviar outra vez" = pedido novo com um token Turnstile novo.

| HTTP | `code` | Quando | O que a app faz |
| --- | --- | --- | --- |
| 200 | (`ok: true`) | sempre que passa a verificação, incluindo acima dos limites (5 por hora por IP, 3 por hora por email) | ecrã "Enviado" (resposta neutra) |
| 403 | `verification_failed` | token Turnstile em falta, inválido, expirado ou reutilizado | "Não foi possível verificar. Tente de novo." e reiniciar o widget |
| 503 | `verification_unavailable` | Turnstile mal configurado (falha fechado) ou a Cloudflare não respondeu | a mesma copy do 403 |
| 409 | `notice_outdated` + `current_version` | o aviso mudou desde que foi lido | ler de novo com `notice`, mostrar o texto novo e pedir outra vez |
| 400 / 413 | `invalid_input` | email, nome (1 a 200, sem `<` `>`) ou versão mal formados; `action` desconhecida; corpo > 4 KB | erro do campo |
| 503 | `notice_unavailable` | não há aviso de privacidade na base de dados | erro genérico |
| 500 | `server_error` | outro erro | erro genérico com "Tentar de novo" |
| 405 | `method_not_allowed` | não é POST | n/a |

Segredos (só os nomes; valores fora do repositório):

| Nome | Modo | Notas |
| --- | --- | --- |
| `TURNSTILE_MODE` | todos | `ativo`, `teste` ou `desligado`. Em falta ou outro valor: o registo **falha fechado** (503) |
| `TURNSTILE_SECRET_KEY` | `ativo` (obrigatório) | chave secreta real da Cloudflare (`0x...`). Em `ativo`, sem ela ou com uma chave de teste: fechado. Em `teste` é opcional e só aceita as chaves de teste públicas (`1x...AA` passa, por defeito; `2x...AA` falha sempre; `3x...AA` "token já usado"), para o QA ver as recusas ao vivo |
| `AUTH_REDIRECT_URL`, `ALLOWED_ORIGINS` | todos | já definidos na 001 (o link usa o mesmo redirect) |

`desligado` só funciona num Supabase local (`localhost`, `127.0.0.1`, `kong`, `host.docker.internal`); no projeto remoto fica fechado. Na app, a chave **de site** de teste da Cloudflare é `1x00000000000000000000AA` (passa sempre; o widget devolve `XXXX.DUMMY.TOKEN.XXXX`). Os contadores guardam só HMAC do IP e do email (chave derivada da service role), apagados ao fim de 1 dia; registos só com códigos.

Publicar (lead, depois de aplicar a 006a1b; com JWT, sem `--no-verify-jwt`; a pasta `_shared/` vai junto e não mudou):
```
supabase secrets set --project-ref aboducqavmsmlzslrseu TURNSTILE_MODE=teste
supabase functions deploy register-client --project-ref aboducqavmsmlzslrseu
```
Auth: **nenhuma mudança**. "Allow new users to sign up" continua desligado; a função cria o utilizador com a service role e pede o link com `shouldCreateUser: false`, como a 001.

## `sign-file-url` (feature 003, tarefa 1b, decisão D1 = B): contrato para a app

Os 60 s da URL são fixados no servidor. Depois da migração `20261130120000_003b_sign_url.sql` o mediador **já não consegue** `createSignedUrl` nem `download` pela Storage API (a política de SELECT dele em `storage.objects` sai): esta função é o único caminho. O cliente titular mantém a leitura dos seus objetos, mas a app usa esta função para os dois papéis (um só caminho).

Pedido: `functions.invoke('sign-file-url', body: { 'file_id': ..., 'download': true|false })` com a sessão. `file_id` = `files[].file_id` de `get_request_responses` (nunca o `storage_path`). `download: true` = "Descarregar" (o navegador grava com o nome original); omitido ou `false` = "Abrir". A duração não é um parâmetro.

Sucesso (200):
```json
{ "ok": true, "signed_url": "https://.../storage/v1/object/sign/request-files/...?token=...",
  "expires_in": 60, "expires_at": "2026-11-30T10:15:00.000Z" }
```
Abrir logo a seguir; não guardar a URL. Expirada: "Abrir de novo" chama outra vez.

| HTTP | `code` | Quando | O que a app faz |
| --- | --- | --- | --- |
| 401 | `unauthenticated` | sem sessão (ou chave anon) | como nas outras funções |
| 403 | `forbidden` | admin, ou sem perfil | erro genérico |
| 400 / 413 | `invalid_input` | `file_id` em falta ou não é UUID, `download` não booleano, corpo > 4 KB | erro genérico |
| 404 | `not_found` | sem acesso, não existe, ficheiro apagado do dossiê, rascunho visto pelo mediador, concessão retirada, ou o objeto já não está no Storage (não distingue) | mediador: "Este documento já não está disponível." (se `get_request_responses` já não devolve o pedido: "Este escritório já não tem acesso") |
| 500 | `server_error` | outro erro | erro genérico com "Tentar novamente" |

Autorização: a função chama `public.file_for_signed_url(p_file_id)` (SECURITY INVOKER) **com o JWT de quem chama**: devolve o caminho só ao cliente titular (ficheiro não apagado) ou a um mediador do escritório destinatário com concessão **ativa**, pedido na etapa 2+ e ficheiro enviado e não removido (`private.mediator_sees_file`, avaliado em cada chamada). Só depois a service role assina por 60 s. A resposta nunca traz `storage_path`; o caminho só aparece dentro da URL do próprio ficheiro. Registos só com códigos. Risco aceite (spec 6.4): uma URL emitida antes da retirada vive até 60 s.

Publicar (lead, depois de aplicar a 003b; com JWT, sem `--no-verify-jwt`; não precisa de segredos novos):
```
supabase functions deploy sign-file-url --project-ref aboducqavmsmlzslrseu
```
Nenhum ficheiro de `_shared/` mudou: as outras funções não se republicam.

Verificar ao vivo (QA): sem sessão → 401; com sessão de admin → 403; mediador com ficheiro enviado → 200 e a URL abre durante 60 s e dá erro depois; o mesmo mediador com `createSignedUrl` direto pela Storage API → recusado; o cliente retira → a chamada seguinte do mediador dá 404; `download: true` → `Content-Disposition` com o nome original.

## `send-request-email` (feature 002): contrato para a app

Chamar depois de `create_requests` responder, com o `batch_id` devolvido (igual nos N pedidos): `functions.invoke('send-request-email', body: { 'batch_id': ... })` com a sessão do mediador. O mesmo pedido serve para "Reenviar email". A função só lê: **nunca desfaz nem altera os pedidos**.

Sucesso (200):
```json
{ "ok": true, "delivered": "email", "recipient_email": "maria@exemplo.pt",
  "sent_at": "2026-11-27T10:14:00.000Z", "next_allowed_at": "2026-11-27T10:15:00.000Z" }
```
`next_allowed_at` dá o "Pode reenviar às 10:17" (hora absoluta, 60 s).

Erros: `{ "error": { "code": "...", ... } }`. Para a app, todos os que não são 401/403/400 dão o mesmo aviso da US 4.4: "N pedidos criados, mas o email não foi enviado." + "Reenviar email".

| HTTP | `code` | Quando | O que a app faz |
| --- | --- | --- | --- |
| 401 | `unauthenticated` | sem sessão | como nas outras funções |
| 403 | `forbidden` | não é mediador com escritório | erro genérico |
| 400 | `invalid_input` | `batch_id` em falta ou não é UUID | erro genérico |
| 404 | `not_found` | batch não existe ou é de outro escritório (não distingue) | aviso de email não enviado |
| 409 | `client_not_available` | o batch é deste escritório mas a concessão já não está ativa | "Este cliente já não partilha dados consigo." (sem reenviar) |
| 409 | `not_mediator_batch` | o lote tem algum pedido com `origin <> 'mediador'` (ex.: pedido do cliente, 005a): não se envia nada nem se gasta o limite | não mostrar "Reenviar email" para pedidos do cliente; se vier, aviso genérico de email não enviado |
| 429 | `too_soon` + `retry_after_seconds` | outro envio para este destinatário há menos de 60 s (inclui convites da 001) | "Pode reenviar às {hora}" |
| 502 | `send_failed` + `retry_after_seconds: 60` | o fornecedor recusou ou não respondeu | aviso + reenviar depois de 60 s |
| 503 | `email_unavailable` | fornecedor de email ou `APP_URL` por configurar (estado atual); nada enviado, limite não gasto | aviso de email não enviado |
| 500 | `server_error` | outro erro | aviso de email não enviado |

O que o email leva (US 4.1, copy do `03-design.md` secção 7): escritório, mediador que criou, tipos (pela ordem do catálogo), mensagem do mediador (HTML escapado, quebras de linha mantidas) e o botão "Ver os pedidos" para `{APP_URL}/pedidos`. Nunca a lista de documentos ou dados, as notas do tipo nem dados de saúde. O link é o endereço da app, não um link de entrada: sem sessão a app pede para entrar (regra da 001). A rota `/pedidos` é criada pela tarefa 3.

Código: `send-request-email/index.ts`, `_shared/request_email.ts` (copy e HTML, módulo puro), `_shared/mailer.ts` (API do fornecedor). Pré-visualizações geradas a partir de `request_email.ts` com os valores do render: `supabase/templates/request-created.html`, `request-created-sem-mensagem.html` e `request-created.txt`. Não são lidas em runtime: se a copy mudar, muda-se em `request_email.ts` e regeneram-se.

### O que sai hoje, sem fornecedor de email

**Nada.** O email por defeito do Supabase só envia emails de autenticação (link mágico, convite, recuperação), com template fixo no plano gratuito (o PATCH dos templates deu `entitlement_required` a 26/11) e poucos envios por hora. Não envia um email "pedido criado". Usar um link mágico como substituto está fora de questão: seria um link de entrada disparado pelo mediador para quem já usa a app, o que a regra da 001 proíbe. Por isso, hoje, a função responde `503 email_unavailable` e a app mostra "Pedido criado, mas o email não foi enviado". O cliente vê o pedido na app e recebe a notificação no sino: quem tem concessão ativa já entrou, para aceitar.

**Quando houver fornecedor** (por exemplo Brevo, ou Resend): basta definir os segredos abaixo e o email sai com este template, de imediato e sem nova publicação. Configurar "SMTP próprio" em Authentication > Emails **não chega** para este email: isso só muda os emails de autenticação. A função precisa da **chave da API HTTP** do fornecedor (o Brevo dá a chave SMTP e a chave da API: é esta a que conta). O mesmo `NOTICE_EMAIL_*` liga também o aviso sem link da 001.

### O que o lead publica (depois de aplicar a migração 002, no gate 3)

1. Segredos (valores fora do repositório):
   ```
   supabase secrets set --project-ref aboducqavmsmlzslrseu APP_URL=<origem da app, ex.: https://promediacao.pages.dev>
   ```
   `APP_URL` é opcional: sem ele usa a origem de `AUTH_REDIRECT_URL` (hoje `http://localhost:8080`, por isso o link do email aponta para localhost até a app estar publicada).
   Fornecedor (quando existir): `NOTICE_EMAIL_API_KEY`, `NOTICE_EMAIL_FROM` (ex.: `ProDossier <no-reply@dominio.pt>`, com o domínio verificado no fornecedor) e, para o Brevo, `NOTICE_EMAIL_API_URL=https://api.brevo.com/v3/smtp/email` (por defeito usa Resend).
2. Publicar (com JWT obrigatório, sem `--no-verify-jwt`; a pasta `_shared/` vai junto):
   ```
   supabase functions deploy send-request-email --project-ref aboducqavmsmlzslrseu
   ```
   As outras funções não mudam: `_shared/requests.ts`, `clients.ts` e `http.ts` não foram alterados.
3. Verificar: sem sessão responde 401; com sessão de mediador e um `batch_id` de teste, sem fornecedor, responde 503 `email_unavailable`. Com fornecedor, o email chega e um segundo pedido em menos de 60 s dá 429.

### Respostas de sucesso de `resend-request`

- Mediador (`{ grant_id }`): `{ "ok": true, "delivered": "link" | "notice" | "none" }`.
  - `link`: o cliente nunca tinha entrado e recebeu o link mágico.
  - `notice`: o cliente já tem conta e recebeu um aviso por email sem link (só com `NOTICE_EMAIL_*` configurado).
  - `none`: não saiu nenhum email (cliente com conta e sem `NOTICE_EMAIL_*`). O pedido continua visível na app do cliente; a app deve dizê-lo ao mediador em vez de "Pedido reenviado".
- Cliente (`{ email }`): sempre `{ "ok": true }`, sem `delivered`, exista ou não a conta (não revela contas).
- `create-client` continua a responder só `{ "ok": true }` (a resposta para emails já existentes é neutra de propósito).

Erros: `{ "error": { "code": "..." } }` com códigos fixos (`forbidden`, `invalid_input`, `already_client`, `declined`, `not_pending`, `too_soon` com `retry_after_seconds`, `send_failed`, `cannot_invite`, `not_found`, `server_error`). Nunca há texto técnico.

## `account-deletion` (feature 007a, tarefa 1b; publicada a 07/12, ACTIVE com JWT; segredo, Vault e Redirect URL feitos; template do Magic Link por fazer, depende do Brevo): apagar a conta

Emails do apagamento, cancelar pelo link do email, reautenticação por link mágico e o apagamento final. Lógica em `account-deletion/logic.ts` e copy dos emails em `account-deletion/emails.ts` (puros; teste: `node --experimental-strip-types supabase/tests/007a_deletion_check.mjs`). O lado da base de dados (RPCs, bloqueio, transação do apagamento) está na migração `20261207120000_007a_account_deletion.sql`, com o contrato completo no cabeçalho.

| Pedido (POST) | Quem chama | Resposta |
| --- | --- | --- |
| `{ "action": "reauth" }` | cliente com sessão | `200 { ok, next_allowed_at }`; `403 forbidden` (não é cliente); `409 already_pending`; `429 too_soon { retry_after_seconds }` (60 s por destinatário, partilhado com os outros envios); `502 send_failed`; `503 email_unavailable` (sem `APP_URL`/`AUTH_REDIRECT_URL`) |
| `{ "action": "cancel_by_link", "token": "<43 car.>" }` | página sem sessão `/cancelar-apagamento#t=<token>` (chave anon) | `200 { ok, outcome: "cancelled", email }` ou `200 { ok, outcome: "invalid" }` (nunca diz porquê). Cancelar termina TODAS as sessões da conta |
| `{ "action": "run" }` + cabeçalho `x-cron-secret` | tarefa agendada (`pg_cron` de 5 em 5 min, via `pg_net`) e as RPCs de pedir/cancelar (para o email sair logo) | `200 { ok, accepted }` e trabalha em segundo plano (até ~100 s); `401 unauthenticated` com segredo errado |

Como funciona
- **Apagamento:** para cada pedido vencido, `account_deletion_claim_erase` reserva-o (10 min) e devolve os objetos do Storage com o prefixo do cliente; a função remove-os pela **Storage API** (apagar `storage.objects` por SQL deixa os ficheiros órfãos e é recusado pelo trigger `protect_delete`); só depois chama `erase_account`, que apaga tudo numa transação, verifica 0 linhas fora das conservadas e devolve o email uma única vez, para o último email. Uma falha (Storage ou base de dados) fica registada só com um código e repete na corrida seguinte.
- **Emails:** pedido aceite (com o botão "Cancelar o apagamento", token de uso único novo em cada tentativa, guardado só como hash), apagamento concluído e apagamento cancelado. `_shared/mailer.ts` (Brevo/Resend). Sem fornecedor configurado: nada sai, o estado fica "falhou" e a app mostra-o na carência; nunca bloqueia o pedido nem o cancelamento. Com fornecedor: 1.ª tentativa logo, até 3 tentativas com 4 min de intervalo.
- **Reautenticação:** marca `user_metadata.purpose = "apagar"` (e limpa `office_name`/`mediator_name`), pede o link mágico (`signInWithOtp`, `shouldCreateUser: false`) com regresso a `{origem da app}/cliente/conta/apagar` e limpa `purpose` logo a seguir (o Auth monta o email durante o pedido). O link novo dá uma sessão com `amr` recente: o servidor só aceita o pedido de apagamento com sessão autenticada há menos de 10 min.
- Registos só com códigos e contagens; nunca emails, ids de clientes ou tokens.

O que o lead faz depois de aplicar a migração 007a (no gate 3)
1. Segredo novo, aleatório com 32+ caracteres (o mesmo valor vai para o Vault no passo 3):
   ```
   supabase secrets set --project-ref aboducqavmsmlzslrseu ACCOUNT_DELETION_CRON_SECRET=<aleatório>
   ```
   `APP_URL` (ou `AUTH_REDIRECT_URL`) já usados pela 002 dão a origem dos links. Os do fornecedor (`NOTICE_EMAIL_*`) são os mesmos da 002.
2. Publicar: `supabase functions deploy account-deletion --project-ref aboducqavmsmlzslrseu` (com verificação de JWT; a pasta `_shared/` vai junto).
3. No SQL Editor (os valores nunca no repositório):
   ```sql
   select vault.create_secret('https://aboducqavmsmlzslrseu.supabase.co/functions/v1/account-deletion', 'account_deletion_function_url');
   select vault.create_secret('<chave anon do projeto>', 'account_deletion_anon_key');
   select vault.create_secret('<o mesmo ACCOUNT_DELETION_CRON_SECRET>', 'account_deletion_cron_secret');
   select private.account_deletion_ping();  -- true; em net._http_response aparece um 200
   ```
4. Authentication > URL Configuration: acrescentar `{origem da app}/cliente/conta/apagar` às Redirect URLs.
5. Template do Magic Link (decisão 3 do design, A): ramo próprio **antes** do ramo `office_name`: `{{ if eq .Data.purpose "apagar" }}` assunto "Confirme que é você para apagar a conta", botão "Confirmar e continuar" e "Se não pediu, ignore este email: sem o link, nada é apagado." (o ficheiro `supabase/templates/magic-link.html` não é deste pacote: designer/lead). O assunto do template é um só: fica genérico ou passa a usar o mesmo `if`.

## O que o Henrique tem de fazer (por esta ordem)

1. Aplicar no SQL Editor, por esta ordem, `migrations/20261126120000_001_fundacao.sql`, `migrations/20261126130000_001b_send_throttle.sql` (limite de 60 s), `migrations/20261126140000_001c_declined_final.sql` ("recusada é final" na RLS e listas por data de atualização) e `migrations/20261126150000_001d_hardening.sql` (auxiliares no esquema `private`, nome de escritório único, `office_client_count()`). Confirmar "aplicada". O esquema `private` nunca deve ser acrescentado a Settings > API > Exposed schemas.
2. Definir os segredos (só os nomes estão aqui; os valores ficam fora do repositório):
   ```
   supabase secrets set --project-ref aboducqavmsmlzslrseu ALLOWED_ORIGINS=<origens da app web, separadas por vírgula>
   supabase secrets set --project-ref aboducqavmsmlzslrseu AUTH_REDIRECT_URL=<URL ou deep link para onde o link leva>
   ```
   Opcionais (aviso por email SEM link a clientes que já têm conta; ver decisão em aberto):
   `NOTICE_EMAIL_API_KEY`, `NOTICE_EMAIL_FROM`, `NOTICE_EMAIL_API_URL` (por defeito Resend). Sem eles o aviso não é enviado e o pedido continua visível na app.
3. Publicar:
   ```
   supabase functions deploy invite-mediator --project-ref aboducqavmsmlzslrseu
   supabase functions deploy create-client   --project-ref aboducqavmsmlzslrseu
   supabase functions deploy resend-request  --project-ref aboducqavmsmlzslrseu
   ```
   Não usar `--no-verify-jwt`: a app chama com a chave anon ou a sessão. A pasta `_shared/` vai junto.
4. No painel Supabase, Authentication:
   - URL Configuration: pôr `AUTH_REDIRECT_URL` na lista de Redirect URLs.
   - Email Templates (Invite e Magic Link): mostrar `{{ .Data.office_name }}` e `{{ .Data.mediator_name }}` em destaque quando existirem (`{{ if .Data.office_name }}...{{ end }}`).

Já injetadas pela plataforma (não definir): `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`.

## Notas de segurança

- O papel do chamador vem sempre da base de dados (`profiles`) a partir do JWT validado, nunca do corpo nem dos metadados. O escritório do mediador vem de `office_members`.
- A service role só existe no servidor. A concessão é inserida com o JWT do mediador, por isso a RLS e a auditoria (autor = mediador) aplicam-se.
- Resposta igual exista ou não a conta: `resend-request` por email e `create-client` para emails já existentes. O limite de 60 s (`claim_send_slot`) conta qualquer email e guarda só um hash.
- "Tem conta" significa já ter iniciado sessão. Reenvio do mediador a quem tem conta: só aviso sem link, nunca um link de entrada. O link de entrada só sai a pedido do próprio cliente (e só para papel cliente).
- CORS: sem `ALLOWED_ORIGINS` não há cabeçalhos CORS. Corpo máximo 4 KB. Registos só com códigos, nunca emails.
- Falhas no pedido do próprio cliente não são mostradas (para não revelar contas); limites de envio do email por defeito do Supabase podem fazer o link não chegar.
