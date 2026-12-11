import 'dart:async';

import 'package:promediacao/features/admin/domain/admin_models.dart';
import 'package:promediacao/features/admin/domain/admin_public_models.dart';
import 'package:promediacao/features/requests/domain/office_stats_models.dart';
import 'package:promediacao/features/admin/domain/admin_repository.dart';

/// Repositório de teste: sem rede, tudo controlável.
class FakeAdminRepository implements AdminRepository {
  FakeAdminRepository({List<OfficeSummary>? offices, this.counts})
    : offices = List.of(offices ?? sampleOffices);

  static const sampleOffices = [
    OfficeSummary(id: 'o1', name: 'Ribeira Seguros', mediatorCount: 3),
    OfficeSummary(
      id: 'o2',
      name: 'Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda.',
      mediatorCount: 1,
    ),
    OfficeSummary(id: 'o3', name: 'Mediação Norte Exemplo'),
  ];

  List<OfficeSummary> offices;
  AdminCounts? counts;

  /// Se definido, `loadCounts` espera por ele.
  Completer<void>? gate;
  AdminFailure? loadFailure;
  AdminFailure? createFailure;
  AdminFailure? inviteFailure;

  final List<String> created = [];
  final List<({String officeId, String email, String fullName})> invites = [];
  int loads = 0;

  @override
  Future<AdminCounts> loadCounts() async {
    loads++;
    if (gate != null) await gate!.future;
    if (loadFailure != null) throw loadFailure!;
    return counts ??
        AdminCounts(
          offices: offices.length,
          mediators: offices.fold(0, (a, o) => a + o.mediatorCount),
          clients: 12,
          requests: 6,
        );
  }

  @override
  Future<List<OfficeSummary>> loadOffices() async {
    if (gate != null) await gate!.future;
    if (loadFailure != null) throw loadFailure!;
    return List.of(offices);
  }

  @override
  Future<OfficeSummary> createOffice(String name) async {
    if (createFailure != null) throw createFailure!;
    created.add(name);
    final o = OfficeSummary(id: 'new-${created.length}', name: name);
    offices = [o, ...offices];
    return o;
  }

  @override
  Future<void> inviteMediator({
    required String officeId,
    required String email,
    required String fullName,
  }) async {
    if (inviteFailure != null) throw inviteFailure!;
    invites.add((officeId: officeId, email: email, fullName: fullName));
  }

  // ---- 006c: Pedidos públicos --------------------------------------------

  PublicOverview overview = const PublicOverview(
    registered: 52,
    published: 38,
    offers: 61,
    chosen: 14,
    confirmedWithin: 7,
    confirmedAbove: 4,
    noOffers: 5,
    cancelled: 6,
    officesAdhering: 4,
    officesEnabled: 3,
    officesSuspended: 1,
    officesFlagged: 1,
    publishLastHour: 3,
    registerLastHour: 9,
    lastTickAt: null,
  );
  List<PublicBreakdownRow> breakdown = const [];
  List<PublicOfficeRow> publicOfficeRows = const [];

  /// Falhas de cada método (só uma vez).
  final Map<String, AdminFailure> failNext = {};

  /// Se definido, `publicOverview` espera por ele ("a carregar").
  Completer<void>? marketGate;

  /// Se definido, `suspendOffice` e `reactivateOffice` esperam por ele.
  Completer<void>? actionGate;
  final calls = <String>[];
  final suspended = <String>[];
  final reactivated = <String>[];
  int overviewCalls = 0;

  Future<void> _call(String name) async {
    calls.add(name);
    await Future<void>.delayed(Duration.zero);
    final f = failNext.remove(name);
    if (f != null) throw f;
  }

  @override
  Future<PublicOverview> publicOverview(StatsPeriod period) async {
    overviewCalls++;
    await _call('publicOverview');
    if (marketGate != null) await marketGate!.future;
    return overview;
  }

  @override
  Future<List<PublicBreakdownRow>> publicBreakdown(StatsPeriod period) async {
    await _call('publicBreakdown');
    return breakdown;
  }

  @override
  Future<PublicOfficesPage> publicOffices(
    StatsPeriod period, {
    int limit = 25,
    int offset = 0,
    bool onlyReadLimited = false,
  }) async {
    await _call('publicOffices');
    final all = [
      for (final o in publicOfficeRows)
        if (!onlyReadLimited || o.readLimited > 0) o,
    ];
    final page = all.skip(offset).take(limit).toList();
    return PublicOfficesPage(items: page, totalCount: all.length);
  }

  @override
  Future<OfficeSuspensionResult> suspendOffice(String officeId) async {
    await _call('suspendOffice');
    if (actionGate != null) await actionGate!.future;
    suspended.add(officeId);
    final i = publicOfficeRows.indexWhere((o) => o.officeId == officeId);
    final pending = i < 0 ? 0 : publicOfficeRows[i].pendingOffers;
    final at = DateTime(2026, 12, 10, 15, 2);
    if (i >= 0) {
      publicOfficeRows = [
        for (final o in publicOfficeRows)
          if (o.officeId == officeId)
            o.withSuspension(suspended: true, at: at)
          else
            o,
      ];
    }
    return OfficeSuspensionResult(
      officeId: officeId,
      suspended: true,
      suspendedAt: at,
      pendingOffers: pending,
    );
  }

  @override
  Future<OfficeSuspensionResult> reactivateOffice(String officeId) async {
    await _call('reactivateOffice');
    if (actionGate != null) await actionGate!.future;
    reactivated.add(officeId);
    publicOfficeRows = [
      for (final o in publicOfficeRows)
        if (o.officeId == officeId)
          o.withSuspension(suspended: false, at: DateTime(2026, 12, 10, 15, 6))
        else
          o,
    ];
    return OfficeSuspensionResult(
      officeId: officeId,
      suspended: false,
      pendingOffers: 0,
    );
  }
}
