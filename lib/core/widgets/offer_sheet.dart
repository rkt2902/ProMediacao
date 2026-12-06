import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../design/typography.dart';
import 'folder_tab.dart';
import 'tag_label.dart';

/// Estado visual de uma folha de oferta (006b, ecrã 9).
enum OfferSheetStatus {
  /// Escolhível (ou só à vista).
  normal,

  /// A escolha em vigor (também com o prémio confirmado): "Escolheu esta
  /// oferta a {data}" na cabeça.
  chosen,

  /// Carimbo inativo "Expirada", valores em `tintaMedia`, sem botão.
  expired,

  /// Carimbo inativo "Já não disponível": só a cabeça, sem valores nem
  /// motivo.
  unavailable,
}

/// Uma cobertura do tipo: incluída (`check`) ou "Sem {cobertura}"
/// (`remove_circle_outline`), para a ausência se ler e se alinhar.
class OfferSheetCoverage {
  const OfferSheetCoverage({required this.label, required this.included});

  final String label;
  final bool included;
}

/// O que a folha mostra, já formatado (a folha não conhece modelos de
/// dados: serve o cliente, o escritório e a pré-visualização ao vivo).
/// Texto nulo desenha "—".
class OfferSheetData {
  const OfferSheetData({
    required this.name,
    this.kicker = const [],
    this.place,
    this.edited,
    this.premium,
    this.premiumSub,
    this.insurer,
    this.coverages = const [],
    this.deductible,
    this.validUntil,
    this.note,
  });

  /// Nome do escritório (quebra, nunca corta).
  final String name;

  /// "Oferta 1 de 3", "Recebida a 4 dez 2026, 11:02" (`registo`).
  final List<String> kicker;

  /// "Porto · N.º ASF 407 285 113".
  final String? place;

  /// "Alterada a 4 dez 2026" (decisão 6).
  final String? edited;

  /// "410 a 520 €".
  final String? premium;

  /// "por ano · cerca de 34 a 43 € por mês".
  final String? premiumSub;
  final String? insurer;
  final List<OfferSheetCoverage> coverages;
  final String? deductible;

  /// "18 dez 2026".
  final String? validUntil;
  final String? note;
}

/// A folha da oferta (006b): `folha` sobre `papel`, régua `fino`, raio
/// `superficie`, sem sombra, como a `PublicSummarySheet`. São sempre 8
/// linhas pela mesma ordem (cabeça, prémio, seguradora, coberturas,
/// franquia, validade, nota, pé), para o [OfferSheetGroup] as alinhar entre
/// folhas. É o mesmo objeto para a cliente, para o escritório e para a
/// pré-visualização ao vivo.
///
/// - [compact]: só cabeça, prémio e seguradora (consentimento e pedido
///   normal).
/// - [chosenLine]: "Escolheu esta oferta a 5 dez 2026, 18:20" (com
///   [OfferSheetStatus.chosen]).
/// - [action]: o botão do pé; [statusNote] a frase quando não há botão
///   ("Válida até 12 dez 2026. Já não pode ser escolhida.").
class OfferSheet extends StatelessWidget {
  const OfferSheet({
    super.key,
    required this.data,
    this.status = OfferSheetStatus.normal,
    this.compact = false,
    this.chosenLine,
    this.action,
    this.statusNote,
    this.semanticsLabel,
    this.aligned = false,
  });

  /// As linhas fixas.
  static const int rowCount = 8;

  /// Dentro de um [OfferSheetGroup] alinhado: sem moldura própria.
  final bool aligned;

  final OfferSheetData data;
  final OfferSheetStatus status;
  final bool compact;
  final String? chosenLine;
  final Widget? action;
  final String? statusNote;

  /// "Oferta 1 de 3, Ribeira Seguros".
  final String? semanticsLabel;

  static double paddingFor(BuildContext context) =>
      AppBreakpoints.fromContext(context) == Breakpoint.compacto
      ? AppSpace.s16
      : AppSpace.s24;

  bool get _unavailable => status == OfferSheetStatus.unavailable;
  bool get _muted => status == OfferSheetStatus.expired;

  /// As 8 linhas. Uma linha que não existe neste estado é um
  /// `SizedBox.shrink()`; as outras trazem a sua régua por cima (menos a
  /// cabeça) e o seu espaço vertical.
  List<Widget> rows(BuildContext context) {
    final showValues = !_unavailable;
    final full = showValues && !compact;
    final color = _muted ? AppColors.tintaMedia : AppColors.tinta;
    return [
      _head(context),
      if (showValues)
        _Section(child: _premium(context, color))
      else
        const SizedBox.shrink(),
      if (showValues)
        _Section(
          child: _Field(
            label: 'Seguradora',
            child: Text(
              data.insurer ?? '—',
              style: AppType.corpo.copyWith(color: color),
            ),
          ),
        )
      else
        const SizedBox.shrink(),
      if (full) _Section(child: _coverages(color)) else const SizedBox.shrink(),
      if (full)
        _Section(
          child: _Field(
            label: 'Franquia',
            child: Text(
              data.deductible ?? '—',
              style: AppType.corpo.copyWith(color: color),
            ),
          ),
        )
      else
        const SizedBox.shrink(),
      if (full)
        _Section(
          child: _Field(
            label: 'Válida até',
            child: Text(
              data.validUntil ?? '—',
              style: AppType.corpo.copyWith(color: color),
            ),
          ),
        )
      else
        const SizedBox.shrink(),
      if (full) _Section(child: _note()) else const SizedBox.shrink(),
      _foot(),
    ];
  }

  Widget _head(BuildContext context) {
    final muted = AppType.registo.copyWith(color: AppColors.tintaMedia);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final k in data.kicker) Text(k, style: muted),
        if (data.kicker.isNotEmpty) const SizedBox(height: AppSpace.s8),
        Text(data.name, style: AppType.subtitulo),
        if (data.place != null) ...[
          const SizedBox(height: AppSpace.s4),
          Text(data.place!, style: muted),
        ],
        if (data.edited != null) ...[
          const SizedBox(height: AppSpace.s4),
          Text(data.edited!, style: muted),
        ],
        if (status == OfferSheetStatus.chosen && chosenLine != null) ...[
          const SizedBox(height: AppSpace.s12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: AppSpace.s4 / 2),
                child: ExcludeSemantics(
                  child: Icon(
                    Icons.check_circle_outline,
                    size: AppSize.iconePequeno,
                    color: AppColors.tinta,
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(child: Text(chosenLine!, style: AppType.corpoForte)),
            ],
          ),
        ],
        if (status == OfferSheetStatus.expired)
          const Padding(
            padding: EdgeInsets.only(top: AppSpace.s12),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: _InactiveStamp(label: 'Expirada', icon: Icons.schedule),
            ),
          ),
        if (_unavailable)
          const Padding(
            padding: EdgeInsets.only(top: AppSpace.s12),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: _InactiveStamp(
                label: 'Já não disponível',
                icon: Icons.block,
              ),
            ),
          ),
      ],
    );
  }

  Widget _premium(BuildContext context, Color color) {
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          data.premium ?? '—',
          style: AppType.subtitulo.copyWith(
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (data.premiumSub != null) Text(data.premiumSub!, style: muted),
        const SizedBox(height: AppSpace.s8),
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: TagLabel('Indicativo'),
        ),
        const SizedBox(height: AppSpace.s4),
        Text('Sujeito a confirmação com os dados completos.', style: muted),
      ],
    );
  }

  Widget _coverages(Color color) {
    return _Field(
      label: 'Coberturas',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (data.coverages.isEmpty)
            Text('—', style: AppType.corpo.copyWith(color: color)),
          for (final c in data.coverages)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.s4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.s4 / 2),
                    child: ExcludeSemantics(
                      child: Icon(
                        c.included ? Icons.check : Icons.remove_circle_outline,
                        size: AppSize.iconePequeno,
                        color: c.included ? color : AppColors.tintaMedia,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(
                    child: Text(
                      c.included ? c.label : 'Sem ${_lowerFirst(c.label)}',
                      style: AppType.corpo.copyWith(
                        color: c.included ? color : AppColors.tintaMedia,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _lowerFirst(String s) =>
      s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

  Widget _note() {
    final note = data.note;
    return _Field(
      label: 'Nota do escritório',
      child: note == null || note.isEmpty
          ? Text(
              'Sem nota.',
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            )
          : Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpace.s12),
              decoration: const BoxDecoration(
                color: AppColors.papel,
                border: Border(
                  left: BorderSide(
                    color: AppColors.cartolina,
                    width: AppStroke.etapa,
                  ),
                ),
              ),
              child: Text(
                note,
                style: AppType.corpo.copyWith(
                  color: _muted ? AppColors.tintaMedia : AppColors.tinta,
                ),
              ),
            ),
    );
  }

  Widget _foot() {
    if (compact && action == null && statusNote == null) {
      return const SizedBox.shrink();
    }
    if (action == null && statusNote == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (statusNote != null)
            Text(
              statusNote!,
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ?action,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = paddingFor(context);
    final parts = rows(context);
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: parts,
    );
    return Semantics(
      container: true,
      label: semanticsLabel ?? data.name,
      child: aligned
          ? body
          : Container(
              width: double.infinity,
              padding: EdgeInsets.all(p),
              decoration: BoxDecoration(
                color: AppColors.folha,
                borderRadius: AppRadius.superficieBorda,
                border: Border.all(
                  color: AppColors.regua,
                  width: AppStroke.fino,
                ),
              ),
              child: body,
            ),
    );
  }
}

/// Linha com régua por cima e espaço vertical.
class _Section extends StatelessWidget {
  const _Section({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      const SizedBox(height: AppSpace.s12),
      const AppRule(),
      const SizedBox(height: AppSpace.s12),
      child,
    ],
  );
}

/// Rótulo por cima e valor (as colunas são estreitas).
class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: AppType.rotulo.copyWith(color: AppColors.tintaMedia)),
      const SizedBox(height: AppSpace.s4),
      child,
    ],
  );
}

/// Carimbo inativo (`estadoInativo`): o mesmo desenho do `StatusStamp`.
class _InactiveStamp extends StatelessWidget {
  const _InactiveStamp({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Estado: ${label.toLowerCase()}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.s8,
          vertical: AppSpace.s4,
        ),
        decoration: BoxDecoration(
          color: AppColors.folha,
          borderRadius: AppRadius.carimboBorda,
          border: Border.all(
            color: AppColors.estadoInativo,
            width: AppStroke.controlo,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: AppSize.iconePequeno,
              color: AppColors.estadoInativo,
            ),
            const SizedBox(width: AppSpace.s4),
            Flexible(
              child: Text(
                label.toUpperCase(),
                style: AppType.carimbo.copyWith(color: AppColors.estadoInativo),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// As folhas da secção Ofertas, por ordem de chegada.
///
/// * Em largo (a coluna chega para 2 ou 3 folhas): colunas iguais com
///   `s24` entre elas e **as linhas alinhadas entre folhas** (cada linha tem
///   a altura da mais alta: uma `Row` de `IntrinsicHeight` por linha, sobre
///   as molduras desenhadas por baixo).
/// * Senão (compacto, médio, ou uma só folha): empilhadas, `s24` entre si.
class OfferSheetGroup extends StatelessWidget {
  const OfferSheetGroup({super.key, required this.sheets});

  final List<OfferSheet> sheets;

  /// Largura mínima da coluna para as folhas lado a lado.
  static const double _alignedMin = 900;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final aligned = sheets.length >= 2 && c.maxWidth >= _alignedMin;
        if (!aligned) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < sheets.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpace.s24),
                sheets[i],
              ],
            ],
          );
        }
        return _aligned(context);
      },
    );
  }

  Widget _aligned(BuildContext context) {
    const p = AppSpace.s24;
    final cols = [
      for (final s in sheets)
        OfferSheet(
          data: s.data,
          status: s.status,
          compact: s.compact,
          chosenLine: s.chosenLine,
          action: s.action,
          statusNote: s.statusNote,
          semanticsLabel: s.semanticsLabel,
          aligned: true,
        ).rows(context),
    ];
    Widget gap() => const SizedBox(width: AppSpace.s24);
    final frames = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var j = 0; j < sheets.length; j++) ...[
          if (j > 0) gap(),
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.folha,
                borderRadius: AppRadius.superficieBorda,
                border: Border.all(
                  color: AppColors.regua,
                  width: AppStroke.fino,
                ),
              ),
            ),
          ),
        ],
      ],
    );
    final lines = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < OfferSheet.rowCount; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var j = 0; j < sheets.length; j++) ...[
                  if (j > 0) gap(),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        p,
                        i == 0 ? p : 0,
                        p,
                        i == OfferSheet.rowCount - 1 ? p : 0,
                      ),
                      child: Semantics(
                        container: true,
                        // Leitura de ecrã por coluna: uma folha inteira antes
                        // da seguinte (as linhas são partilhadas).
                        sortKey: OrdinalSortKey(
                          (j * OfferSheet.rowCount + i).toDouble(),
                        ),
                        label: i == 0 ? sheets[j].semanticsLabel : null,
                        child: cols[j][i],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
    return Stack(
      children: [
        Positioned.fill(child: frames),
        lines,
      ],
    );
  }
}
