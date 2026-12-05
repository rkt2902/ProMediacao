// QA 006a, tarefa 1b: registo aberto do cliente (decisões puras da função register-client).
// Módulo testado: supabase/functions/register-client/logic.ts (sem Deno, sem rede, sem base de dados).
// Correr: node --experimental-strip-types supabase/tests/006a_register_check.mjs
// (Node >= 22.6; sem rede, sem segredos). Termina com código 1 se algum caso falhar.
//
// Casos: modos do Turnstile (ativo, teste, desligado, em falta), produção sem chave
// válida fecha; leitura do siteverify; token em falta, inválido e reutilizado; IP e
// hashes; aviso de privacidade (versão); limites 5/h por IP e 3/h por email com
// resposta neutra; resposta idêntica para conta nova, cliente existente, mediador,
// admin e acima dos limites; mediador e admin nunca criados nem alterados.
import {
  CLOUDFLARE_TEST_SECRETS,
  NEUTRAL_RESPONSE,
  RegisterError,
  SITEVERIFY_URL,
  clientIp,
  handleRegister,
  hmacHex,
  interpretSiteverify,
  isCloudflareTestSecret,
  isLocalSupabase,
  processAccount,
  resolveTurnstileConfig,
  throttleKey,
  tokenShapeOk,
  verifyTurnstileToken,
} from "../functions/register-client/logic.ts";

const results = [];
function check(id, desc, ok, got = "") {
  results.push(`${ok ? "PASS" : "FAIL"} | ${id} | ${desc}${ok ? "" : ` | obtido: ${got}`}`);
}
const j = (v) => JSON.stringify(v);

const REMOTE = "https://aboducqavmsmlzslrseu.supabase.co";
const LOCAL = "http://kong:8000";
const REAL_SECRET = "0x4AAAAAAAexemploexemploexemplo00";
const VERSION = "2026-12-03";
const DUMMY_TOKEN = "XXXX.DUMMY.TOKEN.XXXX"; // o que o widget devolve com a chave de site de teste

// ---- T: modos do Turnstile ----------------------------------------------------
{
  const c = (mode, secret, url = REMOTE) => resolveTurnstileConfig({ mode, secret, supabaseUrl: url });
  check("T01", "sem TURNSTILE_MODE: fechado (nunca aberto por omissão)",
    c(undefined).kind === "closed" && c("").kind === "closed" && c("  ").kind === "closed", j(c(undefined)));
  check("T02", "modo desconhecido ('on', 'off', 'producao'): fechado",
    ["on", "off", "producao", "true"].every((m) => c(m, REAL_SECRET).kind === "closed"), "");
  check("T03", "ativo sem chave: fechado", c("ativo", "").kind === "closed" && c("ativo", null).kind === "closed", j(c("ativo", "")));
  check("T04", "ativo com chave de TESTE da Cloudflare: fechado (produção nunca passa sempre)",
    Object.values(CLOUDFLARE_TEST_SECRETS).every((s) => c("ativo", s).kind === "closed"), "");
  check("T05", "ativo com chave mal formada: fechado", c("ativo", "abc").kind === "closed", j(c("ativo", "abc")));
  {
    const r = c("ativo", REAL_SECRET);
    check("T06", "ativo com chave real: verifica com essa chave", r.kind === "verify" && r.mode === "ativo" && r.secret === REAL_SECRET, j(r));
  }
  {
    const r = c("teste");
    check("T07", "teste: chave de teste 1x (passa sempre) por defeito", r.kind === "verify" && r.secret === CLOUDFLARE_TEST_SECRETS.pass, j(r));
    const f = c("teste", CLOUDFLARE_TEST_SECRETS.fail);
    const s = c("teste", CLOUDFLARE_TEST_SECRETS.spent);
    check("T08", "teste: aceita as chaves 2x/3x para o QA ver recusas",
      f.secret === CLOUDFLARE_TEST_SECRETS.fail && s.secret === CLOUDFLARE_TEST_SECRETS.spent, j([f, s]));
    const real = c("teste", REAL_SECRET);
    check("T09", "teste: nunca usa uma chave real (cai na 1x)", real.secret === CLOUDFLARE_TEST_SECRETS.pass, j(real));
  }
  check("T10", "desligado no projeto remoto: fechado", c("desligado", "", REMOTE).kind === "closed", j(c("desligado", "", REMOTE)));
  check("T11", "desligado em Supabase local (kong, localhost, 127.0.0.1): sem verificação",
    [LOCAL, "http://localhost:54321", "http://127.0.0.1:54321"].every((u) => c("desligado", "", u).kind === "skip"), "");
  check("T12", "desligado com URL em falta ou inválida: fechado",
    c("desligado", "", undefined).kind === "closed" && c("desligado", "", "nada").kind === "closed", "");
  check("T13", "maiúsculas e espaços no modo são aceites ('  Teste ')", c("  Teste ").kind === "verify", j(c("  Teste ")));
  check("T14", "isLocalSupabase não aceita o domínio remoto nem 'localhost' como subdomínio",
    !isLocalSupabase(REMOTE) && !isLocalSupabase("https://localhost.evil.example") && isLocalSupabase("http://host.docker.internal:54321"), "");
  check("T15", "isCloudflareTestSecret reconhece 1x/2x/3x e não a chave real",
    isCloudflareTestSecret(CLOUDFLARE_TEST_SECRETS.pass) && isCloudflareTestSecret(CLOUDFLARE_TEST_SECRETS.spent) && !isCloudflareTestSecret(REAL_SECRET), "");
}

// ---- S: siteverify ------------------------------------------------------------
{
  check("S01", "success true: ok", interpretSiteverify(200, { success: true, "error-codes": [] }) === "ok", "");
  check("S02", "token reutilizado ou expirado (timeout-or-duplicate): failed",
    interpretSiteverify(200, { success: false, "error-codes": ["timeout-or-duplicate"] }) === "failed", "");
  check("S03", "token inválido / em falta (invalid-input-response, missing-input-response): failed",
    interpretSiteverify(200, { success: false, "error-codes": ["invalid-input-response"] }) === "failed" &&
      interpretSiteverify(200, { success: false, "error-codes": ["missing-input-response"] }) === "failed", "");
  check("S04", "chave secreta errada ou erro interno: unavailable (fecha, não passa)",
    interpretSiteverify(200, { success: false, "error-codes": ["invalid-input-secret"] }) === "unavailable" &&
      interpretSiteverify(200, { success: false, "error-codes": ["internal-error"] }) === "unavailable", "");
  check("S05", "HTTP 500, corpo vazio ou não-objeto: unavailable",
    interpretSiteverify(500, { success: true }) === "unavailable" && interpretSiteverify(200, null) === "unavailable" &&
      interpretSiteverify(200, "ok") === "unavailable", "");
  check("S06", "success 'true' (texto) não conta como sucesso", interpretSiteverify(200, { success: "true" }) === "failed", "");
  check("S07", "forma do token: vazio, não-texto e > 2048 recusados",
    !tokenShapeOk("") && !tokenShapeOk("   ") && !tokenShapeOk(null) && !tokenShapeOk(123) && !tokenShapeOk("a".repeat(2049)) &&
      tokenShapeOk(DUMMY_TOKEN), "");
}

// Cloudflare falsa: com 1x passa (e não deteta repetição, como a real), com 2x falha,
// com 3x "já usado"; com uma chave real, um token só passa UMA vez.
function fakeCloudflare() {
  const seen = new Set();
  const calls = [];
  const fetchFn = async (url, init) => {
    const form = init.body;
    const secret = form.get("secret");
    const token = form.get("response");
    calls.push({ url, secret, token, remoteip: form.get("remoteip"), method: init.method });
    let body;
    if (secret === CLOUDFLARE_TEST_SECRETS.pass) body = { success: true, "error-codes": [] };
    else if (secret === CLOUDFLARE_TEST_SECRETS.fail) body = { success: false, "error-codes": ["invalid-input-response"] };
    else if (secret === CLOUDFLARE_TEST_SECRETS.spent) body = { success: false, "error-codes": ["timeout-or-duplicate"] };
    else if (secret !== REAL_SECRET) body = { success: false, "error-codes": ["invalid-input-secret"] };
    else if (token.startsWith("bom-") && !seen.has(token)) {
      seen.add(token);
      body = { success: true, "error-codes": [] };
    } else body = { success: false, "error-codes": [seen.has(token) ? "timeout-or-duplicate" : "invalid-input-response"] };
    return { status: 200, json: async () => body };
  };
  return { fetchFn, calls };
}

{
  const cf = fakeCloudflare();
  const cfg = resolveTurnstileConfig({ mode: "ativo", secret: REAL_SECRET, supabaseUrl: REMOTE });
  const v1 = await verifyTurnstileToken(cfg, "bom-1", "203.0.113.7", cf.fetchFn);
  const v2 = await verifyTurnstileToken(cfg, "bom-1", "203.0.113.7", cf.fetchFn);
  const call = cf.calls[0];
  check("S08", "verificação no servidor: POST ao siteverify com secret, response e remoteip",
    call.url === SITEVERIFY_URL && call.method === "POST" && call.secret === REAL_SECRET && call.token === "bom-1" &&
      call.remoteip === "203.0.113.7", j(call));
  check("S09", "o mesmo token 2 vezes: 1.ª ok, 2.ª failed (reutilizado)", v1 === "ok" && v2 === "failed", j([v1, v2]));
  const down = await verifyTurnstileToken(cfg, "bom-2", null, async () => { throw new Error("rede"); });
  const badJson = await verifyTurnstileToken(cfg, "bom-3", null, async () => ({ status: 200, json: async () => { throw new Error("x"); } }));
  check("S10", "Cloudflare sem rede ou com resposta ilegível: unavailable", down === "unavailable" && badJson === "unavailable", j([down, badJson]));
  const noIp = fakeCloudflare();
  await verifyTurnstileToken(cfg, "bom-4", null, noIp.fetchFn);
  check("S11", "sem IP conhecido: não envia remoteip", noIp.calls[0].remoteip === null, j(noIp.calls[0]));
}

// ---- I: IP e hashes -------------------------------------------------------------
{
  const h = (o) => ({ get: (k) => o[k.toLowerCase()] ?? null });
  check("I01", "cf-connecting-ip tem prioridade sobre x-forwarded-for (que o cliente pode forjar)",
    clientIp(h({ "cf-connecting-ip": "198.51.100.9", "x-forwarded-for": "1.2.3.4, 198.51.100.9" })) === "198.51.100.9", "");
  check("I02", "sem cf: x-real-ip; sem esse: 1.º de x-forwarded-for",
    clientIp(h({ "x-real-ip": "198.51.100.10", "x-forwarded-for": "1.2.3.4" })) === "198.51.100.10" &&
      clientIp(h({ "x-forwarded-for": " 2001:DB8::1 , 10.0.0.1" })) === "2001:db8::1", "");
  check("I03", "cabeçalho com lixo é ignorado; sem nenhum: null",
    clientIp(h({ "cf-connecting-ip": "<script>", "x-forwarded-for": "abc def" })) === null && clientIp(h({})) === null, "");
  const a = await hmacHex("segredo", throttleKey("email", "ana@example.invalid"));
  const b = await hmacHex("segredo", throttleKey("email", "ana@example.invalid"));
  const c = await hmacHex("segredo", throttleKey("ip", "ana@example.invalid"));
  const d = await hmacHex("outro", throttleKey("email", "ana@example.invalid"));
  check("I04", "HMAC: 64 hex, determinístico, separado por tipo e por chave, sem o email em claro",
    /^[0-9a-f]{64}$/.test(a) && a === b && a !== c && a !== d && !a.includes("ana"), a);
  check("I05", "IP desconhecido tem um contador próprio ('unknown')", throttleKey("ip", null) === "register:ip:unknown", "");
}

// ---- base de dados falsa (o mesmo comportamento das funções SQL da 006a1b) -------
function fakeWorld({ mode = "teste", secret = "", url = REMOTE, notice = VERSION } = {}) {
  const profiles = new Map(); // email -> {id, role, full_name}
  const authUsers = new Map(); // id -> email
  const acceptances = [];
  const attempts = []; // {bucket, key, refused}
  const sent = [];
  const calls = { create: 0, register: 0, send: 0, verify: 0, claimEmail: 0, deleted: [] };
  const sendSlots = new Set();
  let seq = 0;
  const addProfile = (email, role, name = "Existente") => {
    const id = `u${++seq}`;
    authUsers.set(id, email);
    profiles.set(email, { id, role, full_name: name });
    return id;
  };
  const cf = fakeCloudflare();
  const turnstile = resolveTurnstileConfig({ mode, secret, supabaseUrl: url });
  const accountDeps = {
    async findProfileByEmail(email) {
      const p = profiles.get(email);
      return p ? { id: p.id, role: p.role } : null;
    },
    async createAuthUser(email) {
      calls.create++;
      if ([...authUsers.values()].includes(email)) return null;
      const id = `u${++seq}`;
      authUsers.set(id, email);
      return id;
    },
    async deleteAuthUser(id) {
      calls.deleted.push(id);
      authUsers.delete(id);
    },
    async registerAccount(userId, email, name, version) {
      calls.register++;
      if (version !== notice) throw new Error("notice_outdated");
      if (authUsers.get(userId) !== email) throw new Error("invalid_input");
      const p = profiles.get(email);
      if (p && p.role !== "cliente") return "not_client";
      if (p && p.id !== userId) return "conflict";
      let outcome = "existing";
      if (!p) {
        profiles.set(email, { id: userId, role: "cliente", full_name: name });
        outcome = "created";
      }
      acceptances.push({ userId, version });
      return outcome;
    },
    async claimSendSlot(email) {
      if (sendSlots.has(email)) return false;
      sendSlots.add(email);
      return true;
    },
    async sendMagicLink(userId, email) {
      calls.send++;
      sent.push({ userId, email });
    },
  };
  const deps = (input) => ({
    turnstile,
    currentNoticeVersion: async () => notice,
    verifyToken: (cfg, token, ip) => {
      calls.verify++;
      return verifyTurnstileToken(cfg, token, ip, cf.fetchFn);
    },
    async claim(bucket, value) {
      if (bucket === "email") calls.claimEmail++;
      const max = bucket === "ip" ? 5 : 3;
      const key = throttleKey(bucket, value);
      const used = attempts.filter((a) => a.bucket === bucket && a.key === key && !a.refused).length;
      if (used >= max) {
        attempts.push({ bucket, key, refused: true });
        return 3600;
      }
      attempts.push({ bucket, key, refused: false });
      return 0;
    },
    startAccountWork: () => processAccount({ email: input.email, fullName: input.fullName, version: input.privacyVersion }, accountDeps),
  });
  const register = async (input) => {
    const full = { fullName: "Ana Silva", privacyVersion: VERSION, token: DUMMY_TOKEN, ip: "203.0.113.1", ...input };
    try {
      return { status: 200, body: await handleRegister(full, deps(full)) };
    } catch (e) {
      if (e instanceof RegisterError) return { status: e.status, body: { error: { code: e.code, ...e.extra } } };
      throw e;
    }
  };
  return { register, profiles, acceptances, sent, calls, attempts, addProfile, authUsers, accountDeps };
}

// ---- R: fluxo do registo -----------------------------------------------------------
{
  const w = fakeWorld();
  const r1 = await w.register({ email: "nova@example.invalid", token: undefined });
  const r2 = await w.register({ email: "nova@example.invalid", token: "" });
  check("R01", "token em falta: 403 verification_failed, sem conta nem link nem limite de email",
    r1.status === 403 && r1.body.error.code === "verification_failed" && r2.status === 403 && w.calls.create === 0 &&
      w.sent.length === 0 && w.calls.claimEmail === 0 && w.calls.verify === 0, j([r1, r2, w.calls]));
}
{
  const w = fakeWorld({ mode: "teste", secret: CLOUDFLARE_TEST_SECRETS.fail });
  const r = await w.register({ email: "nova@example.invalid" });
  check("R02", "token inválido (teste com 2x): 403 verification_failed, nada criado",
    r.status === 403 && r.body.error.code === "verification_failed" && w.profiles.size === 0 && w.sent.length === 0, j(r));
}
{
  const w = fakeWorld({ mode: "teste", secret: CLOUDFLARE_TEST_SECRETS.spent });
  const r = await w.register({ email: "nova@example.invalid" });
  check("R03", "token já usado (teste com 3x): 403 verification_failed, nada criado",
    r.status === 403 && r.body.error.code === "verification_failed" && w.profiles.size === 0, j(r));
}
{
  const w = fakeWorld({ mode: "ativo", secret: REAL_SECRET });
  const a = await w.register({ email: "a@example.invalid", token: "bom-x" });
  const b = await w.register({ email: "b@example.invalid", token: "bom-x", ip: "203.0.113.2" });
  check("R04", "ativo: o mesmo token reutilizado noutro registo é recusado (403) e não cria a 2.ª conta",
    a.status === 200 && b.status === 403 && b.body.error.code === "verification_failed" &&
      w.profiles.has("a@example.invalid") && !w.profiles.has("b@example.invalid"), j([a, b]));
  const bad = await w.register({ email: "c@example.invalid", token: "lixo" });
  check("R05", "ativo: token inventado é recusado", bad.status === 403 && !w.profiles.has("c@example.invalid"), j(bad));
}
{
  const w = fakeWorld({ mode: "teste" });
  const r = await w.register({ email: "nova@example.invalid" });
  const p = w.profiles.get("nova@example.invalid");
  check("R06", "teste (1x) com o token do widget de teste: resposta neutra, conta cliente, aceitação, link",
    r.status === 200 && j(r.body) === j(NEUTRAL_RESPONSE) && p?.role === "cliente" && p.full_name === "Ana Silva" &&
      w.acceptances.length === 1 && w.acceptances[0].version === VERSION && w.sent.length === 1, j([r, p, w.acceptances]));
}
{
  const w = fakeWorld({ mode: "desligado", url: LOCAL });
  const r = await w.register({ email: "nova@example.invalid", token: undefined });
  check("R07", "desligado (Supabase local): sem token passa, sem chamar a Cloudflare",
    r.status === 200 && w.calls.verify === 0 && w.sent.length === 1, j([r, w.calls]));
}
{
  const w = fakeWorld({ mode: "desligado", url: REMOTE });
  const r = await w.register({ email: "nova@example.invalid", token: undefined });
  const w2 = fakeWorld({ mode: null }); // null: sem TURNSTILE_MODE (undefined usaria o valor por defeito do teste)
  const r2 = await w2.register({ email: "nova@example.invalid" });
  const w3 = fakeWorld({ mode: "ativo", secret: "" });
  const r3 = await w3.register({ email: "nova@example.invalid" });
  check("R08", "produção sem chave válida (desligado remoto, sem modo, ativo sem chave): 503 verification_unavailable, nada feito nem contado",
    [r, r2, r3].every((x) => x.status === 503 && x.body.error.code === "verification_unavailable") &&
      [w, w2, w3].every((x) => x.profiles.size === 0 && x.attempts.length === 0 && x.sent.length === 0), j([r, r2, r3]));
}
{
  const w = fakeWorld({ mode: "teste", secret: REAL_SECRET });
  // Em teste a chave real nunca é usada: o widget de teste passa sempre.
  const r = await w.register({ email: "nova@example.invalid" });
  check("R09", "teste com uma chave real definida por engano: continua em chaves de teste", r.status === 200, j(r));
}

// ---- V: aviso de privacidade ---------------------------------------------------------
{
  const w = fakeWorld();
  const old = await w.register({ email: "nova@example.invalid", privacyVersion: "2025-01-01" });
  const bad = await w.register({ email: "nova@example.invalid", privacyVersion: "x y" });
  const miss = await w.register({ email: "nova@example.invalid", privacyVersion: undefined });
  check("V01", "versão antiga: 409 notice_outdated com current_version, nada feito nem contado",
    old.status === 409 && old.body.error.code === "notice_outdated" && old.body.error.current_version === VERSION &&
      w.profiles.size === 0 && w.attempts.length === 0, j(old));
  check("V02", "versão em falta ou mal formada: 400 invalid_input",
    bad.status === 400 && miss.status === 400 && bad.body.error.code === "invalid_input", j([bad, miss]));
  const w2 = fakeWorld({ notice: null });
  const none = await w2.register({ email: "nova@example.invalid" });
  check("V03", "sem aviso na base de dados: 503 notice_unavailable (registo fechado)",
    none.status === 503 && none.body.error.code === "notice_unavailable" && w2.profiles.size === 0, j(none));
}

// ---- L: limites -------------------------------------------------------------------------
{
  const w = fakeWorld();
  const outs = [];
  for (let i = 1; i <= 6; i++) outs.push(await w.register({ email: `p${i}@example.invalid`, ip: "203.0.113.50" }));
  const created = [...w.profiles.keys()];
  check("L01", "5 registos por hora por IP: o 6.º recebe a MESMA resposta neutra e nada é criado nem enviado",
    outs.every((o) => o.status === 200 && j(o.body) === j(NEUTRAL_RESPONSE)) && created.length === 5 &&
      !w.profiles.has("p6@example.invalid") && w.sent.length === 5, j(created));
  check("L02", "acima do limite de IP a Cloudflare nem é chamada", w.calls.verify === 5, j(w.calls));
  const other = await w.register({ email: "p7@example.invalid", ip: "203.0.113.51" });
  check("L03", "outro IP não é afetado", other.status === 200 && w.profiles.has("p7@example.invalid"), "");
  const noTok = await w.register({ email: "p8@example.invalid", ip: "203.0.113.50", token: undefined });
  check("L04", "acima do limite de IP, mesmo sem token: resposta neutra (nada feito)",
    noTok.status === 200 && j(noTok.body) === j(NEUTRAL_RESPONSE) && !w.profiles.has("p8@example.invalid"), j(noTok));
  const refused = w.attempts.filter((a) => a.refused).length;
  check("L05", "as tentativas recusadas ficam registadas e não contam para a janela", refused === 2, String(refused));
}
{
  const w = fakeWorld();
  w.addProfile("ana@example.invalid", "cliente");
  const outs = [];
  for (let i = 1; i <= 4; i++) outs.push(await w.register({ email: "ana@example.invalid", ip: `203.0.113.${60 + i}` }));
  check("L06", "3 links por hora por email: o 4.º pedido (outro IP) tem a mesma resposta neutra e não chega ao trabalho",
    outs.every((o) => j(o.body) === j(NEUTRAL_RESPONSE)) && w.calls.register === 3 && w.acceptances.length === 3,
    j([w.calls, w.acceptances.length]));
  check("L07", "o limite de 60 s por destinatário (claim_send_slot) evita links repetidos: 1 só envio",
    w.sent.length === 1, String(w.sent.length));
  const other = await w.register({ email: "rui@example.invalid", ip: "203.0.113.70" });
  check("L08", "outro email não é afetado", other.status === 200 && w.profiles.has("rui@example.invalid"), "");
}

// ---- N: resposta neutra e papéis ------------------------------------------------------------
{
  const w = fakeWorld();
  const medId = w.addProfile("med@example.invalid", "mediador", "Mediadora");
  const admId = w.addProfile("adm@example.invalid", "admin", "Admin");
  const cliId = w.addProfile("cli@example.invalid", "cliente", "Nome Original");
  const before = j([...w.profiles.entries()].filter(([e]) => e !== "cli@example.invalid"));
  let ip = 100;
  const run = (email) => w.register({ email, fullName: "Nome Novo", ip: `203.0.113.${ip++}` });
  const rNew = await run("nova@example.invalid");
  const rCli = await run("cli@example.invalid");
  const rMed = await run("med@example.invalid");
  const rAdm = await run("adm@example.invalid");
  const bodies = [rNew, rCli, rMed, rAdm].map((r) => `${r.status} ${j(r.body)}`);
  check("N01", "resposta idêntica (estado e corpo) para conta nova, cliente existente, mediador e admin",
    new Set(bodies).size === 1 && rNew.status === 200, bodies.join(" / "));
  const after = j([...w.profiles.entries()].filter(([e]) => e !== "cli@example.invalid" && e !== "nova@example.invalid"));
  check("N02", "mediador e admin: perfis iguais, sem aceitação, sem link, sem utilizador novo",
    after === before && !w.acceptances.some((a) => a.userId === medId || a.userId === admId) &&
      !w.sent.some((s) => s.userId === medId || s.userId === admId) && w.authUsers.size === 4 &&
      w.calls.register === 2 && w.calls.create === 1, j([after, w.sent, w.calls]));
  const cli = w.profiles.get("cli@example.invalid");
  check("N03", "cliente existente: a mesma conta (sem duplicar), nome não muda, aceita a versão e recebe o link",
    cli.id === cliId && cli.full_name === "Nome Original" && w.acceptances.some((a) => a.userId === cliId) &&
      w.sent.some((s) => s.userId === cliId), j(cli));
  check("N04", "papel fixo: a conta nova é 'cliente'", w.profiles.get("nova@example.invalid")?.role === "cliente", "");
  check("N05", "o corpo neutro não traz nada sobre a conta (só ok e resend_after_seconds)",
    j(Object.keys(NEUTRAL_RESPONSE).sort()) === j(["ok", "resend_after_seconds"]) && Object.isFrozen(NEUTRAL_RESPONSE), "");
}

// ---- A: trabalho com a conta (casos de erro) ---------------------------------------------------
{
  const w = fakeWorld();
  const deps = { ...w.accountDeps, registerAccount: async () => { throw new Error("notice_outdated"); } };
  const out = await processAccount({ email: "x@example.invalid", fullName: "X", version: VERSION }, deps);
  check("A01", "aceitação falha depois de criar o utilizador: o utilizador criado é apagado e não há link",
    out === "failed" && w.calls.deleted.length === 1 && w.sent.length === 0 && w.authUsers.size === 0, j([out, w.calls]));
}
{
  const w = fakeWorld();
  const medId = w.addProfile("med@example.invalid", "mediador");
  // corrida: o perfil ainda não existe na 1.ª procura, mas o utilizador do Auth já existe (mediador convidado agora)
  let first = true;
  const deps = {
    ...w.accountDeps,
    async findProfileByEmail(email) {
      if (first) { first = false; return null; }
      return w.accountDeps.findProfileByEmail(email);
    },
  };
  const out = await processAccount({ email: "med@example.invalid", fullName: "X", version: VERSION }, deps);
  check("A02", "corrida com um convite de mediador: ignorado, nada escrito nem enviado",
    out === "ignored_other_role" && w.calls.register === 0 && w.sent.length === 0 && w.calls.deleted.length === 0 &&
      w.authUsers.has(medId), j([out, w.calls]));
}
{
  const w = fakeWorld();
  const deps = { ...w.accountDeps, registerAccount: async () => "not_client" };
  const out = await processAccount({ email: "y@example.invalid", fullName: "Y", version: VERSION }, deps);
  check("A03", "a base de dados diz not_client a um utilizador acabado de criar: apagado, sem link",
    out === "ignored_other_role" && w.calls.deleted.length === 1 && w.sent.length === 0, j(out));
}
{
  const w = fakeWorld();
  const deps = { ...w.accountDeps, async createAuthUser() { return null; } };
  const out = await processAccount({ email: "z@example.invalid", fullName: "Z", version: VERSION }, deps);
  check("A04", "Auth recusa criar e não há perfil: nada feito, sem link", out === "failed" && w.sent.length === 0, j(out));
}
{
  const w = fakeWorld();
  const deps = { ...w.accountDeps, registerAccount: async () => "conflict" };
  const out = await processAccount({ email: "k@example.invalid", fullName: "K", version: VERSION }, deps);
  check("A05", "conflito de email noutro perfil: utilizador novo apagado, sem link",
    out === "conflict" && w.calls.deleted.length === 1 && w.sent.length === 0, j(out));
}

const fails = results.filter((r) => r.startsWith("FAIL")).length;
console.log(`QA 006a registo: ${results.length - fails} PASS, ${fails} FAIL\n${results.join("\n")}`);
process.exit(fails ? 1 : 0);
