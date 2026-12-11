import '../../requests/domain/office_stats_models.dart' show StatsPeriod;
import 'admin_models.dart';
import 'admin_public_models.dart';

/// Contrato de dados do admin. A UI só fala com esta interface (os testes
/// usam um fake). Lança [AdminFailure].
abstract interface class AdminRepository {
  /// As 4 contagens (função `admin_counts`).
  Future<AdminCounts> loadCounts();

  /// Escritórios, o mais recente primeiro, com o nº de mediadores.
  Future<List<OfficeSummary>> loadOffices();

  /// Cria um escritório e devolve-o.
  Future<OfficeSummary> createOffice(String name);

  /// Convida um mediador para o escritório (função `invite-mediator`, com a
  /// sessão do admin). O email não é guardado nem devolvido.
  Future<void> inviteMediator({
    required String officeId,
    required String email,
    required String fullName,
  });

  // ---- 006c: Pedidos públicos ---------------------------------------------

  /// Mercado, limites, escritórios, fusível e tarefa
  /// (`admin_public_request_overview`). Sem linha: sem permissão.
  Future<PublicOverview> publicOverview(StatsPeriod period);

  /// Linhas por tipo e distrito (`admin_public_request_breakdown`).
  Future<List<PublicBreakdownRow>> publicBreakdown(StatsPeriod period);

  /// Escritórios aderentes (`admin_public_request_offices`), 25 a 25.
  Future<PublicOfficesPage> publicOffices(
    StatsPeriod period, {
    int limit = 25,
    int offset = 0,
    bool onlyReadLimited = false,
  });

  /// "Suspender" (`admin_suspend_office_public_requests`), idempotente.
  Future<OfficeSuspensionResult> suspendOffice(String officeId);

  /// "Reativar" (`admin_reactivate_office_public_requests`), idempotente.
  Future<OfficeSuspensionResult> reactivateOffice(String officeId);
}
