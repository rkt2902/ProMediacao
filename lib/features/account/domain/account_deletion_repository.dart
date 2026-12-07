import 'account_deletion_models.dart';

/// Apagamento da conta (007a). Todas as falhas chegam como
/// [AccountDeletionFailure].
abstract interface class AccountDeletionRepository {
  /// Contagens, sessão recente e data prevista da página "Apagar a conta".
  Future<DeletionPreview> preview();

  /// Pede o apagamento. [idempotencyKey] nova a cada toque em "Apagar a
  /// conta"; a mesma em "Tentar de novo" depois de um erro de rede.
  Future<DeletionRequestResult> request({
    required String idempotencyKey,
    required String confirmation,
    required String consequencesVersion,
  });

  /// O pedido em carência, ou nulo (conta normal).
  Future<AccountDeletion?> mine();

  /// "Cancelar o apagamento" na app.
  Future<DeletionCancelResult> cancel();

  /// "Confirmar por email": o link mágico que volta a "Apagar a conta".
  Future<ReauthReceipt> sendReauthLink();

  /// Página aberta pelo link do email (sem sessão).
  Future<LinkCancelResult> cancelByLink(String token);
}
