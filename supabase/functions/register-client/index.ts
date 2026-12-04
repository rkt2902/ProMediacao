// register-client (feature 006a, tarefa 1b): registo aberto do cliente, sem sessão.
//
// =============================================================================
// CONTRATO (para a app)
// =============================================================================
// Chamar SEM sessão, com a chave anon (como o pedido de link da 001):
//   functions.invoke('register-client', body: {...})
// Só POST, corpo JSON até 4 KB. Erros: { "error": { "code": "...", ... } }.
//
// (A) Ler o aviso de privacidade em vigor (ecrã "Criar conta de cliente"):
//   { "action": "notice" }
//   200 { "ok": true, "notice": { "version": "2026-12-03", "content": "...",
//                                 "is_draft": true, "needs_legal_review": true } }
//   Mostrar "Versão {version}" + " · rascunho" se is_draft. Sem Turnstile nem limites.
//   503 notice_unavailable: nenhum aviso na base de dados (registo fechado).
//
// (B) Registar / pedir o link (botão "Continuar com o email"):
//   { "action": "register" (opcional, é o valor por defeito),
//     "email": "...", "full_name": "...",
//     "privacy_version": "<version lida em (A)>",
//     "turnstile_token": "<token do widget>" }
//   200 SEMPRE IGUAL: { "ok": true, "resend_after_seconds": 60 }
//     para conta nova, conta de cliente existente, email de mediador ou admin,
//     e acima dos limites (5 por hora por IP, 3 por hora por email). Nunca diz se
//     o email existe. A app mostra o "Enviado" do design e "Enviar outra vez"
//     desativado durante resend_after_seconds; "Enviar outra vez" é um pedido (B)
//     novo, com um token Turnstile NOVO (cada token só serve uma vez).
//   O que acontece depois de responder (não muda a resposta):
//     - sem conta: cria o utilizador do Auth (service role, email confirmado: só
//       quem controla a caixa de email recebe o link) e o perfil com papel fixo
//       'cliente', grava a aceitação da versão e envia o link mágico do Auth
//       (redirect AUTH_REDIRECT_URL, o mesmo da 001);
//     - cliente que já existe: a mesma conta (perfil e nome não mudam), grava a
//       aceitação e envia o link;
//     - mediador ou admin: nada é criado, alterado ou enviado;
//     - outro envio ao mesmo email há menos de 60 s (inclui convites): não envia.
//   Erros (nada criado, nada enviado):
//     400 invalid_input            email, nome (1-200, sem < >) ou versão mal formados;
//                                  action desconhecida; 413 corpo > 4 KB
//     403 verification_failed      token Turnstile em falta, inválido, expirado ou
//                                  reutilizado -> "Não foi possível verificar. Tente de novo"
//                                  (reiniciar o widget)
//     503 verification_unavailable Turnstile mal configurado (falha fechado) ou a
//                                  Cloudflare não respondeu -> a mesma copy de 403
//     409 notice_outdated          + current_version: o aviso mudou; voltar a (A),
//                                  mostrar o texto novo e pedir de novo
//     503 notice_unavailable       sem aviso na base de dados -> erro genérico
//     500 server_error             outro erro -> erro genérico com "Tentar de novo"
//     405 method_not_allowed       não é POST
//
// Configuração (segredos; nomes no README):
//   TURNSTILE_MODE      ativo | teste | desligado. Em falta ou outro valor: FECHADO.
//   TURNSTILE_SECRET_KEY  só no modo ativo (chave real 0x...). No modo teste é
//                       opcional e só aceita as chaves de teste da Cloudflare
//                       (1x... passa sempre, por defeito; 2x... falha sempre;
//                       3x... "token já usado").
//   desligado só funciona num Supabase local; no projeto remoto fica FECHADO.
//   AUTH_REDIRECT_URL   o mesmo da 001 (link mágico). ALLOWED_ORIGINS para CORS.
//
// Base de dados: migração 20261204130000_006a1b_register.sql (claim_register_slot,
// register_client_account, privacy_notice_acceptances), claim_send_slot (001b).
// Decisões puras em ./logic.ts (testadas em supabase/tests/006a_register_check.mjs).
// Registos só com códigos: nunca emails, IP, nomes nem tokens.
import { admin } from "../_shared/clients.ts";
import { ApiError, cleanEmail, cleanName, runInBackground, serveFn } from "../_shared/http.ts";
import { claimSendSlot, deliverRequest } from "../_shared/requests.ts";
import {
  clientIp,
  handleRegister,
  hmacHex,
  processAccount,
  RegisterError,
  resolveTurnstileConfig,
  throttleKey,
  verifyTurnstileToken,
  type Role,
} from "./logic.ts";

const HASH_SECRET = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

function turnstileConfig() {
  return resolveTurnstileConfig({
    mode: Deno.env.get("TURNSTILE_MODE"),
    secret: Deno.env.get("TURNSTILE_SECRET_KEY"),
    supabaseUrl: Deno.env.get("SUPABASE_URL"),
  });
}

async function currentNotice() {
  const { data, error } = await admin
    .from("public_request_texts")
    .select("version, content, is_draft, needs_legal_review")
    .eq("kind", "aviso_privacidade")
    .order("created_at", { ascending: false })
    .order("version", { ascending: false })
    .limit(1)
    .maybeSingle();
  if (error) {
    console.error("notice_error", error.code ?? "unknown");
    throw new ApiError(500, "server_error");
  }
  return data;
}

async function claim(bucket: "ip" | "email", value: string | null): Promise<number> {
  const { data, error } = await admin.rpc("claim_register_slot", {
    p_bucket: bucket,
    p_key_hash: await hmacHex(HASH_SECRET, throttleKey(bucket, value)),
  });
  if (error) {
    console.error("register_throttle_error", error.code ?? "unknown");
    throw new ApiError(500, "server_error");
  }
  return Number(data);
}

/** Procura um perfil pelo email, sem distinguir maiúsculas (e sem tratar % e _ como curingas). */
async function findProfileByEmail(email: string): Promise<{ id: string; role: Role } | null> {
  const escaped = email.replace(/[\\%_]/g, "\\$&");
  const { data, error } = await admin.from("profiles").select("id, role").ilike("email", escaped).limit(1);
  if (error) throw new Error("profile_lookup");
  const row = data?.[0];
  return row ? { id: row.id as string, role: row.role as Role } : null;
}

function accountWork(email: string, fullName: string, version: string): Promise<unknown> {
  return processAccount({ email, fullName, version }, {
    findProfileByEmail,
    async createAuthUser(e) {
      const { data, error } = await admin.auth.admin.createUser({ email: e, email_confirm: true });
      return error || !data.user ? null : data.user.id;
    },
    async deleteAuthUser(id) {
      const { error } = await admin.auth.admin.deleteUser(id);
      if (error) console.error("delete_user_error", error.code ?? "unknown");
    },
    async registerAccount(userId, e, name, v) {
      const { data, error } = await admin.rpc("register_client_account", {
        p_user_id: userId,
        p_email: e,
        p_full_name: name,
        p_notice_version: v,
      });
      if (error) throw new Error(error.message === "notice_outdated" ? "notice_outdated" : (error.code ?? "rpc"));
      return String(data);
    },
    async claimSendSlot(e) {
      try {
        await claimSendSlot(e);
        return true;
      } catch (err) {
        if (err instanceof ApiError && err.code === "too_soon") return false;
        throw err;
      }
    },
    async sendMagicLink(userId, e) {
      // Sem escritório nem mediador: o modelo do email mostra a versão genérica
      // ("O seu link de acesso"). Falha do envio fica só no registo.
      await deliverRequest({ userId, email: e, mode: "link", officeName: "", mediatorName: "" });
    },
    log: (event) => console.log("register_account", event),
  }).then((outcome) => console.log("register_outcome", outcome));
}

serveFn(async (req, body) => {
  const action = body.action ?? "register";

  if (action === "notice") {
    const notice = await currentNotice();
    if (!notice) throw new ApiError(503, "notice_unavailable");
    return {
      ok: true,
      notice: {
        version: notice.version,
        content: notice.content,
        is_draft: notice.is_draft,
        needs_legal_review: notice.needs_legal_review,
      },
    };
  }
  if (action !== "register") throw new ApiError(400, "invalid_input");

  const email = cleanEmail(body.email);
  const fullName = cleanName(body.full_name);
  const ip = clientIp(req.headers);

  try {
    return {
      ...(await handleRegister(
        { email, fullName, privacyVersion: body.privacy_version, token: body.turnstile_token, ip },
        {
          turnstile: turnstileConfig(),
          currentNoticeVersion: async () => (await currentNotice())?.version ?? null,
          verifyToken: (config, token, remoteIp) =>
            verifyTurnstileToken(config, token, remoteIp, fetch as never),
          claim,
          startAccountWork: () => runInBackground(accountWork(email, fullName, String(body.privacy_version))),
          log: (event) => console.log("register", event),
        },
      )),
    };
  } catch (e) {
    if (e instanceof RegisterError) throw new ApiError(e.status, e.code, e.extra);
    throw e;
  }
});
