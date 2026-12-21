# O que o Henrique tem de fazer

Lista única e sempre atualizada das tarefas que só o Henrique pode fazer (contas, pagamentos, decisões externas, testes com email e telemóvel reais). O lead atualiza este ficheiro no fim de cada feature e sempre que aparece ou fica feita uma tarefa. As concluídas passam para o fim, em "Feito".

Atualizado: 2026-12-21

## 1. Agora (desbloqueia o próximo trabalho)

- [ ] **Criar a conta no Cloudflare e o token** (para publicar a app; sem isto os links dos emails apontam para `localhost`):
  1. Criar a conta em dash.cloudflare.com (plano gratuito).
  2. My Profile → API Tokens → Create Token → Create Custom Token.
  3. Permissões: **Account → Cloudflare Pages → Edit** (só esta). Account Resources: a tua conta.
  4. Num chat, dizer "já tenho o token do Cloudflare": o lead abre o formulário seguro para o colares (nunca no chat). O lead cria o projeto, publica e troca os endereços provisórios do Supabase.
- [ ] **Escolher o fornecedor de email e um domínio** (sem isto **nenhum email de pedido sai**; o cliente só vê o pedido na app):
  1. Recomendado: Brevo, plano gratuito (300 emails/dia).
  2. Precisa de um domínio próprio (para SPF/DKIM). Liga-se ao ponto da marca e dos domínios, mais abaixo.
  3. Dar ao lead a **chave da API** do Brevo (não a SMTP) pelo formulário seguro; o lead define `NOTICE_EMAIL_*` e aplica os templates. Com o email ligado, o lead faz também os emails da 006c ("oferta nova" e lembretes, D3). Com isto o lead faz também o ramo "apagar" do template do Magic Link (007a), o email dos avisos de renovação da 008 e troca o `APP_URL` provisório.
- [ ] **Juntar documentos reais anonimizados para a 004a** (tapar nome, NIF, morada, contactos e matrículas e voltar a gerar o PDF; em PDF com texto, não digitalizado). Pôr em `docs/reference/amostras-004/` ou dar ao lead. Servem para construir as regras de leitura e os testes; sem eles a leitura só fica provada com ficheiros inventados:
  1. Condições particulares de 4 a 5 seguradoras diferentes por tipo (Automóvel, Multirriscos Habitação, Vida).
  2. 2 a 3 declarações de sinistralidade/tempo de seguro de seguradoras diferentes.
  3. 2 cadernetas prediais, 2 DUA/certificados de matrícula em PDF e 2 certidões de domicílio fiscal.
  (O Cartão de Cidadão testa-se só com imagens de espécime ou inventadas, nunca com cartões reais.)

## 2. Quando a app estiver online

- [ ] **Teste de porta falsa da 006** (30 dias, auto e casa): seguir `docs/features/006-pedido-publico/porta-falsa.md` (texto, formulário Tally, montagem no Cloudflare Pages). Antes de publicar: preencher os `[ ]` do texto (nome do escritório, n.º ASF, tipo de mediador, seguradoras, remuneração), ler o DPA da Tally e ter a política de privacidade do jurista (ver a lista de verificação no fim do ficheiro). Depois responder à mão aos pedidos e dar ao lead os números ao fim de 30 dias.

- [ ] **Checklist manual da 001** (8 passos): `docs/features/001-fundacao/05-qa.md`, secção da checklist.
- [ ] **Checklist manual da 002** (8 passos): `docs/features/002-novo-pedido/05-qa.md`, secção "Checklist manual".
- [ ] Com o fornecedor de email ligado: criar um pedido e confirmar que o email chega (e que "Reenviar email" funciona e bloqueia 60 s).
- [ ] **Checklist manual da 004a** (8 passos): `docs/features/004-revisao-ficha/05-qa.md`, secção "Checklist manual" (pedido e ficha com sessão real, verificação num telemóvel real, PDF/Excel exportados).
- [ ] **Checklist manual da 006b** (8 passos): `docs/features/006-pedido-publico/05-qa-006b.md`, secção "Checklist manual" (ofertas, escolher, recusar e prémio num telemóvel real, com duas contas de escritório).
- [ ] **Checklist manual da 007a** (8 passos): `docs/features/007-apagar-conta/05-qa.md`, secção "Checklist manual". Os passos 2, 5 e 8 (emails de apagamento e link de confirmação) só depois do Brevo e do domínio.
- [ ] **Checklist manual da 006c** (8 passos): `docs/features/006-pedido-publico/05-qa-006c.md`, secção "Checklist manual" (números, Bloquear pela ficha, suspender e reativar no admin, telemóvel com letra grande).
- [ ] **Checklist manual da 008** (8 passos): `docs/features/008-meus-seguros/05-qa.md`, secção "Checklist manual" (registar, data passada, "Outra", folha lateral no PC, modo de avião, apagar, atalho "Já tenho este seguro", página de apagar a conta).
- [ ] Dizer ao lead os bugs que aparecerem; são corrigidos antes da feature seguinte.

## 2b. Decidir agora (sem pressa)

- [ ] **Rever o aviso de privacidade do registo** (rascunho escrito por um agente; tabela `public_request_texts`, `aviso_privacidade` 2026-12-03) e levá-lo ao jurista. Uma versão nova é uma linha nova.

- [ ] **Checklist manual da 005a** (8 passos): `docs/features/005-pedidos-cliente/05-qa.md`, quando a app estiver online.

- [ ] **Rever as listas do pedido público (006a):** os 36 modelos de automóvel "comuns" (os outros aparecem só pelo segmento, para não identificar a pessoa) e os distritos de baixa densidade (Beja, Bragança, Castelo Branco, Évora, Guarda, Portalegre). Estão na migração `supabase/migrations/20261204120000_006a_public_requests.sql` (tabela `public_request_options`); diz ao lead o que mudar.
- [ ] **Rever as listas da 006b** (na migração `20261206120000_006b_offers.sql`, são dados e mudam-se sem nova versão da app): seguradoras, franquias de Automóvel e Multirriscos, motivos do prémio acima do máximo. Feriados: já há 2026 a 2028; os de 2029 em diante entram até ao fim de 2027 (o lead trata, só precisa de lembrete).

- [ ] **Rever a lista de seguradoras da 008 "Os meus seguros"** (21: as 20 da leitura de documentos, com vida e saúde, + "Outra"; é dado, muda sem nova versão da app): está na migração `supabase/migrations/20261216120000_008_client_insurances.sql` (`public_request_options`, lista `client_insurer`); diz ao lead o que mudar.

- [ ] **Confirmar o formato do n.º ASF** do escritório (assumido: 9 dígitos).

- [ ] **Chave do Cloudflare Turnstile** (para o registo aberto da 006a; desde 05/12 o registo está **fechado** (sem `TURNSTILE_MODE`; R5 do QA), porque o modo `teste` deixava passar todos; com a chave, o lead põe `TURNSTILE_MODE=ativo` e `TURNSTILE_SECRET_KEY`): no Cloudflare → Turnstile → Add site (domínio da app; `localhost` para testes) → dar ao lead a *site key* e a *secret key* pelo formulário seguro, nunca no chat. Junta-se à conta do Cloudflare do ponto acima.

## 3. Antes de clientes reais

- [ ] **Escolher o jurista** e entregar-lhe `docs/business/research/08-juridico.md` (RGPD e dados de saúde, ASF, X01, apagamento, anúncio aberto da 007). Sem o parecer não entram clientes reais.
- [ ] **Levar ao jurista também a 006c:** contadores de ofertas por escritório guardados sem prazo (D6 A) e se contam como dados não pessoais.
- [ ] **Verificar a marca ProDossier** no INPI/TMview (classes 9, 42 e 35) e os domínios .pt e .com.
- [ ] (opcional, plano pago do Supabase) Ativar a verificação de palavras-passe comprometidas no Auth.

## 4. Úteis, sem pressa

- [ ] Juntar `Dossier-Seguros-prototipo.html` a `docs/reference/prototipo/`.
- [ ] Juntar templates reais de seguradoras (sem dados de clientes) a `docs/reference/`, para a fase 2 das fichas.
- [ ] Confirmar com colegas da APROSE que não há concorrente português equivalente.
- [ ] Token de acesso do Supabase (credencial `api.supabase.com` no ambiente cloud): **manter enquanto o lead aplicar migrações e publicar funções**. Se um dia quiseres cortar esse acesso, revoga-o em Account → Access Tokens e remove-o em Settings do ambiente.

## Em cada chat

- Quando o lead perguntar, dizer a **% de uso** da janela de 5 horas e se a janela mudou (regista em `docs/usage-log.md`; para perto dos 90%).
- Aprovar nos gates do `/feature` (âmbito, design, migração, release) e fazer o merge dos PR.

## Feito

- [x] Autorizar a publicação da `send-request-email` corrigida (03/12).
- [x] Gate 2 da 006a e gate 3 da 005a (03/12).
- [x] Gate 1 da 005: âmbito completo em três fases, um pedido por escritório, bloquear cliente e Turnstile (03/12).
- [x] Juntar a 004a ao `main` (PR #9, 02/12).
- [x] Aplicar as migrações 001, 001b e 001c (26/11).
- [x] Criar o utilizador admin e correr `supabase/seed/001_first_admin.sql` (26/11).
- [x] Decidir o alojamento: Cloudflare Pages (26/11).
- [x] Publicar as funções da 001 com token temporário (26/11).
- [x] Setup script do ambiente cloud com o Flutter (26/11).
- [x] Reconectar o MCP do Supabase em só leitura (26/11).
- [x] Auth: palavra-passe forte e registo público desativado (26/11).
- [x] Merge do PR #3 (001) e do PR #4 (002) (27 e 28/11).
- [x] Gates 1 a 4 da 002 (27 e 28/11).
- [x] Merge do PR #6 (003) (30/11).
- [x] Gates 1, 2 e 3 da 004a, mini-gates da regra de feedback, das coberturas pretendidas e do polimento (30/11 a 02/12).
- [x] Merge do PR #7 (tarefa 7) (30/11, feito pelo lead a pedido do Henrique).

## 3. Testes manuais da 003 (quando a app estiver online)

- [ ] Checklist em `docs/features/003-responde-pedido/05-qa.md`: HEIC num iPhone real, 5 fotos reais (tamanho e legibilidade), Abrir e Descarregar no navegador, arrastar ficheiros no desktop, câmara.
