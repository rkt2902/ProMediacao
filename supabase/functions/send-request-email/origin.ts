// Regra da 005 (tarefa 1c): este email ("o escritório pediu-lhe...") só faz sentido
// para pedidos criados pelo mediador. Um lote com qualquer pedido de outra origem
// (hoje 'cliente', o "lote por escritório" da 005a) é recusado. Módulo puro, testado
// em supabase/tests/002_request_email_check.mjs.
export function hasNonMediatorOrigin(rows: ReadonlyArray<{ origin: string | null }>): boolean {
  return rows.some((r) => r.origin !== "mediador");
}
