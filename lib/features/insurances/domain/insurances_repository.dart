import 'insurance_models.dart';

/// "Os meus seguros" (008): só RPCs `security definer`, identidade por
/// `auth.uid()` (contrato em `docs/features/008-meus-seguros/04-contract.md`).
/// Todas as falhas chegam como [InsuranceFailure].
abstract interface class InsurancesRepository {
  /// Tipos, seguradoras e limites do formulário. Não cliente:
  /// [InsuranceFailureKind.notAuthorized].
  Future<InsuranceOptions> options();

  /// Os seguros do cliente, já na ordem da lista (2.2). Máx. 30.
  Future<List<ClientInsurance>> list();

  /// Um seguro. Inexistente ou de outro cliente:
  /// [InsuranceFailureKind.notFound] (3.4, 4.5).
  Future<ClientInsurance> get(String id);

  /// Cria. [idempotencyKey] gerada uma vez ao abrir o formulário e reenviada
  /// igual em "Tentar de novo" e no toque duplo (1.4).
  Future<InsuranceSaveResult> create({
    required String idempotencyKey,
    required InsuranceInput input,
  });

  /// Substitui todos os campos editáveis (3.2).
  Future<InsuranceSaveResult> update(String id, InsuranceInput input);

  /// Apaga de vez o seguro e os seus avisos por ler (3.3).
  Future<InsuranceDeleteResult> delete(String id);

  /// "Já tenho este seguro" (6.2): os do mesmo tipo e seguradora.
  /// [insurer] nulo = qualquer seguradora do tipo.
  Future<List<ClientInsurance>> find({
    required String typeCode,
    String? insurer,
    String? insurerOther,
  });
}
