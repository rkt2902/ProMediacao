import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/public_request_draft_store.dart';
import '../domain/public_request_models.dart';
import 'client_request_result.dart' show newIdempotencyKey;

/// O rascunho do pedido público de uma pessoa: o tipo escolhido, as
/// respostas de cada tipo (trocar de tipo não apaga as do outro) e a chave
/// de idempotência da publicação com a impressão digital das respostas a
/// que pertence.
@immutable
class PublicRequestDraft {
  const PublicRequestDraft({
    this.typeCode,
    this.typeName,
    this.answers = const {},
    this.publishKey,
    this.publishFingerprint,
  });

  static const empty = PublicRequestDraft();

  final String? typeCode;

  /// Nome do tipo (para a pré-visualização não ter de ler o catálogo).
  final String? typeName;

  /// Respostas por tipo.
  final Map<String, Map<String, String>> answers;
  final String? publishKey;
  final String? publishFingerprint;

  Map<String, String> answersFor(String? typeCode) =>
      typeCode == null ? const {} : answers[typeCode] ?? const {};

  /// As respostas do tipo escolhido.
  Map<String, String> get currentAnswers => answersFor(typeCode);

  PublicRequestDraft copyWith({
    String? typeCode,
    String? typeName,
    Map<String, Map<String, String>>? answers,
    String? publishKey,
    String? publishFingerprint,
    bool clearKey = false,
  }) => PublicRequestDraft(
    typeCode: typeCode ?? this.typeCode,
    typeName: typeName ?? this.typeName,
    answers: answers ?? this.answers,
    publishKey: clearKey ? null : publishKey ?? this.publishKey,
    publishFingerprint: clearKey
        ? null
        : publishFingerprint ?? this.publishFingerprint,
  );

  PublicRequestDraft withAnswers(String typeCode, Map<String, String> value) =>
      copyWith(
        answers: {
          ...answers,
          typeCode: Map.unmodifiable(value),
        },
      );

  Map<String, Object?> toJson() => {
    'v': 1,
    'type': typeCode,
    'type_name': typeName,
    'answers': answers,
    'key': publishKey,
    'fp': publishFingerprint,
  };

  /// Rascunho guardado; qualquer coisa estranha dá o rascunho vazio.
  static PublicRequestDraft fromJson(Object? v) {
    if (v is! Map || v['v'] != 1) return empty;
    final raw = v['answers'];
    final answers = <String, Map<String, String>>{};
    if (raw is Map) {
      for (final MapEntry(:key, :value) in raw.entries) {
        if (key is! String || value is! Map) continue;
        answers[key] = Map.unmodifiable({
          for (final e in value.entries)
            if (e.key is String && e.value is String)
              e.key as String: e.value as String,
        });
      }
    }
    String? s(Object? x) => x is String && x.isNotEmpty ? x : null;
    return PublicRequestDraft(
      typeCode: s(v['type']),
      typeName: s(v['type_name']),
      answers: answers,
      publishKey: s(v['key']),
      publishFingerprint: s(v['fp']),
    );
  }
}

/// Impressão digital de um conteúdo a publicar (tipo e respostas, sem
/// ordem): a mesma chave de idempotência enquanto não mudar.
String publicRequestFingerprint(String typeCode, Map<String, String> answers) {
  final keys = answers.keys.toList()..sort();
  return jsonEncode([
    typeCode,
    for (final k in keys) [k, answers[k]],
  ]);
}

/// O rascunho do pedido público da pessoa com sessão, partilhado pelo
/// formulário e pela pré-visualização (vive no `AppServices`). Em memória e
/// guardado no dispositivo ([PublicRequestDraftStore]) por pessoa; outra
/// pessoa nunca vê o rascunho de outra.
class PublicRequestDrafts {
  PublicRequestDrafts(
    this._store,
    this._userId, {
    String Function()? newKey,
  }) : _newKey = newKey ?? newIdempotencyKey;

  final PublicRequestDraftStore _store;
  final String? Function() _userId;
  final String Function() _newKey;

  String? _owner;
  PublicRequestDraft? _draft;
  Future<PublicRequestDraft>? _loading;

  /// O rascunho já em memória (vazio se ainda não foi lido ou se a sessão
  /// mudou).
  PublicRequestDraft get current {
    final uid = _userId();
    return uid != null && uid == _owner
        ? _draft ?? PublicRequestDraft.empty
        : PublicRequestDraft.empty;
  }

  /// Lê o rascunho guardado (uma vez por pessoa).
  Future<PublicRequestDraft> load() {
    final uid = _userId();
    if (uid == null) return Future.value(PublicRequestDraft.empty);
    if (uid == _owner && _draft != null) return Future.value(_draft!);
    if (uid == _owner && _loading != null) return _loading!;
    _owner = uid;
    _draft = null;
    return _loading = _read(uid);
  }

  Future<PublicRequestDraft> _read(String uid) async {
    PublicRequestDraft d;
    try {
      final raw = await _store.read(uid);
      d = raw == null
          ? PublicRequestDraft.empty
          : PublicRequestDraft.fromJson(jsonDecode(raw));
    } on Object {
      d = PublicRequestDraft.empty;
    }
    // Entretanto alguém escreveu (escolheu já uma resposta): ganha a memória.
    if (_owner == uid) {
      _draft ??= d;
      _loading = null;
      return _draft!;
    }
    return d;
  }

  /// Substitui o rascunho e guarda-o no dispositivo.
  void save(PublicRequestDraft draft) {
    final uid = _userId();
    if (uid == null) return;
    _owner = uid;
    _draft = draft;
    unawaited(_store.write(uid, jsonEncode(draft.toJson())));
  }

  /// A chave de idempotência para publicar [answers] de [typeCode]: a mesma
  /// enquanto o conteúdo não mudar (também depois de recarregar a página);
  /// uma nova quando muda.
  String keyFor(String typeCode, Map<String, String> answers) {
    final fp = publicRequestFingerprint(typeCode, answers);
    final d = current;
    if (d.publishKey != null && d.publishFingerprint == fp) {
      return d.publishKey!;
    }
    final key = _newKey();
    save(d.copyWith(publishKey: key, publishFingerprint: fp));
    return key;
  }

  /// Esquece a chave (o servidor recusou-a com outro conteúdo).
  void dropKey() => save(current.copyWith(clearKey: true));

  /// Depois de "Pedido publicado": as respostas desse tipo e a chave saem do
  /// rascunho (um pedido novo começa vazio).
  void clearPublished(String typeCode) {
    final d = current;
    final answers = {...d.answers}..remove(typeCode);
    save(
      PublicRequestDraft(
        typeCode: d.typeCode == typeCode ? null : d.typeCode,
        typeName: d.typeCode == typeCode ? null : d.typeName,
        answers: answers,
      ),
    );
  }

  /// Outra sessão: nada do rascunho anterior fica em memória (o guardado no
  /// dispositivo é por pessoa).
  void forget() {
    _owner = null;
    _draft = null;
    _loading = null;
  }
}
