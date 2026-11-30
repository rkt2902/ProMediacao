// sign-file-url (feature 003, tarefa 1b, decisão D1 = B): URL assinada de 60 s para
// "Abrir" e "Descarregar" um ficheiro de um pedido (spec 6.3 e 6.4, decisão 5).
//
// Pedido : POST { file_id, download? } com o JWT do utilizador (Authorization: Bearer ...).
//          file_id  = `files[].file_id` de get_request_responses (id em client_files).
//          download = true para "Descarregar" (o navegador grava com o nome original);
//                     omitido/false para "Abrir".
// Sucesso: 200 { ok: true, signed_url, expires_in: 60, expires_at }
// Erros  : { error: { code } } (lista no README desta pasta).
//
// Garantias
//  * Os 60 s são fixos no servidor; o corpo não escolhe a duração.
//  * Autorização com a SESSÃO de quem chama: a RPC public.file_for_signed_url corre
//    com o JWT (auth.uid(), RLS de client_files) e só devolve o caminho se for o
//    cliente titular, ou um mediador do escritório destinatário com concessão ATIVA
//    e o ficheiro enviado (etapa >= 2, não removido). Retirada = 404 na chamada
//    seguinte. Admin = 403. A service role só assina DEPOIS disso.
//  * O mediador já não lê objetos diretamente (migração 003b): esta função é o
//    único caminho para uma URL. O cliente pode continuar a usar createSignedUrl
//    nos seus objetos, mas deve usar esta função também (um só caminho na app).
//  * Nunca devolve storage_path: o caminho só aparece dentro da URL assinada do
//    próprio ficheiro autorizado. Sem acesso e inexistente dão a mesma resposta.
//  * Registos só com códigos, nunca caminhos, nomes ou ids.
import { admin, asUser, requireCaller } from "../_shared/clients.ts";
import { ApiError, cleanUuid, serveFn } from "../_shared/http.ts";

const BUCKET = "request-files";
const SIGNED_URL_SECONDS = 60; // decisão 5 da spec; não configurável pelo cliente

interface FileRow {
  storage_path: string;
  original_name: string | null;
  mime_type: string | null;
}

serveFn(async (req, body) => {
  const caller = await requireCaller(req); // 401 sem sessão ou com a chave anon
  if (caller.role !== "cliente" && caller.role !== "mediador") throw new ApiError(403, "forbidden");

  const fileId = cleanUuid(body.file_id);
  if (body.download !== undefined && typeof body.download !== "boolean") {
    throw new ApiError(400, "invalid_input");
  }
  const download = body.download === true;

  // 1. Pode ver? Decidido pela base de dados com a sessão do chamador.
  const { data, error } = await asUser(caller.jwt).rpc("file_for_signed_url", { p_file_id: fileId });
  if (error) {
    console.error("authorize_error", error.code ?? "unknown");
    throw new ApiError(500, "server_error");
  }
  const rows = (data ?? []) as FileRow[];
  if (rows.length !== 1 || !rows[0].storage_path) throw new ApiError(404, "not_found");
  const file = rows[0];

  // 2. Assinar com service role, sempre 60 s.
  const options = download ? { download: file.original_name || true } : undefined;
  const { data: signed, error: signError } = await admin.storage
    .from(BUCKET)
    .createSignedUrl(file.storage_path, SIGNED_URL_SECONDS, options);
  if (signError || !signed?.signedUrl) {
    // Objeto já não existe no Storage (ou falha do Storage): para a app é "indisponível".
    console.error("sign_error", signError?.name ?? "unknown");
    throw new ApiError(404, "not_found");
  }

  const now = Date.now();
  return {
    ok: true,
    signed_url: signed.signedUrl,
    expires_in: SIGNED_URL_SECONDS,
    expires_at: new Date(now + SIGNED_URL_SECONDS * 1000).toISOString(),
  };
});
