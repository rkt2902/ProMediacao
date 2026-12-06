// account-deletion: decisões puras (sem Deno, sem rede, sem base de dados).
// index.ts liga isto ao Supabase (RPCs da migração 007a, Storage API, Auth) e ao
// mailer. Testado em supabase/tests/007a_deletion_check.mjs com dependências falsas.
//
// Regras
//  * Os registos (console) só levam códigos e contagens: nunca emails, ids de
//    clientes, nomes ou tokens.
//  * Um email que falha nunca bloqueia nada: fica "falhou" (sem fornecedor) ou é
//    tentado de novo pela tarefa agendada (até 3 vezes).
//  * O apagamento só é chamado depois de a Storage API remover os objetos do
//    cliente; se a remoção falhar, regista-se a falha e a próxima corrida repete.
import {
  type RenderedEmail,
  renderCancelledEmail,
  renderCompletedEmail,
  renderRequestedEmail,
} from "./emails.ts";

// ---- erros ------------------------------------------------------------------

/** Erro esperado: o código é o que a app recebe; nunca texto técnico. */
export class DeletionError extends Error {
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

// ---- formas e ligações ------------------------------------------------------

/** Token do link de cancelar: 32 bytes em base64url sem "=", 43 caracteres. */
export function tokenShapeOk(value: unknown): value is string {
  return typeof value === "string" && /^[A-Za-z0-9_-]{43}$/.test(value);
}

/** Comparação em tempo constante (o segredo da tarefa agendada). Segredo curto = sempre falso. */
export function cronSecretOk(provided: string | null | undefined, expected: string | null | undefined): boolean {
  if (!expected || expected.length < 32 || typeof provided !== "string") return false;
  const a = new TextEncoder().encode(provided);
  const b = new TextEncoder().encode(expected);
  let diff = a.length ^ b.length;
  for (let i = 0; i < b.length; i++) diff |= (a[i] ?? 0) ^ b[i];
  return diff === 0;
}

/** Origem da app: APP_URL, ou a origem de AUTH_REDIRECT_URL (001). null se inválida. */
export function appOrigin(appUrl: string | undefined, authRedirectUrl: string | undefined): string | null {
  const raw = appUrl || authRedirectUrl || "";
  try {
    const u = new URL(raw);
    if (u.protocol !== "https:" && u.protocol !== "http:") return null;
    return u.origin;
  } catch {
    return null;
  }
}

/** O token vai no fragmento (#): não chega aos registos do servidor da app nem ao Referer. */
export function cancelUrl(origin: string, token: string): string {
  return `${origin}/cancelar-apagamento#t=${token}`;
}

/** Regresso do link mágico de reautenticação: a página Apagar a conta. */
export function reauthRedirect(origin: string): string {
  return `${origin}/cliente/conta/apagar`;
}

// ---- dependências -------------------------------------------------------------

export type EmailKind = "pedido" | "cancelado";
export type WorkKind = "erase" | "email_pedido" | "email_cancelado";

export interface ClaimedEmail {
  email: string;
  token: string | null;
  requested_at: string;
  scheduled_for: string;
  cancelled_at: string | null;
  offices_withdrawn: number;
}

export interface EraseResult {
  outcome: "completed" | "already_completed" | "not_due" | "cancelled" | "not_found" | "failed";
  email: string | null;
  requested_at: string | null;
  completed_at: string | null;
  code: string | null;
}

export interface CancelResult {
  outcome: "cancelled" | "invalid";
  deletion_id: string | null;
  email: string | null;
  cancelled_at: string | null;
}

/** RPCs da migração 007a (service role). Lançam em erro de rede ou da base de dados. */
export interface DeletionDb {
  pendingWork(limit: number): Promise<{ deletion_id: string; kind: WorkKind }[]>;
  claimEmail(deletionId: string, kind: EmailKind): Promise<ClaimedEmail | null>;
  recordEmail(deletionId: string, kind: EmailKind | "concluido", result: "sent" | "failed" | "not_configured"): Promise<void>;
  claimErase(deletionId: string): Promise<{ bucket_id: string | null; object_names: string[] }[]>;
  recordFailure(deletionId: string, code: string): Promise<void>;
  eraseAccount(deletionId: string): Promise<EraseResult>;
  cancelByToken(token: string): Promise<CancelResult>;
}

export interface Mailer {
  configured(): boolean;
  send(mail: { to: string; subject: string; html: string; text: string }): Promise<"sent" | "failed">;
}

/** Storage API: remove os caminhos; true se removeu (ou já não existiam). */
export interface ObjectStore {
  remove(bucket: string, paths: string[]): Promise<boolean>;
}

export interface Logger {
  (event: string, detail?: string | number): void;
}

export interface RunDeps {
  db: DeletionDb;
  mailer: Mailer;
  store: ObjectStore;
  origin: string | null;
  now: () => Date;
  log: Logger;
  /** Para de pegar trabalho novo depois deste instante (ms desde 1970). */
  deadline: number;
  batch?: number;
}

export interface RunSummary {
  erased: number;
  erase_failed: number;
  emails_sent: number;
  emails_failed: number;
  skipped: number;
}

const STORAGE_CHUNK = 1000; // limite da Storage API por pedido de remoção

// ---- envio de um email da fila ------------------------------------------------

async function sendOne(
  deps: Pick<RunDeps, "mailer" | "log">,
  rendered: RenderedEmail,
  to: string,
): Promise<"sent" | "failed" | "not_configured"> {
  if (!deps.mailer.configured()) return "not_configured";
  try {
    return await deps.mailer.send({ to, subject: rendered.subject, html: rendered.html, text: rendered.text });
  } catch {
    deps.log("email_error", "exception");
    return "failed";
  }
}

/** Reserva, monta, envia e regista um email da fila. null = nada a enviar agora. */
export async function processEmail(
  deps: Pick<RunDeps, "db" | "mailer" | "origin" | "now" | "log">,
  deletionId: string,
  kind: EmailKind,
): Promise<"sent" | "failed" | "not_configured" | null> {
  const claimed = await deps.db.claimEmail(deletionId, kind);
  if (!claimed) return null;
  let result: "sent" | "failed" | "not_configured";
  if (kind === "pedido") {
    if (!deps.origin || !claimed.token) {
      result = "not_configured"; // sem o endereço da app não há link para cancelar
    } else {
      result = await sendOne(deps, renderRequestedEmail({
        recipientEmail: claimed.email,
        requestedAt: new Date(claimed.requested_at),
        scheduledFor: new Date(claimed.scheduled_for),
        officesWithdrawn: Number(claimed.offices_withdrawn) || 0,
        cancelUrl: cancelUrl(deps.origin, claimed.token),
        sentAt: deps.now(),
      }), claimed.email);
    }
  } else {
    result = await sendOne(deps, renderCancelledEmail({
      recipientEmail: claimed.email,
      cancelledAt: new Date(claimed.cancelled_at ?? deps.now().toISOString()),
      sentAt: deps.now(),
    }), claimed.email);
  }
  await deps.db.recordEmail(deletionId, kind, result);
  deps.log("email_" + kind, result);
  return result;
}

// ---- apagamento de uma conta ---------------------------------------------------

/** Storage primeiro (Storage API), depois a transação da base de dados. */
export async function processErase(
  deps: Pick<RunDeps, "db" | "mailer" | "store" | "now" | "log">,
  deletionId: string,
): Promise<"completed" | "failed" | "skipped"> {
  const claim = await deps.db.claimErase(deletionId);
  if (claim.length === 0) return "skipped"; // não vencido, já reservado, cancelado ou concluído

  for (const group of claim) {
    if (!group.bucket_id || group.object_names.length === 0) continue;
    for (let i = 0; i < group.object_names.length; i += STORAGE_CHUNK) {
      let ok = false;
      try {
        ok = await deps.store.remove(group.bucket_id, group.object_names.slice(i, i + STORAGE_CHUNK));
      } catch {
        ok = false;
      }
      if (!ok) {
        await deps.db.recordFailure(deletionId, "storage_remove_failed");
        deps.log("erase", "storage_remove_failed");
        return "failed";
      }
    }
  }

  const res = await deps.db.eraseAccount(deletionId);
  if (res.outcome !== "completed") {
    deps.log("erase", res.code ?? res.outcome);
    return res.outcome === "failed" ? "failed" : "skipped";
  }
  deps.log("erase", "completed");

  // Último email: o endereço só existe nesta resposta (já não está guardado).
  if (res.email) {
    const result = await sendOne(deps, renderCompletedEmail({
      recipientEmail: res.email,
      requestedAt: new Date(res.requested_at ?? deps.now().toISOString()),
      completedAt: new Date(res.completed_at ?? deps.now().toISOString()),
      sentAt: deps.now(),
    }), res.email);
    await deps.db.recordEmail(deletionId, "concluido", result);
    deps.log("email_concluido", result);
  }
  return "completed";
}

// ---- corrida da tarefa agendada ------------------------------------------------

export async function runWork(deps: RunDeps): Promise<RunSummary> {
  const summary: RunSummary = { erased: 0, erase_failed: 0, emails_sent: 0, emails_failed: 0, skipped: 0 };
  const seen = new Set<string>();
  for (let round = 0; round < 10 && Date.now() < deps.deadline; round++) {
    const work = (await deps.db.pendingWork(deps.batch ?? 20)).filter((w) => !seen.has(w.deletion_id + w.kind));
    if (work.length === 0) break;
    for (const w of work) {
      if (Date.now() >= deps.deadline) break;
      seen.add(w.deletion_id + w.kind);
      try {
        if (w.kind === "erase") {
          const r = await processErase(deps, w.deletion_id);
          if (r === "completed") summary.erased++;
          else if (r === "failed") summary.erase_failed++;
          else summary.skipped++;
        } else {
          const r = await processEmail(deps, w.deletion_id, w.kind === "email_pedido" ? "pedido" : "cancelado");
          if (r === "sent") summary.emails_sent++;
          else if (r === null) summary.skipped++;
          else summary.emails_failed++;
        }
      } catch {
        // Um caso que falha não para os outros; a próxima corrida repete.
        deps.log("work_error", w.kind);
        if (w.kind === "erase") summary.erase_failed++;
        else summary.emails_failed++;
      }
    }
  }
  return summary;
}

// ---- cancelar pelo link do email (sem sessão) ---------------------------------

export async function handleCancelByLink(
  deps: Pick<RunDeps, "db" | "mailer" | "origin" | "now" | "log">,
  token: unknown,
): Promise<{ ok: true; outcome: "cancelled" | "invalid"; email?: string }> {
  // Nunca diz porquê (caducado, usado, de outra conta, mal copiado).
  if (!tokenShapeOk(token)) return { ok: true, outcome: "invalid" };
  const res = await deps.db.cancelByToken(token);
  if (res.outcome !== "cancelled" || !res.deletion_id) return { ok: true, outcome: "invalid" };
  try {
    await processEmail(deps, res.deletion_id, "cancelado");
  } catch {
    deps.log("email_cancelado", "deferred"); // a tarefa agendada envia depois
  }
  return { ok: true, outcome: "cancelled", ...(res.email ? { email: res.email } : {}) };
}

// ---- reautenticação: link mágico com regresso à página Apagar a conta --------

export interface ReauthDeps {
  origin: string | null;
  now: () => Date;
  log: Logger;
  isPending(userId: string): Promise<boolean>;
  /** Limite de 60 s por destinatário (001b). Lança DeletionError 429 too_soon. */
  claimSlot(email: string): Promise<void>;
  /** Marca (ou limpa) o propósito do email no user_metadata, para o template. */
  setPurpose(userId: string, purpose: "apagar" | ""): Promise<boolean>;
  /** Pede o link mágico ao Supabase Auth. true = aceite. */
  sendMagicLink(email: string, redirectTo: string): Promise<boolean>;
}

export const RESEND_WINDOW_SECONDS = 60;

export async function handleReauth(
  deps: ReauthDeps,
  caller: { id: string; role: string; email: string | null },
): Promise<{ ok: true; next_allowed_at: string }> {
  if (caller.role !== "cliente" || !caller.email) throw new DeletionError(403, "forbidden");
  if (!deps.origin) throw new DeletionError(503, "email_unavailable");
  if (await deps.isPending(caller.id)) throw new DeletionError(409, "already_pending");
  await deps.claimSlot(caller.email);

  const sentAt = deps.now();
  if (!(await deps.setPurpose(caller.id, "apagar"))) {
    deps.log("reauth", "metadata_error");
    throw new DeletionError(502, "send_failed", { retry_after_seconds: RESEND_WINDOW_SECONDS });
  }
  let sent = false;
  try {
    sent = await deps.sendMagicLink(caller.email, reauthRedirect(deps.origin));
  } finally {
    // O Auth monta o email durante o pedido: limpar logo, para um link de entrada
    // futuro (pedido de um mediador, Entrar) não sair com o texto do apagamento.
    if (!(await deps.setPurpose(caller.id, ""))) deps.log("reauth", "metadata_reset_error");
  }
  if (!sent) throw new DeletionError(502, "send_failed", { retry_after_seconds: RESEND_WINDOW_SECONDS });
  deps.log("reauth", "sent");
  return { ok: true, next_allowed_at: new Date(sentAt.getTime() + RESEND_WINDOW_SECONDS * 1000).toISOString() };
}
