// account-deletion (feature 007a): emails do apagamento da conta, cancelar pelo
// link do email, reautenticação por link mágico e o apagamento final (Storage +
// base de dados). A lógica está em logic.ts (testada sem rede); aqui só se liga
// ao Supabase. Contrato completo no cabeçalho da migração
// 20261207120000_007a_account_deletion.sql (item 6) e no README desta pasta.
//
// POST { action: "run" }              tarefa agendada (pg_cron -> pg_net), com o
//                                     cabeçalho x-cron-secret. Responde logo e
//                                     trabalha em segundo plano (até ~100 s).
// POST { action: "reauth" }           cliente com sessão: envia o link mágico
//                                     "Confirme que é você" com regresso a
//                                     /cliente/conta/apagar.
// POST { action: "cancel_by_link", token }
//                                     sem sessão (chave anon): cancela pelo token
//                                     de uso único e termina TODAS as sessões.
//
// Publicada com verificação de JWT (como as outras): a tarefa agendada e a página
// sem sessão enviam a chave anon. Registos só com códigos e contagens.
import { admin, anon, requireCaller } from "../_shared/clients.ts";
import { ApiError, runInBackground, serveFn } from "../_shared/http.ts";
import { claimSendSlot } from "../_shared/requests.ts";
import { isEmailConfigured, sendEmail } from "../_shared/mailer.ts";
import {
  appOrigin,
  type CancelResult,
  type ClaimedEmail,
  cronSecretOk,
  DeletionError,
  type DeletionDb,
  type EraseResult,
  handleCancelByLink,
  handleReauth,
  runWork,
} from "./logic.ts";

const ORIGIN = appOrigin(Deno.env.get("APP_URL"), Deno.env.get("AUTH_REDIRECT_URL"));
const RUN_BUDGET_MS = 100_000;

const log = (event: string, detail?: string | number) => console.log(event, detail ?? "");

function rpcError(name: string, code: string | undefined): never {
  console.error("rpc_error", name, code ?? "unknown");
  throw new Error("rpc_error");
}

const db: DeletionDb = {
  async pendingWork(limit) {
    const { data, error } = await admin.rpc("account_deletion_pending_work", { p_limit: limit });
    if (error) rpcError("pending_work", error.code);
    return data ?? [];
  },
  async claimEmail(id, kind) {
    const { data, error } = await admin.rpc("account_deletion_claim_email", { p_deletion_id: id, p_kind: kind });
    if (error) rpcError("claim_email", error.code);
    return ((data ?? [])[0] as ClaimedEmail | undefined) ?? null;
  },
  async recordEmail(id, kind, result) {
    const { error } = await admin.rpc("account_deletion_record_email", {
      p_deletion_id: id,
      p_kind: kind,
      p_result: result,
    });
    if (error) rpcError("record_email", error.code);
  },
  async claimErase(id) {
    const { data, error } = await admin.rpc("account_deletion_claim_erase", { p_deletion_id: id });
    if (error) rpcError("claim_erase", error.code);
    return (data ?? []) as { bucket_id: string | null; object_names: string[] }[];
  },
  async recordFailure(id, code) {
    const { error } = await admin.rpc("account_deletion_record_failure", { p_deletion_id: id, p_code: code });
    if (error) rpcError("record_failure", error.code);
  },
  async eraseAccount(id) {
    const { data, error } = await admin.rpc("erase_account", { p_deletion_id: id });
    if (error) rpcError("erase_account", error.code);
    return (data ?? [])[0] as EraseResult;
  },
  async cancelByToken(token) {
    const { data, error } = await admin.rpc("cancel_account_deletion_by_token", { p_token: token });
    if (error) rpcError("cancel_by_token", error.code);
    return ((data ?? [])[0] as CancelResult | undefined) ??
      { outcome: "invalid", deletion_id: null, email: null, cancelled_at: null };
  },
};

const mailer = { configured: isEmailConfigured, send: sendEmail };

const store = {
  async remove(bucket: string, paths: string[]) {
    const { error } = await admin.storage.from(bucket).remove(paths);
    if (error) console.error("storage_error", (error as { statusCode?: string }).statusCode ?? "unknown");
    return !error;
  },
};

function asApiError(e: unknown): never {
  if (e instanceof DeletionError) throw new ApiError(e.status, e.code, e.extra);
  throw e;
}

serveFn(async (req, body) => {
  const action = body.action;

  if (action === "run") {
    if (!cronSecretOk(req.headers.get("x-cron-secret"), Deno.env.get("ACCOUNT_DELETION_CRON_SECRET"))) {
      throw new ApiError(401, "unauthenticated");
    }
    const work = runWork({
      db,
      mailer,
      store,
      origin: ORIGIN,
      now: () => new Date(),
      log,
      deadline: Date.now() + RUN_BUDGET_MS,
    }).then((summary) => log("run_summary", JSON.stringify(summary)));
    const pending = runInBackground(work);
    if (pending) await pending; // fora do runtime do Supabase (testes locais)
    return { ok: true, accepted: true };
  }

  if (action === "cancel_by_link") {
    return await handleCancelByLink({ db, mailer, origin: ORIGIN, now: () => new Date(), log }, body.token);
  }

  if (action === "reauth") {
    const caller = await requireCaller(req);
    const { data: found } = await admin.auth.admin.getUserById(caller.id);
    const user = found?.user;
    try {
      return await handleReauth({
        origin: ORIGIN,
        now: () => new Date(),
        log,
        async isPending(userId) {
          const { data, error } = await admin.from("account_deletions").select("id")
            .eq("client_id", userId).eq("status", "pendente").limit(1);
          if (error) rpcError("is_pending", error.code);
          return (data ?? []).length > 0;
        },
        claimSlot: claimSendSlot, // lança ApiError 429 too_soon
        async setPurpose(userId, purpose) {
          const meta = { ...(user?.user_metadata ?? {}) } as Record<string, unknown>;
          const next = purpose === "apagar"
            ? { ...meta, purpose: "apagar", office_name: "", mediator_name: "" }
            : { ...meta, purpose: null };
          const { error } = await admin.auth.admin.updateUserById(userId, { user_metadata: next });
          if (error) console.error("metadata_error", error.code ?? "unknown");
          return !error;
        },
        async sendMagicLink(email, redirectTo) {
          const { error } = await anon.auth.signInWithOtp({
            email,
            options: { shouldCreateUser: false, emailRedirectTo: redirectTo },
          });
          if (error) console.error("otp_error", error.code ?? String(error.status ?? "unknown"));
          return !error;
        },
      }, { id: caller.id, role: caller.role, email: user?.email ?? null });
    } catch (e) {
      asApiError(e);
    }
  }

  throw new ApiError(400, "invalid_input");
});
