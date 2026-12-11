// 006c2: os tipos novos do sino e para onde levam, por perfil.
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/features/notifications/domain/notification_models.dart';

AppNotification _n(String kind, {String? objectType, String? objectId}) =>
    AppNotification(
      id: 'n-$kind',
      kind: kind,
      title: 'Título do servidor',
      objectType: objectType,
      objectId: objectId,
      isRead: false,
      createdAt: DateTime(2026, 12, 10, 15),
    );

void main() {
  test('mediador: lote, suspensão e reativação abrem a lista pública', () {
    for (final k in [
      AppNotification.kindPublicBatch,
      AppNotification.kindOfficeSuspended,
      AppNotification.kindOfficeReactivated,
    ]) {
      expect(_n(k).opensPublicList, isTrue, reason: k);
      expect(_n(k).isAdminLimit, isFalse, reason: k);
    }
    expect(_n(AppNotification.kindOfferNew).opensPublicList, isFalse);
  });

  test('admin: fusível e limite de consultas abrem os limites', () {
    for (final k in [
      AppNotification.kindGlobalLimit,
      AppNotification.kindReadLimit,
    ]) {
      expect(_n(k).isAdminLimit, isTrue, reason: k);
      expect(_n(k).opensPublicList, isFalse, reason: k);
    }
    expect(
      AppRoutes.adminPublicLimits,
      '/admin/pedidos-publicos?secao=limites',
    );
  });

  test('cliente e lembrete: seguem pelo pedido que já tinham', () {
    final c = _n(
      AppNotification.kindPublicEnded,
      objectType: AppNotification.objectPublicRequest,
      objectId: 'p1',
    );
    expect(c.publicRequestId, 'p1');
    expect(c.isAdminLimit, isFalse);
    expect(c.opensPublicList, isFalse);
    final r = _n(
      AppNotification.kindConfirmReminder,
      objectType: AppNotification.objectRequest,
      objectId: 'r1',
    );
    expect(r.requestId, 'r1');
  });
}
