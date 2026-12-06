// Emails do apagamento da conta (feature 007a): pedido aceite (com o link para
// cancelar), apagamento concluído e apagamento cancelado.
// Fonte de verdade da copy: docs/features/007-apagar-conta/03-design.md, secção
// "6. Emails" (e as frases do ecrã 3 e 4 que os emails repetem).
//
// Módulo puro (sem APIs do Deno nem rede): corre em Deno e em Node, para testar
// (supabase/tests/007a_deletion_check.mjs). Esqueleto igual ao email do pedido
// (_shared/request_email.ts): papel, folha de 560, título em serifa 26, botão
// cheio a tinta, cabeçalhos de grupo com régua, colofão com "Enviado para".
// Sem dados pessoais além do próprio endereço do destinatário: nada de nomes de
// escritórios, pedidos ou ficheiros.
import { escapeHtml, formatSentAt } from "../_shared/request_email.ts";

export interface RenderedEmail {
  subject: string;
  preheader: string;
  html: string;
  text: string;
}

/** Dias até os dados saírem das cópias de segurança (decisão 6 do design; a confirmar pelo lead). */
export const BACKUP_DAYS = 7;

const MONTHS = ["jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov", "dez"];

/** "13 dez 2026", data de Lisboa. */
export function formatDate(date: Date): string {
  const parts = new Intl.DateTimeFormat("en-GB", {
    timeZone: "Europe/Lisbon",
    year: "numeric",
    month: "numeric",
    day: "numeric",
  }).formatToParts(date);
  const get = (t: string) => parts.find((p) => p.type === t)?.value ?? "";
  return `${Number(get("day"))} ${MONTHS[Number(get("month")) - 1]} ${get("year")}`;
}

/** "13 dez 2026, 10:14", hora de Lisboa. */
export const formatDateTime = formatSentAt;

const RETAINED = "Fica conservado, sem o seu nome, o registo das autorizações e das ações, durante 5 anos.";
const OFFICES_SENTENCE =
  "Os escritórios não voltam a ter acesso: se quiser partilhar de novo, aceite o próximo pedido de cada um.";

// ---- esqueleto comum ---------------------------------------------------------

type Block =
  | { kind: "p"; text: string; muted?: boolean }
  | { kind: "button"; label: string; url: string }
  | { kind: "url"; url: string }
  | { kind: "group"; label: string; lines: string[] };

interface Layout {
  subject: string;
  preheader: string;
  title: string;
  blocks: Block[];
  recipientEmail: string;
  sentAt: Date;
}

const sans = "font-family:'Atkinson Hyperlegible Next', 'Segoe UI', Helvetica, Arial, sans-serif;";
const serif = "font-family:'Source Serif 4', Georgia, 'Times New Roman', serif;";
const mono = "font-family:'Atkinson Hyperlegible Mono', Consolas, 'Courier New', monospace;";
const TAGLINE = "O dossiê dos seus seguros, partilhado só com quem autorizar.";

/** Uma linha, sem caracteres de controlo (evita injeção de cabeçalhos no assunto). */
function oneLine(value: string): string {
  // deno-lint-ignore no-control-regex
  return value.replace(/[\u0000-\u001f\u007f]+/g, " ").replace(/\s+/g, " ").trim();
}

function render(layout: Layout): RenderedEmail {
  const e = escapeHtml;
  const subject = oneLine(layout.subject);
  const sentLine = `Enviado para ${layout.recipientEmail} a ${formatDateTime(layout.sentAt)}`;

  const textParts: string[] = [layout.title, ""];
  const htmlParts: string[] = [];
  for (const b of layout.blocks) {
    if (b.kind === "p") {
      textParts.push(b.text, "");
      const color = b.muted ? "#454A55" : "#1B1E24";
      const size = b.muted ? "font-size:15px;line-height:22px;" : "font-size:17px;line-height:26px;";
      htmlParts.push(`<p style="margin:0 0 16px 0;${sans}${size}color:${color};">${e(b.text)}</p>`);
    } else if (b.kind === "button") {
      textParts.push(`${b.label}: ${b.url}`, "");
      htmlParts.push(`<table role="presentation" cellpadding="0" cellspacing="0" border="0" width="100%" style="margin:8px 0 16px 0;">
<tr><td align="center" bgcolor="#1B1E24" style="background-color:#1B1E24;border-radius:6px;">
<a href="${e(b.url)}" style="display:block;padding:16px 24px;${sans}font-size:17px;line-height:24px;font-weight:bold;color:#F6F3EC;text-decoration:none;">${e(b.label)}</a>
</td></tr></table>`);
    } else if (b.kind === "url") {
      textParts.push(b.url, "");
      htmlParts.push(
        `<p style="margin:0 0 24px 0;${mono}font-size:13px;line-height:18px;color:#454A55;word-break:break-all;"><a href="${e(b.url)}" style="color:#454A55;text-decoration:underline;">${e(b.url)}</a></p>`,
      );
    } else {
      textParts.push(`${b.label}:`, ...b.lines.map((l) => `- ${l}`), "");
      htmlParts.push(`<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="margin:8px 0 16px 0;">
<tr><td style="padding:0 0 8px 0;border-bottom:1px solid #D8D1C1;${sans}font-size:14px;line-height:20px;font-weight:bold;color:#454A55;">${e(b.label)}</td></tr>
${b.lines.map((l) => `<tr><td style="padding:8px 0 0 0;${sans}font-size:17px;line-height:26px;color:#1B1E24;">${e(l)}</td></tr>`).join("\n")}
</table>`);
    }
  }
  textParts.push("--", "ProDossier", TAGLINE, sentLine);

  const html = `<!doctype html>
<html lang="pt-PT">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light">
<meta name="supported-color-schemes" content="light">
<title>${e(subject)}</title>
</head>
<body style="margin:0;padding:0;background-color:#F6F3EC;color:#1B1E24;${sans}font-size:17px;line-height:26px;">
<div style="display:none;max-height:0;overflow:hidden;opacity:0;color:#F6F3EC;">${e(layout.preheader)}</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="#F6F3EC" style="background-color:#F6F3EC;">
<tr><td align="center" style="padding:24px 16px;">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;">
<tr><td bgcolor="#FDFCF9" style="background-color:#FDFCF9;border:1px solid #D8D1C1;border-radius:10px;padding:32px 24px;">
<h1 style="margin:0 0 16px 0;${serif}font-size:26px;line-height:32px;font-weight:bold;color:#1B1E24;">${e(layout.title)}</h1>
${htmlParts.join("\n")}
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="border-top:1px solid #D8D1C1;">
<tr><td style="padding-top:16px;">
<p style="margin:0;${serif}font-size:19px;line-height:24px;color:#1B1E24;"><span style="font-style:italic;font-weight:normal;color:#454A55;">Pro</span><span style="font-weight:bold;color:#1B1E24;">Dossier</span></p>
<p style="margin:4px 0 0 0;${sans}font-size:15px;line-height:22px;color:#454A55;">${e(TAGLINE)}</p>
<p style="margin:4px 0 0 0;${mono}font-size:13px;line-height:18px;color:#62666F;word-break:break-all;">${e(sentLine)}</p>
</td></tr></table>
</td></tr>
</table>
</td></tr>
</table>
</body>
</html>
`;
  return { subject, preheader: layout.preheader, html, text: textParts.join("\n") };
}

// ---- 1. Pedido aceite --------------------------------------------------------

export interface RequestedEmailInput {
  recipientEmail: string;
  requestedAt: Date;
  scheduledFor: Date;
  /** Escritórios que tinham acesso ativo e deixaram de ver. */
  officesWithdrawn: number;
  /** Link de uso único: {origem}/cancelar-apagamento#t={token}. */
  cancelUrl: string;
  sentAt: Date;
}

export function renderRequestedEmail(i: RequestedEmailInput): RenderedEmail {
  const day = formatDate(i.scheduledFor);
  const happened = [
    i.officesWithdrawn > 0
      ? (i.officesWithdrawn === 1
        ? "O escritório com acesso deixou de ver os seus dados."
        : `Os ${i.officesWithdrawn} escritórios com acesso deixaram de ver os seus dados.`)
      : "Nenhum escritório tinha acesso aos seus dados.",
    "As sessões noutros aparelhos terminaram.",
  ];
  return render({
    subject: `A sua conta no ProDossier vai ser apagada a ${day}`,
    preheader: `Pode desistir até ${day}.`,
    title: `A sua conta vai ser apagada a ${day}`,
    blocks: [
      { kind: "p", text: `Recebemos o seu pedido a ${formatDateTime(i.requestedAt)}. Até lá, pode desistir com este botão.` },
      { kind: "button", label: "Cancelar o apagamento", url: i.cancelUrl },
      {
        kind: "p",
        muted: true,
        text: `O botão funciona uma vez, até ${formatDateTime(i.scheduledFor)}. Se não abrir, copie este endereço:`,
      },
      { kind: "url", url: i.cancelUrl },
      { kind: "group", label: "O que já aconteceu", lines: happened },
      {
        kind: "group",
        label: `A ${day}`,
        lines: ["Os seus dados e documentos são apagados. Recebe um último email.", RETAINED],
      },
      {
        kind: "p",
        text:
          "Se não foi você a pedir, carregue em «Cancelar o apagamento» já: a conta volta ao normal e as outras sessões terminam.",
      },
    ],
    recipientEmail: i.recipientEmail,
    sentAt: i.sentAt,
  });
}

// ---- 2. Apagamento concluído -------------------------------------------------

export interface CompletedEmailInput {
  recipientEmail: string;
  requestedAt: Date;
  completedAt: Date;
  sentAt: Date;
}

export function renderCompletedEmail(i: CompletedEmailInput): RenderedEmail {
  const backupsUntil = new Date(i.completedAt.getTime() + BACKUP_DAYS * 24 * 3600 * 1000);
  return render({
    subject: "A sua conta no ProDossier foi apagada",
    preheader: "Este é o último email que recebe de nós.",
    title: "A sua conta foi apagada",
    blocks: [
      {
        kind: "p",
        text: `A ${formatDateTime(i.completedAt)} apagámos os seus dados e documentos do ProDossier, como pediu a ${
          formatDate(i.requestedAt)
        }.`,
      },
      {
        kind: "group",
        label: "O que ficou",
        lines: [
          "O registo das autorizações e das ações, sem nome nem email, durante 5 anos.",
          `Os seus dados saem das cópias de segurança até ${formatDate(backupsUntil)}.`,
        ],
      },
      { kind: "p", text: "Este é o último email que recebe de nós. O seu endereço não fica guardado." },
      { kind: "p", muted: true, text: "Se quiser voltar, pode criar uma conta nova com este email. Começa vazia." },
    ],
    recipientEmail: i.recipientEmail,
    sentAt: i.sentAt,
  });
}

// ---- 3. Apagamento cancelado -------------------------------------------------

export interface CancelledEmailInput {
  recipientEmail: string;
  cancelledAt: Date;
  sentAt: Date;
}

export function renderCancelledEmail(i: CancelledEmailInput): RenderedEmail {
  return render({
    subject: "Apagamento da sua conta cancelado",
    preheader: "Nada foi apagado.",
    title: "Apagamento cancelado",
    blocks: [
      { kind: "p", text: `A ${formatDateTime(i.cancelledAt)} cancelou o apagamento da sua conta. Nada foi apagado.` },
      { kind: "p", text: OFFICES_SENTENCE },
      { kind: "p", muted: true, text: "Se não foi você a cancelar, entre na conta e peça o apagamento outra vez." },
    ],
    recipientEmail: i.recipientEmail,
    sentAt: i.sentAt,
  });
}
