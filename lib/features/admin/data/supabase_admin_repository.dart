import 'package:supabase_flutter/supabase_flutter.dart';

import '../../requests/domain/office_stats_models.dart' show StatsPeriod;
import '../domain/admin_models.dart';
import '../domain/admin_public_models.dart';
import '../domain/admin_repository.dart';

/// Implementação sobre o Supabase. Só lê o que a RLS dá ao admin:
/// `admin_counts()`, `offices` (id, nome) e `office_members.office_id`
/// (só ids, para contar). Nunca toca em `profiles`.
class SupabaseAdminRepository implements AdminRepository {
  SupabaseAdminRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<AdminCounts> loadCounts() async {
    try {
      final rows = await _client.rpc('admin_counts');
      if (rows is! List || rows.isEmpty) {
        throw const AdminFailure(AdminFailureKind.forbidden);
      }
      final row = rows.first as Map;
      return AdminCounts(
        offices: _int(row['offices']),
        mediators: _int(row['mediators']),
        clients: _int(row['clients']),
        requests: _int(row['requests']),
      );
    } on Object catch (e) {
      throw _map(e);
    }
  }

  @override
  Future<List<OfficeSummary>> loadOffices() async {
    try {
      final offices = await _client
          .from('offices')
          .select('id, name')
          .order('created_at', ascending: false);
      final members = await _client.from('office_members').select('office_id');
      final perOffice = <String, int>{};
      for (final m in members) {
        final id = m['office_id'] as String;
        perOffice[id] = (perOffice[id] ?? 0) + 1;
      }
      return [
        for (final o in offices)
          OfficeSummary(
            id: o['id'] as String,
            name: o['name'] as String,
            mediatorCount: perOffice[o['id']] ?? 0,
          ),
      ];
    } on Object catch (e) {
      throw _map(e);
    }
  }

  @override
  Future<OfficeSummary> createOffice(String name) async {
    try {
      final row = await _client
          .from('offices')
          .insert({'name': name})
          .select('id, name')
          .single();
      return OfficeSummary(
        id: row['id'] as String,
        name: row['name'] as String,
      );
    } on Object catch (e) {
      throw _map(e);
    }
  }

  @override
  Future<void> inviteMediator({
    required String officeId,
    required String email,
    required String fullName,
  }) async {
    try {
      // O cliente do Supabase envia a sessão do admin (JWT) no pedido.
      await _client.functions.invoke(
        'invite-mediator',
        body: {'email': email, 'office_id': officeId, 'full_name': fullName},
      );
    } on Object catch (e) {
      throw _map(e);
    }
  }

  // ---- 006c: Pedidos públicos -------------------------------------------

  @override
  Future<PublicOverview> publicOverview(StatsPeriod period) async {
    try {
      final rows = await _client.rpc(
        'admin_public_request_overview',
        params: {'p_period': period.code},
      );
      // Quem não é admin recebe 0 linhas.
      if (rows is! List || rows.isEmpty) {
        throw const AdminFailure(AdminFailureKind.forbidden);
      }
      return PublicOverview.fromRow(
        Map<String, dynamic>.from(rows.first as Map),
      );
    } on Object catch (e) {
      throw _map(e);
    }
  }

  @override
  Future<List<PublicBreakdownRow>> publicBreakdown(StatsPeriod period) async {
    try {
      final rows = await _client.rpc(
        'admin_public_request_breakdown',
        params: {'p_period': period.code},
      );
      return [
        if (rows is List)
          for (final r in rows)
            if (r is Map)
              PublicBreakdownRow.fromRow(Map<String, dynamic>.from(r)),
      ];
    } on Object catch (e) {
      throw _map(e);
    }
  }

  @override
  Future<PublicOfficesPage> publicOffices(
    StatsPeriod period, {
    int limit = 25,
    int offset = 0,
    bool onlyReadLimited = false,
  }) async {
    try {
      final rows = await _client.rpc(
        'admin_public_request_offices',
        params: {
          'p_period': period.code,
          'p_limit': limit,
          'p_offset': offset,
          'p_only_read_limited': onlyReadLimited,
        },
      );
      final items = [
        if (rows is List)
          for (final r in rows)
            if (r is Map) PublicOfficeRow.fromRow(Map<String, dynamic>.from(r)),
      ];
      return PublicOfficesPage(
        items: items,
        totalCount: items.isEmpty ? 0 : items.first.totalCount,
      );
    } on Object catch (e) {
      throw _map(e);
    }
  }

  @override
  Future<OfficeSuspensionResult> suspendOffice(String officeId) =>
      _suspension('admin_suspend_office_public_requests', officeId);

  @override
  Future<OfficeSuspensionResult> reactivateOffice(String officeId) =>
      _suspension('admin_reactivate_office_public_requests', officeId);

  Future<OfficeSuspensionResult> _suspension(String fn, String officeId) async {
    try {
      final rows = await _client.rpc(fn, params: {'p_office_id': officeId});
      if (rows is! List || rows.length != 1) {
        throw const AdminFailure(AdminFailureKind.unknown);
      }
      return OfficeSuspensionResult.fromRow(
        Map<String, dynamic>.from(rows.single as Map),
      );
    } on Object catch (e) {
      throw _map(e);
    }
  }

  static int _int(Object? v) => v is num ? v.toInt() : 0;

  AdminFailure _map(Object e) {
    if (e is AdminFailure) return e;
    if (e is FunctionException) {
      final details = e.details;
      final code = details is Map && details['error'] is Map
          ? (details['error'] as Map)['code']
          : null;
      return AdminFailure(switch (code) {
        'cannot_invite' => AdminFailureKind.cannotInvite,
        'send_failed' => AdminFailureKind.sendFailed,
        'forbidden' => AdminFailureKind.forbidden,
        _ => AdminFailureKind.unknown,
      });
    }
    if (e is PostgrestException) {
      if (e.message == 'office_not_found') {
        return const AdminFailure(AdminFailureKind.officeNotFound);
      }
      if (e.message == 'not_authorized') {
        return const AdminFailure(AdminFailureKind.forbidden);
      }
      return AdminFailure(switch (e.code) {
        '23505' => AdminFailureKind.duplicateName,
        '42501' => AdminFailureKind.forbidden,
        _ => AdminFailureKind.unknown,
      });
    }
    if (e is AuthException) return const AdminFailure(AdminFailureKind.unknown);
    // ClientException, SocketException, TimeoutException...: sem rede.
    return const AdminFailure(AdminFailureKind.network);
  }
}
