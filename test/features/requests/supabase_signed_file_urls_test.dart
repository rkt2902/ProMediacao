import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/requests/data/supabase_signed_file_urls.dart';
import 'package:promediacao/features/requests/domain/file_storage.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final asked = DateTime.utc(2026, 11, 30, 10);

  group('resposta da função sign-file-url', () {
    test('200: URL e validade contada a partir do pedido', () {
      final s = SupabaseSignedFileUrls.parse({
        'ok': true,
        'signed_url': 'https://x.supabase.co/storage/v1/object/sign/a?token=t',
        'expires_in': 60,
        'expires_at': '2026-11-30T10:05:00.000Z',
      }, asked);
      expect(s.url.host, 'x.supabase.co');
      expect(s.expiresAt, asked.add(signedUrlLifetime));
      expect(s.isExpired(asked.add(const Duration(seconds: 59))), isFalse);
      expect(s.isExpired(asked.add(const Duration(seconds: 60))), isTrue);
    });

    test('nunca passa os 60 s, mesmo que o servidor diga mais', () {
      final s = SupabaseSignedFileUrls.parse({
        'ok': true,
        'signed_url': 'https://x.test/a',
        'expires_in': 3600,
      }, asked);
      expect(s.expiresAt, asked.add(signedUrlLifetime));
    });

    test('resposta sem URL é erro genérico', () {
      for (final bad in [
        null,
        'x',
        {'ok': true},
        {'ok': false},
      ]) {
        expect(
          () => SupabaseSignedFileUrls.parse(bad, asked),
          throwsA(
            isA<ResponseFailure>().having(
              (f) => f.kind,
              'kind',
              ResponseFailureKind.unknown,
            ),
          ),
        );
      }
    });
  });

  group('erros da função', () {
    ResponseFailureKind kind(Object e) =>
        SupabaseSignedFileUrls.mapError(e).kind;

    test('404 not_found: já não está disponível', () {
      expect(
        kind(
          const FunctionException(
            status: 404,
            details: {
              'error': {'code': 'not_found'},
            },
          ),
        ),
        ResponseFailureKind.fileNotFound,
      );
    });

    test('401, 403, 400 e 500: genérico', () {
      for (final s in [401, 403, 400, 500]) {
        expect(kind(FunctionException(status: s)), ResponseFailureKind.unknown);
      }
    });

    test('sem rede', () {
      expect(kind(Exception('socket')), ResponseFailureKind.network);
    });
  });
}
