// 006b: os tipos novos de notificação e para onde levam.
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/features/notifications/domain/notification_models.dart';
import 'package:promediacao/features/notifications/presentation/client_open.dart';

AppNotification _n(String kind, String objectType, String? id) =>
    AppNotification(
      id: 'n1',
      kind: kind,
      title: 'Título',
      isRead: false,
      createdAt: DateTime.utc(2026, 12, 6),
      objectType: objectType,
      objectId: id,
    );

void main() {
  group('cliente: pedido público', () {
    for (final kind in [
      AppNotification.kindOfferNew,
      AppNotification.kindPremiumConfirmed,
      AppNotification.kindRequestRefused,
    ]) {
      test('$kind abre o pedido público', () {
        final n = _n(kind, AppNotification.objectPublicRequest, 'pr7');
        expect(n.publicRequestId, 'pr7');
        expect(
          clientNotificationRoute(n),
          AppRoutes.clientPublicRequest('pr7'),
        );
      });
    }

    test('pedido normal continua a abrir o pedido', () {
      final n = _n(
        AppNotification.kindRequestCreated,
        AppNotification.objectRequest,
        'r1',
      );
      expect(n.publicRequestId, isNull);
      expect(clientNotificationRoute(n), AppRoutes.clientRequest('r1'));
    });

    test('sem objeto: não liga a nada', () {
      expect(
        clientNotificationRoute(
          _n(
            AppNotification.kindOfferNew,
            AppNotification.objectPublicRequest,
            null,
          ),
        ),
        isNull,
      );
    });
  });

  test('mediador: oferta escolhida liga ao pedido normal', () {
    final n = _n(
      AppNotification.kindOfferChosen,
      AppNotification.objectRequest,
      'r9',
    );
    expect(n.requestId, 'r9');
    expect(n.publicRequestId, isNull);
  });
}
