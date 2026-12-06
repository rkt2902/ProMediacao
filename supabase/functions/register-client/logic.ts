// register-client: decisões puras (sem Deno, sem rede, sem base de dados).
// Testado em supabase/tests/006a_register_check.mjs com dependências falsas.
// index.ts liga isto ao Supabase e à Cloudflare.

// ---- erros ------------------------------------------------------------------

/** Erro esperado: o código é o que a app recebe; nunca texto técnico. */
export class RegisterError extends Error {
  status: number;
  code: string;
  extra: Record<string, unknown>;
  constructor(status: number, code: string, extra: Record<string, unknown> = {}) {
    super(code);
    this.status = status;
    this.code = code;
    this.extra = extra;
  }
}

/** A resposta de sucesso é SEMPRE esta, aconteça o que acontecer depois (story 1.2 e 1.3). */
export const NEUTRAL_RESPONSE: Readonly<{ ok: true; resend_after_seconds: number }> = Object.freeze({
  ok: true,
  resend_after_seconds: 60,
});

// ---- Turnstile: modos (005 story 3.8) ----------------------------------------

/** Chaves secretas de TESTE públicas da Cloudflare (documentação Turnstile, "Testing"). */
export const CLOUDFLARE_TEST_SECRETS = Object.freeze({
  pass: "1x0000000000000000000000000000000AA", // passa sempre
  fail: "2x0000000000000000000000000000000AA", // falha sempre
  spent: "3x0000000000000000000000000000000AA", // "token já usado"
});

export const SITEVERIFY_URL = "https://challenges.cloudflare.com/turnstile/v0/siteverify";

export type TurnstileConfig =
  | { kind: "verify"; mode: "ativo" | "teste"; secret: string }
  | { kind: "skip"; mode: "desligado" }
  | { kind: "closed"; reason: "mode_missing" | "mode_unknown" | "secret_missing" | "secret_is_test" | "disabled_not_local" };

const TEST_SECRET_RE = /^[123]x0+AA$/;
// Chaves secretas reais começam por "0x" (ex.: 0x4AAAA...). Outro formato = falha fechado.
const REAL_SECRET_RE = /^0x[0-9A-Za-z_-]{20,}$/;
const LOCAL_HOSTS = new Set(["localhost", "127.0.0.1", "[::1]", "::1", "kong", "host.docker.internal"]);

export function isCloudflareTestSecret(secret: string | undefined | null): boolean {
  return typeof secret === "string" && TEST_SECRET_RE.test(secret.trim());
}

/** O Supabase local (supabase start / functions serve) usa um destes anfitriões. */
export function isLocalSupabase(supabaseUrl: string | undefined | null): boolean {
  if (!supabaseUrl) return false;
  try {
    return LOCAL_HOSTS.has(new URL(supabaseUrl).hostname.toLowerCase());
  } catch {
    return false;
  }
}

/**
 * Uma só configuração: TURNSTILE_MODE (+ TURNSTILE_SECRET_KEY no modo ativo).
 *  - ativo:     chave real obrigatória; em falta, ou se for uma chave de teste: fechado.
 *  - teste:     chaves de teste públicas da Cloudflare (1x... por defeito; 2x/3x se
 *               TURNSTILE_SECRET_KEY for uma delas, para o QA ver as recusas).
 *  - desligado: sem verificação, SÓ num Supabase local; no projeto remoto: fechado.
 *  - em falta ou outro valor: fechado (nunca aberto por omissão).
 */
export function resolveTurnstileConfig(env: {
  mode?: string | null;
  secret?: string | null;
  supabaseUrl?: string | null;
}): TurnstileConfig {
  const mode = (env.mode ?? "").trim().toLowerCase();
  const secret = (env.secret ?? "").trim();
  if (!mode) return { kind: "closed", reason: "mode_missing" };
  if (mode === "ativo") {
    if (!secret) return { kind: "closed", reason: "secret_missing" };
    if (isCloudflareTestSecret(secret)) return { kind: "closed", reason: "secret_is_test" };
    if (!REAL_SECRET_RE.test(secret)) return { kind: "closed", reason: "secret_missing" };
    return { kind: "verify", mode: "ativo", secret };
  }
  if (mode === "teste") {
    return {
      kind: "verify",
      mode: "teste",
      secret: isCloudflareTestSecret(secret) ? secret : CLOUDFLARE_TEST_SECRETS.pass,
    };
  }
  if (mode === "desligado") {
    return isLocalSupabase(env.supabaseUrl)
      ? { kind: "skip", mode: "desligado" }
      : { kind: "closed", reason: "disabled_not_local" };
  }
  return { kind: "closed", reason: "mode_unknown" };
}

export type TokenVerdict = "ok" | "failed" | "unavailable";

/** Token presente e no formato aceite pela Cloudflare (máx. 2048 caracteres). */
export function tokenShapeOk(token: unknown): token is string {
  return typeof token === "string" && token.trim().length > 0 && token.length <= 2048;
}

/**
 * Lê a resposta do siteverify. Token em falta, inválido, expirado ou reutilizado
 * ("timeout-or-duplicate") = "failed". Chave secreta errada, erro interno da
 * Cloudflare ou resposta estranha = "unavailable" (falha fechado, sem conta nem link).
 */
export function interpretSiteverify(httpStatus: number, body: unknown): TokenVerdict {
  if (httpStatus !== 200 || !body || typeof body !== "object") return "unavailable";
  const b = body as { success?: unknown; ["error-codes"]?: unknown };
  if (b.success === true) return "ok";
  const codes = Array.isArray(b["error-codes"]) ? (b["error-codes"] as unknown[]).map(String) : [];
  if (codes.some((c) => c === "missing-input-secret" || c === "invalid-input-secret" || c === "internal-error")) {
    return "unavailable";
  }
  return "failed";
}

type FetchLike = (url: string, init: { method: string; body: unknown; signal?: unknown }) => Promise<{
  status: number;
  json(): Promise<unknown>;
}>;

/** Verificação no servidor (POST siteverify). Rede em baixo ou demora > 5 s: "unavailable". */
export async function verifyTurnstileToken(
  config: Extract<TurnstileConfig, { kind: "verify" }>,
  token: string,
  ip: string | null,
  fetchFn: FetchLike,
  idempotencyKey?: string,
): Promise<TokenVerdict> {
  const form = new URLSearchParams();
  form.set("secret", config.secret);
  form.set("response", token);
  if (ip) form.set("remoteip", ip);
  if (idempotencyKey) form.set("idempotency_key", idempotencyKey);
  try {
    const signal = typeof AbortSignal !== "undefined" && "timeout" in AbortSignal
      ? AbortSignal.timeout(5000)
      : undefined;
    const res = await fetchFn(SITEVERIFY_URL, { method: "POST", body: form, signal });
    let body: unknown = null;
    try {
      body = await res.json();
    } catch {
      body = null;
    }
    return interpretSiteverify(res.status, body);
  } catch {
    return "unavailable";
  }
}

// ---- IP e hashes --------------------------------------------------------------

/** IPv4 em 4 octetos decimais (sem zeros à esquerda), ou null. */
export function parseIPv4(s: string): number[] | null {
  const parts = s.split(".");
  if (parts.length !== 4) return null;
  const out: number[] = [];
  for (const p of parts) {
    if (!/^(0|[1-9][0-9]{0,2})$/.test(p)) return null;
    const n = Number(p);
    if (n > 255) return null;
    out.push(n);
  }
  return out;
}

/** IPv6 em 8 grupos de 16 bits ("::", IPv4 no fim e zona %... aceites), ou null. */
export function parseIPv6(s: string): number[] | null {
  let x = s;
  const zone = x.indexOf("%");
  if (zone >= 0) x = x.slice(0, zone);
  if (!x.includes(":") || !/^[0-9a-fA-F:.]+$/.test(x)) return null;

  let tail: number[] = [];
  if (x.includes(".")) {
    const cut = x.lastIndexOf(":");
    const v4 = parseIPv4(x.slice(cut + 1));
    if (!v4) return null;
    tail = [(v4[0] << 8) | v4[1], (v4[2] << 8) | v4[3]];
    x = x.slice(0, cut + 1);
    if (!x.endsWith("::")) x = x.slice(0, -1);
  }

  const halves = x.split("::");
  if (halves.length > 2) return null;
  const group = (g: string) => (/^[0-9a-fA-F]{1,4}$/.test(g) ? parseInt(g, 16) : null);
  const read = (h: string): number[] | null => {
    if (h === "") return [];
    const out: number[] = [];
    for (const g of h.split(":")) {
      const v = group(g);
      if (v === null) return null;
      out.push(v);
    }
    return out;
  };
  const head = read(halves[0]);
  const rest = halves.length === 2 ? read(halves[1]) : [];
  if (!head || !rest) return null;
  const known = head.length + rest.length + tail.length;
  if (halves.length === 1) return known === 8 ? [...head, ...tail] : null;
  if (known > 7) return null;
  return [...head, ...new Array(8 - known).fill(0), ...rest, ...tail];
}

/**
 * IP de quem chama. Ordem: cf-connecting-ip (posto pela Cloudflare à frente do
 * Supabase), x-real-ip, o primeiro de x-forwarded-for. Só um IPv4 ou IPv6
 * válido conta. Sem IP válido: null (ver ipLimitKey e o registo "ip_missing").
 */
export function clientIp(headers: { get(name: string): string | null }): string | null {
  const candidates = [
    headers.get("cf-connecting-ip"),
    headers.get("x-real-ip"),
    (headers.get("x-forwarded-for") ?? "").split(",")[0],
  ];
  for (const raw of candidates) {
    const v = (raw ?? "").trim();
    if (v && v.length <= 64 && (parseIPv4(v) || parseIPv6(v))) return v.toLowerCase();
  }
  return null;
}

/**
 * Chave do limite por IP (006a2, R6). IPv4: o endereço. IPv6: o prefixo /64
 * (um /64 é normalmente uma só ligação e dá endereços sem fim); IPv4 mapeado
 * em IPv6 (::ffff:a.b.c.d) conta como o IPv4. Sem IP válido: null (contador
 * partilhado "unknown").
 */
export function ipLimitKey(ip: string | null): string | null {
  if (!ip) return null;
  const v4 = parseIPv4(ip);
  if (v4) return v4.join(".");
  const v6 = parseIPv6(ip);
  if (!v6) return null;
  if (v6.slice(0, 5).every((g) => g === 0) && v6[5] === 0xffff) {
    return [v6[6] >> 8, v6[6] & 255, v6[7] >> 8, v6[7] & 255].join(".");
  }
  return `${v6.slice(0, 4).map((g) => g.toString(16)).join(":")}::/64`;
}

/** HMAC-SHA-256 em hex (64). O IP e o email nunca chegam à base de dados em claro. */
export async function hmacHex(secret: string, message: string): Promise<string> {
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey("raw", enc.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, [
    "sign",
  ]);
  const sig = await crypto.subtle.sign("HMAC", key, enc.encode(message));
  return Array.from(new Uint8Array(sig), (b) => b.toString(16).padStart(2, "0")).join("");
}

export function throttleKey(bucket: "ip" | "email", value: string | null): string {
  return `register:${bucket}:${value ?? "unknown"}`;
}

// ---- versão do aviso ------------------------------------------------------------

const VERSION_RE = /^[0-9A-Za-z._-]{1,50}$/;

export function versionShapeOk(v: unknown): v is string {
  return typeof v === "string" && VERSION_RE.test(v);
}

// ---- fluxo do pedido (síncrono: o que decide a resposta) -------------------------

export interface RegisterInput {
  email: string; // já limpo (minúsculas)
  fullName: string; // já limpo
  privacyVersion: unknown;
  token: unknown;
  ip: string | null;
}

export interface RegisterDeps {
  turnstile: TurnstileConfig;
  /** Versão em vigor do aviso ('aviso_privacidade'), ou null se não houver nenhuma. */
  currentNoticeVersion(): Promise<string | null>;
  verifyToken(config: Extract<TurnstileConfig, { kind: "verify" }>, token: string, ip: string | null): Promise<TokenVerdict>;
  /** claim_register_slot: 0 = permitido; > 0 = recusado. */
  claim(bucket: "ip" | "email", value: string | null): Promise<number>;
  /** Arranca o trabalho com a conta (aceitação, link) para correr DEPOIS de responder. */
  startAccountWork(): Promise<unknown> | void;
  log?(event: string): void;
}

/**
 * Ordem (cada passo só corre se o anterior passou):
 *  1. Turnstile mal configurado            -> 503 verification_unavailable (fechado)
 *  2. versão do aviso mal formada          -> 400 invalid_input
 *     sem aviso na base de dados           -> 503 notice_unavailable
 *     versão diferente da em vigor         -> 409 notice_outdated + current_version
 *  3. limite por IP (conta TODAS as tentativas que chegam aqui, com ou sem token;
 *     IPv6 agrupado por /64; sem IP: regista "ip_missing" e usa o contador
 *     partilhado "unknown")
 *     excedido                             -> resposta neutra, nada feito
 *  4. Turnstile: em falta / inválido / reutilizado -> 403 verification_failed
 *     Cloudflare indisponível ou chave errada      -> 503 verification_unavailable
 *  5. limite por email (3 por hora) excedido -> resposta neutra, nada feito
 *  6. resposta neutra; o trabalho com a conta corre depois de responder.
 */
export async function handleRegister(input: RegisterInput, deps: RegisterDeps): Promise<typeof NEUTRAL_RESPONSE> {
  const log = deps.log ?? (() => {});
  if (deps.turnstile.kind === "closed") {
    log(`turnstile_closed:${deps.turnstile.reason}`);
    throw new RegisterError(503, "verification_unavailable");
  }

  if (!versionShapeOk(input.privacyVersion)) throw new RegisterError(400, "invalid_input");
  const current = await deps.currentNoticeVersion();
  if (!current) throw new RegisterError(503, "notice_unavailable");
  if (input.privacyVersion !== current) {
    throw new RegisterError(409, "notice_outdated", { current_version: current });
  }

  const ipKey = ipLimitKey(input.ip);
  if (!ipKey) log("ip_missing"); // sem dados pessoais: só o facto
  if ((await deps.claim("ip", ipKey)) > 0) {
    log("limit_ip");
    return NEUTRAL_RESPONSE;
  }

  if (deps.turnstile.kind === "verify") {
    if (!tokenShapeOk(input.token)) throw new RegisterError(403, "verification_failed");
    const verdict = await deps.verifyToken(deps.turnstile, input.token, input.ip);
    if (verdict === "unavailable") throw new RegisterError(503, "verification_unavailable");
    if (verdict !== "ok") throw new RegisterError(403, "verification_failed");
  }

  if ((await deps.claim("email", input.email)) > 0) {
    log("limit_email");
    return NEUTRAL_RESPONSE;
  }

  const pending = deps.startAccountWork();
  if (pending) await pending; // fora do runtime do Supabase (testes locais)
  return NEUTRAL_RESPONSE;
}

// ---- trabalho depois de responder (nunca muda a resposta) -------------------------

/** register_client_pending (006a2): só grava o registo pendente, nunca o perfil. */
export type PendingOutcome = "pending" | "existing" | "no_user" | "not_client" | "conflict";

export interface AccountDeps {
  /**
   * RPC register_client_pending: procura o utilizador do Auth e o perfil PELO EMAIL
   * e grava o registo pendente (nome, versão do aviso, 24 h). O perfil e a
   * aceitação só nascem no início de sessão pelo link (trigger na base de dados).
   */
  registerPending(email: string, fullName: string, version: string): Promise<{ outcome: PendingOutcome; userId: string | null }>;
  /** auth.admin.createUser com email confirmado (o link mágico precisa do utilizador). */
  createAuthUser(email: string): Promise<string | null>;
  deleteAuthUser(id: string): Promise<void>;
  /** claim_send_slot (60 s por destinatário, partilhado com os convites): true = pode enviar. */
  claimSendSlot(email: string): Promise<boolean>;
  /** Link mágico do Auth (shouldCreateUser: false, redirect AUTH_REDIRECT_URL). */
  sendMagicLink(userId: string, email: string): Promise<void>;
  log?(event: string): void;
}

export type AccountOutcome =
  | "ignored_other_role"
  | "pending_and_sent"
  | "existing_and_sent"
  | "throttled"
  | "conflict"
  | "failed";

/**
 * Papel fixo cliente. Email de mediador ou admin: nada é criado, alterado nem
 * enviado. Sem utilizador do Auth: cria-o (sem perfil) e volta a pedir o
 * pendente. Antes do clique no link não há perfil nem aceitação (006a2, R4).
 * Email de um cliente que já existe: pendente (só a aceitação, no próximo
 * início de sessão) e link.
 */
export async function processAccount(
  input: { email: string; fullName: string; version: string },
  deps: AccountDeps,
): Promise<AccountOutcome> {
  const log = deps.log ?? (() => {});
  let createdId: string | null = null;
  const undo = async () => {
    if (createdId) await deps.deleteAuthUser(createdId);
  };

  let r: { outcome: PendingOutcome; userId: string | null };
  try {
    r = await deps.registerPending(input.email, input.fullName, input.version);
    if (r.outcome === "no_user") {
      createdId = await deps.createAuthUser(input.email);
      // createdId null = corrida (outro pedido criou-o agora): a 2.ª chamada encontra-o.
      r = await deps.registerPending(input.email, input.fullName, input.version);
    }
  } catch (e) {
    log(`register_pending_error:${e instanceof Error ? e.message : "unknown"}`);
    await undo();
    return "failed";
  }

  if (r.outcome === "not_client") {
    await undo();
    return "ignored_other_role";
  }
  if (r.outcome === "conflict") {
    await undo();
    log("register_pending_conflict");
    return "conflict";
  }
  if ((r.outcome !== "pending" && r.outcome !== "existing") || !r.userId) {
    await undo();
    log("create_user_failed");
    return "failed";
  }

  if (!(await deps.claimSendSlot(input.email))) {
    log("send_too_soon");
    return "throttled";
  }
  await deps.sendMagicLink(r.userId, input.email);
  return r.outcome === "existing" ? "existing_and_sent" : "pending_and_sent";
}
