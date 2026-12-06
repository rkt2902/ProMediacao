// QA 007a, tarefa 1b: emails do apagamento, cancelar pelo link, reautenticação e
// a corrida da tarefa agendada (decisões puras da função account-deletion).
// Módulos testados: supabase/functions/account-deletion/logic.ts e emails.ts
// (sem Deno, sem rede, sem base de dados: dependências falsas abaixo).
// Correr: node --experimental-strip-types supabase/tests/007a_deletion_check.mjs
// (Node >= 22.6; sem rede, sem segredos). Termina com código 1 se algum caso falhar.
//
// O lado da base de dados (RPCs, tokens, transações, bloqueio) está na matriz
// supabase/tests/007a_isolation_matrix.sql.
import {
  DeletionError,
  appOrigin,
  cancelUrl,
  cronSecretOk,
  handleCancelByLink,
  handleReauth,
  processEmail,
  processErase,
  reauthRedirect,
  runWork,
  tokenShapeOk,
} from "../functions/account-deletion/logic.ts";
import {
  BACKUP_DAYS,
  formatDate,
  renderCancelledEmail,
  renderCompletedEmail,
  renderRequestedEmail,
} from "../functions/account-deletion/emails.ts";

const results = [];
function check(id, desc, ok, got = "") {
  results.push(`${ok ? "PASS" : "FAIL"} | ${id} | ${desc}${ok ? "" : ` | obtido: ${got}`}`);
}
const j = (v) => JSON.stringify(v);

const TOKEN = "AbCdEfGhIjKlMnOpQrStUvWxYz0123456789-_AbCd"; // 42
const TOKEN43 = TOKEN + "e";
const EMAIL = "cliente@example.invalid";
const NOW = new Date("2026-12-06T10:14:00Z");
const REQ = "2026-12-06T10:14:00Z";
const SCHED = "2026-12-13T10:14:00Z";

// ---- base de dados, mailer e Storage falsos ----------------------------------
function fakes(opts = {}) {
  const calls = [];
  const logs = [];
  const db = {
    work: opts.work ?? [],
    async pendingWork(limit) {
      calls.push(`work:${limit}`);
      const w = this.work;
      this.work = [];
      return w;
    },
    async claimEmail(id, kind) {
      calls.push(`claim:${id}:${kind}`);
      if (opts.noClaim) return null;
      return {
        email: EMAIL,
        token: kind === "pedido" ? TOKEN43 : null,
        requested_at: REQ,
        scheduled_for: SCHED,
        cancelled_at: kind === "cancelado" ? "2026-12-07T09:00:00Z" : null,
        offices_withdrawn: opts.offices ?? 2,
      };
    },
    async recordEmail(id, kind, result) {
      calls.push(`record:${id}:${kind}:${result}`);
    },
    async claimErase(id) {
      calls.push(`claimErase:${id}`);
      return opts.claimErase ?? [{ bucket_id: "request-files", object_names: ["u/a.pdf", "u/b.jpg"] }];
    },
    async recordFailure(id, code) {
      calls.push(`failure:${id}:${code}`);
    },
    async eraseAccount(id) {
      calls.push(`erase:${id}`);
      return opts.erase ?? {
        outcome: "completed",
        email: EMAIL,
        requested_at: REQ,
        completed_at: SCHED,
        code: null,
      };
    },
    async cancelByToken(token) {
      calls.push(`cancel:${token.length}`);
      return opts.cancel ??
        { outcome: "cancelled", deletion_id: "d1", email: EMAIL, cancelled_at: "2026-12-07T09:00:00Z" };
    },
  };
  const sent = [];
  const mailer = {
    configured: () => opts.mailConfigured ?? true,
    async send(mail) {
      sent.push(mail);
      if (opts.mailThrows) throw new Error("boom " + mail.to);
      return opts.mailResult ?? "sent";
    },
  };
  const removed = [];
  const store = {
    async remove(bucket, paths) {
      removed.push(`${bucket}:${paths.length}`);
      if (opts.storeThrows) throw new Error("x");
      return opts.storeOk ?? true;
    },
  };
  const deps = {
    db,
    mailer,
    store,
    origin: "origin" in opts ? opts.origin : "https://app.example.invalid",
    now: () => NOW,
    log: (e, d) => logs.push(`${e}:${d ?? ""}`),
    deadline: Date.now() + 60_000,
  };
  return { deps, calls, sent, removed, logs };
}

// ---- 1. formas, ligações e segredo ------------------------------------------
check("L01", "token: só 43 caracteres base64url",
  tokenShapeOk(TOKEN43) && !tokenShapeOk(TOKEN) && !tokenShapeOk(TOKEN43 + "a") && !tokenShapeOk(TOKEN + "=")
    && !tokenShapeOk(TOKEN + "+") && !tokenShapeOk(null) && !tokenShapeOk(123), "");
const secret = "s".repeat(40);
check("L02", "segredo da tarefa: igual passa; diferente, vazio, curto ou em falta recusa",
  cronSecretOk(secret, secret) && !cronSecretOk(secret + "x", secret) && !cronSecretOk("", secret)
    && !cronSecretOk(null, secret) && !cronSecretOk("short", "short") && !cronSecretOk(secret, undefined)
    && !cronSecretOk("t".repeat(40), secret), "");
check("L03", "origem da app: APP_URL, senão a de AUTH_REDIRECT_URL; inválida = null",
  appOrigin("https://app.x.pt/qualquer", undefined) === "https://app.x.pt"
    && appOrigin(undefined, "https://y.pt/auth/callback") === "https://y.pt"
    && appOrigin("javascript:alert(1)", undefined) === null && appOrigin("", "") === null,
  j([appOrigin("https://app.x.pt/qualquer"), appOrigin(undefined, "https://y.pt/auth/callback")]));
check("L04", "link de cancelar com o token no fragmento; regresso da reautenticação",
  cancelUrl("https://a.pt", TOKEN43) === `https://a.pt/cancelar-apagamento#t=${TOKEN43}`
    && reauthRedirect("https://a.pt") === "https://a.pt/cliente/conta/apagar", cancelUrl("https://a.pt", TOKEN43));

// ---- 2. emails ---------------------------------------------------------------
const e1 = renderRequestedEmail({
  recipientEmail: EMAIL,
  requestedAt: new Date(REQ),
  scheduledFor: new Date(SCHED),
  officesWithdrawn: 2,
  cancelUrl: cancelUrl("https://a.pt", TOKEN43),
  sentAt: NOW,
});
check("M01", "pedido: assunto, pré-cabeçalho e título com a data (Lisboa)",
  e1.subject === "A sua conta no ProDossier vai ser apagada a 13 dez 2026" && e1.preheader === "Pode desistir até 13 dez 2026."
    && e1.text.startsWith("A sua conta vai ser apagada a 13 dez 2026\n"), j([e1.subject, e1.preheader]));
check("M02", "pedido: botão, uso único até à data e hora, endereço, o que aconteceu, o que falta, fecho",
  e1.text.includes("Recebemos o seu pedido a 6 dez 2026, 10:14. Até lá, pode desistir com este botão.")
    && e1.text.includes(`Cancelar o apagamento: https://a.pt/cancelar-apagamento#t=${TOKEN43}`)
    && e1.text.includes("O botão funciona uma vez, até 13 dez 2026, 10:14. Se não abrir, copie este endereço:")
    && e1.text.includes("- Os 2 escritórios com acesso deixaram de ver os seus dados.")
    && e1.text.includes("- As sessões noutros aparelhos terminaram.")
    && e1.text.includes("A 13 dez 2026:\n- Os seus dados e documentos são apagados. Recebe um último email.")
    && e1.text.includes("Fica conservado, sem o seu nome, o registo das autorizações e das ações, durante 5 anos.")
    && e1.text.includes("Se não foi você a pedir, carregue em «Cancelar o apagamento» já")
    && e1.text.endsWith(`Enviado para ${EMAIL} a 6 dez 2026, 10:14`)
    && e1.html.includes(`href="https://a.pt/cancelar-apagamento#t=${TOKEN43}"`) && e1.html.includes('lang="pt-PT"'),
  e1.text);
const e1b = renderRequestedEmail({ recipientEmail: EMAIL, requestedAt: new Date(REQ), scheduledFor: new Date(SCHED),
  officesWithdrawn: 0, cancelUrl: "https://a.pt/x", sentAt: NOW });
const e1c = renderRequestedEmail({ recipientEmail: EMAIL, requestedAt: new Date(REQ), scheduledFor: new Date(SCHED),
  officesWithdrawn: 1, cancelUrl: "https://a.pt/x", sentAt: NOW });
check("M03", "pedido: 0 e 1 escritório",
  e1b.text.includes("Nenhum escritório tinha acesso aos seus dados.")
    && e1c.text.includes("O escritório com acesso deixou de ver os seus dados."), "");
const e2 = renderCompletedEmail({ recipientEmail: EMAIL, requestedAt: new Date(REQ), completedAt: new Date(SCHED), sentAt: new Date(SCHED) });
check("M04", "concluído: sem botão, hora do apagamento, data do pedido, cópias de segurança (+7), último email",
  e2.subject === "A sua conta no ProDossier foi apagada" && !e2.html.includes("<a href")
    && e2.text.includes("A 13 dez 2026, 10:14 apagámos os seus dados e documentos do ProDossier, como pediu a 6 dez 2026.")
    && e2.text.includes(`Os seus dados saem das cópias de segurança até 20 dez 2026.`) && BACKUP_DAYS === 7
    && e2.text.includes("Este é o último email que recebe de nós. O seu endereço não fica guardado.")
    && e2.text.includes("Se quiser voltar, pode criar uma conta nova com este email. Começa vazia."), e2.text);
const e3 = renderCancelledEmail({ recipientEmail: EMAIL, cancelledAt: new Date("2026-12-07T09:00:00Z"), sentAt: NOW });
check("M05", "cancelado: assunto, hora, nada apagado, frase dos escritórios, se não foi você",
  e3.subject === "Apagamento da sua conta cancelado" && e3.text.startsWith("Apagamento cancelado\n")
    && e3.text.includes("A 7 dez 2026, 09:00 cancelou o apagamento da sua conta. Nada foi apagado.")
    && e3.text.includes("Os escritórios não voltam a ter acesso")
    && e3.text.includes("Se não foi você a cancelar, entre na conta e peça o apagamento outra vez."), e3.text);
check("M06", "hora de Lisboa no verão (UTC+1) e endereço escapado no HTML",
  formatDate(new Date("2026-07-31T23:30:00Z")) === "1 ago 2026"
    && renderCancelledEmail({ recipientEmail: "a<b>@x.pt", cancelledAt: NOW, sentAt: NOW }).html.includes("a&lt;b&gt;@x.pt"),
  formatDate(new Date("2026-07-31T23:30:00Z")));

// ---- 3. fila de emails --------------------------------------------------------
{
  const f = fakes();
  const r = await processEmail(f.deps, "d1", "pedido");
  check("F01", "email do pedido enviado e registado; o link leva o token novo",
    r === "sent" && f.calls.join(",") === "claim:d1:pedido,record:d1:pedido:sent" && f.sent.length === 1
      && f.sent[0].to === EMAIL && f.sent[0].text.includes(`#t=${TOKEN43}`), j(f.calls));
}
{
  const f = fakes({ mailConfigured: false });
  const r = await processEmail(f.deps, "d1", "pedido");
  check("F02", "sem fornecedor: nada enviado, registado como not_configured (a base de dados põe 'falhou')",
    r === "not_configured" && f.sent.length === 0 && f.calls.at(-1) === "record:d1:pedido:not_configured", j(f.calls));
}
{
  const f = fakes({ origin: null });
  const r = await processEmail(f.deps, "d1", "pedido");
  check("F03", "sem o endereço da app: não envia um email sem link", r === "not_configured" && f.sent.length === 0, r);
}
{
  const f = fakes({ mailResult: "failed" });
  const r = await processEmail(f.deps, "d1", "cancelado");
  const g = fakes({ mailThrows: true });
  const r2 = await processEmail(g.deps, "d1", "cancelado");
  check("F04", "fornecedor falha ou lança: 'failed' registado; o registo não leva o email",
    r === "failed" && f.calls.at(-1) === "record:d1:cancelado:failed" && r2 === "failed"
      && !g.logs.join(" ").includes("@"), j([f.calls, g.logs]));
}
{
  const f = fakes({ noClaim: true });
  const r = await processEmail(f.deps, "d1", "pedido");
  check("F05", "nada reservado (outra corrida, já enviado): não envia nem regista", r === null && f.calls.length === 1, j(f.calls));
}

// ---- 4. apagamento ------------------------------------------------------------
{
  const f = fakes();
  const r = await processErase(f.deps, "d1");
  check("E01", "Storage pela API primeiro, depois a transação, depois o último email",
    r === "completed" && f.removed.join(",") === "request-files:2"
      && f.calls.join(",") === "claimErase:d1,erase:d1,record:d1:concluido:sent"
      && f.sent[0].subject === "A sua conta no ProDossier foi apagada", j(f.calls));
}
{
  const many = Array.from({ length: 2500 }, (_, i) => `u/${i}.pdf`);
  const f = fakes({ claimErase: [{ bucket_id: "request-files", object_names: many }, { bucket_id: null, object_names: [] }] });
  await processErase(f.deps, "d1");
  check("E02", "remoção em blocos de 1000; reserva sem objetos não chama o Storage",
    f.removed.join(",") === "request-files:1000,request-files:1000,request-files:500", f.removed.join(","));
}
{
  const f = fakes({ storeOk: false });
  const r = await processErase(f.deps, "d1");
  const g = fakes({ storeThrows: true });
  const r2 = await processErase(g.deps, "d1");
  check("E03", "Storage falha: falha registada, a base de dados não é apagada (repete na próxima)",
    r === "failed" && r2 === "failed" && !f.calls.some((c) => c.startsWith("erase:"))
      && f.calls.at(-1) === "failure:d1:storage_remove_failed", j(f.calls));
}
{
  const f = fakes({ claimErase: [] });
  const r = await processErase(f.deps, "d1");
  check("E04", "nada reservado (não vencido, outra corrida, cancelado): não toca em nada",
    r === "skipped" && f.calls.join(",") === "claimErase:d1" && f.removed.length === 0, j(f.calls));
}
{
  const f = fakes({ erase: { outcome: "failed", email: null, requested_at: REQ, completed_at: null, code: "storage_not_empty" } });
  const r = await processErase(f.deps, "d1");
  const g = fakes({ mailConfigured: false });
  await processErase(g.deps, "d1");
  check("E05", "erase_account falha: sem email; concluído sem fornecedor: regista not_configured",
    r === "failed" && f.sent.length === 0 && f.logs.includes("erase:storage_not_empty")
      && g.calls.at(-1) === "record:d1:concluido:not_configured", j([f.logs, g.calls]));
}

// ---- 5. corrida da tarefa agendada ------------------------------------------
{
  const f = fakes({
    work: [
      { deletion_id: "d1", kind: "email_pedido" },
      { deletion_id: "d2", kind: "erase" },
      { deletion_id: "d3", kind: "email_cancelado" },
    ],
  });
  const s = await runWork(f.deps);
  check("R01", "corrida: emails e apagamentos, resumo só com contagens",
    j(s) === j({ erased: 1, erase_failed: 0, emails_sent: 2, emails_failed: 0, skipped: 0 })
      && f.calls.filter((c) => c.startsWith("work:")).length === 2, j([s, f.calls]));
}
{
  const f = fakes({ work: [{ deletion_id: "d1", kind: "erase" }, { deletion_id: "d2", kind: "email_pedido" }] });
  f.deps.db.claimErase = async () => {
    throw new Error("rede");
  };
  const s = await runWork(f.deps);
  check("R02", "um caso que lança não para os outros", s.erase_failed === 1 && s.emails_sent === 1, j(s));
}
{
  const f = fakes({ work: [{ deletion_id: "d1", kind: "email_pedido" }] });
  f.deps.deadline = Date.now() - 1;
  const s = await runWork(f.deps);
  check("R03", "prazo esgotado: não pega trabalho", f.calls.length === 0 && s.emails_sent === 0, j(f.calls));
}
{
  // A mesma linha devolvida de novo (ex.: email falhado que volta à fila) não é repetida na mesma corrida
  const f = fakes({ mailResult: "failed" });
  let n = 0;
  f.deps.db.pendingWork = async () => (n++ < 3 ? [{ deletion_id: "d1", kind: "email_pedido" }] : []);
  const s = await runWork(f.deps);
  check("R04", "na mesma corrida cada caso é tentado uma vez", s.emails_failed === 1 && f.sent.length === 1, j(s));
}

// ---- 6. cancelar pelo link ----------------------------------------------------
{
  const f = fakes();
  const bad = [await handleCancelByLink(f.deps, "curto"), await handleCancelByLink(f.deps, null),
    await handleCancelByLink(f.deps, TOKEN43 + "x")];
  check("C01", "token com forma errada: 'invalid' sem ir à base de dados",
    bad.every((b) => j(b) === j({ ok: true, outcome: "invalid" })) && f.calls.length === 0, j(bad));
}
{
  const f = fakes();
  const r = await handleCancelByLink(f.deps, TOKEN43);
  check("C02", "token certo: cancelado, email devolvido à página, email de cancelamento enviado logo",
    j(r) === j({ ok: true, outcome: "cancelled", email: EMAIL })
      && f.calls.join(",") === "cancel:43,claim:d1:cancelado,record:d1:cancelado:sent", j([r, f.calls]));
}
{
  const f = fakes({ cancel: { outcome: "invalid", deletion_id: null, email: null, cancelled_at: null } });
  const r = await handleCancelByLink(f.deps, TOKEN43);
  const g = fakes();
  g.deps.db.claimEmail = async () => {
    throw new Error("rede");
  };
  const r2 = await handleCancelByLink(g.deps, TOKEN43);
  check("C03", "token usado/caducado: 'invalid' (nunca diz porquê); email que falha não desfaz o cancelamento",
    j(r) === j({ ok: true, outcome: "invalid" }) && r2.outcome === "cancelled" && g.logs.includes("email_cancelado:deferred"),
    j([r, r2]));
}

// ---- 7. reautenticação ----------------------------------------------------------
function reauthDeps(opts = {}) {
  const calls = [];
  return {
    calls,
    deps: {
      origin: "origin" in opts ? opts.origin : "https://a.pt",
      now: () => NOW,
      log: () => {},
      async isPending() {
        calls.push("pending");
        return opts.pending ?? false;
      },
      async claimSlot() {
        calls.push("slot");
        if (opts.tooSoon) throw new DeletionError(429, "too_soon", { retry_after_seconds: 42 });
      },
      async setPurpose(_id, p) {
        calls.push(`purpose:${p}`);
        return opts.metaOk ?? true;
      },
      async sendMagicLink(email, redirect) {
        calls.push(`link:${redirect}`);
        return opts.linkOk ?? true;
      },
    },
  };
}
const client = { id: "u1", role: "cliente", email: EMAIL };
async function code(p) {
  try {
    await p;
    return "ok";
  } catch (e) {
    return e instanceof DeletionError ? `${e.status}:${e.code}` : "other";
  }
}
{
  const r = reauthDeps();
  const out = await handleReauth(r.deps, client);
  check("A01", "link mágico com regresso a Apagar a conta; propósito marcado e limpo logo a seguir; próximo envio em 60 s",
    out.ok && out.next_allowed_at === "2026-12-06T10:15:00.000Z"
      && r.calls.join(",") === "pending,slot,purpose:apagar,link:https://a.pt/cliente/conta/apagar,purpose:", j(r.calls));
}
{
  const a = await code(handleReauth(reauthDeps().deps, { id: "m", role: "mediador", email: EMAIL }));
  const b = await code(handleReauth(reauthDeps({ pending: true }).deps, client));
  const c = await code(handleReauth(reauthDeps({ tooSoon: true }).deps, client));
  const d = reauthDeps({ linkOk: false });
  const dd = await code(handleReauth(d.deps, client));
  const e = await code(handleReauth(reauthDeps({ origin: null }).deps, client));
  const f = await code(handleReauth(reauthDeps({ metaOk: false }).deps, client));
  check("A02", "mediador; já em apagamento; antes de 60 s; Auth falha (propósito limpo na mesma); sem endereço; metadados falham",
    [a, b, c, dd, e, f].join(" ") === "403:forbidden 409:already_pending 429:too_soon 502:send_failed 503:email_unavailable 502:send_failed"
      && d.calls.at(-1) === "purpose:", j([a, b, c, dd, e, f, d.calls]));
}

// ---- relatório ------------------------------------------------------------------
const fails = results.filter((r) => r.startsWith("FAIL")).length;
console.log(results.join("\n"));
console.log(`QA 007a (função): ${results.length - fails} PASS, ${fails} FAIL`);
process.exit(fails ? 1 : 0);
