import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../../notifications/presentation/mediator_frame.dart';
import '../../public_requests/presentation/offer_sheet_data.dart';
import '../../public_requests/presentation/public_summary_rows.dart';
import '../../public_requests/presentation/public_requests_copy.dart';
import '../../requests/application/offer_form_controller.dart';
import '../../requests/domain/public_request_models.dart';
import 'mediator_copy.dart';
import 'offers_copy.dart';
import 'public_requests_copy.dart';
import 'public_requests_list_page.dart' show requestSummaryLine;
import 'request_parts.dart';

/// "Dar oferta" / "Alterar a oferta" (006b, ecrã 14): o formulário em cinco
/// secções numeradas, a pré-visualização ao vivo "Assim o cliente vê a sua
/// oferta" e a barra com "Enviar oferta". Com campos em falta o botão não
/// fica desativado: mostra os erros no sítio e desce ao primeiro. Nunca
/// mostra as ofertas dos outros escritórios nem nada do cliente.
class OfferFormPage extends StatefulWidget {
  const OfferFormPage({super.key, required this.publicRequestId});

  final String publicRequestId;

  @override
  State<OfferFormPage> createState() => _OfferFormPageState();
}

class _OfferFormPageState extends State<OfferFormPage> {
  OfferFormController? _c;
  final _min = TextEditingController();
  final _max = TextEditingController();
  final _other = TextEditingController();
  final _note = TextEditingController();
  final _keys = {for (final f in OfferField.values) f: GlobalKey()};
  bool _synced = false;

  OfferFormController get c => _c!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final s = AppScope.of(context);
    _c = OfferFormController(
      s.officeOffers,
      s.officePublicRequests,
      s.connectivity,
      s.offersHandoff,
      publicRequestId: widget.publicRequestId,
      officeName: s.session.session?.officeName ?? '',
    )..addListener(_syncTexts);
    c.start();
  }

  /// Ao carregar (alterar), os campos de texto recebem a oferta já dada.
  void _syncTexts() {
    if (_synced || c.load != OfferFormLoad.ready) return;
    _synced = true;
    _min.text = c.premiumMinText;
    _max.text = c.premiumMaxText;
    _other.text = c.insurerOther;
    _note.text = c.note;
  }

  @override
  void dispose() {
    _c?.removeListener(_syncTexts);
    _c?.dispose();
    _min.dispose();
    _max.dispose();
    _other.dispose();
    _note.dispose();
    super.dispose();
  }

  void _toRequest() =>
      goTo(context, AppRoutes.mediatorPublicRequest(widget.publicRequestId));

  void _toList() => goTo(context, AppRoutes.mediatorPublicRequests);

  Future<void> _submit() async {
    final saved = await c.submit();
    if (!mounted) return;
    if (saved != null) {
      // A oferta já está no handoff: o resumo mostra-a sem ler outra vez.
      context.go(AppRoutes.mediatorPublicRequest(widget.publicRequestId));
      return;
    }
    final first = c.firstErrorField;
    if (first == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _keys[first]?.currentContext;
      if (ctx == null || !ctx.mounted) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.1,
        duration: AppMotion.resolve(context, AppMotion.lento),
        curve: AppMotion.mudar,
      );
    });
  }

  Future<void> _viewSummary() async {
    final r = c.request;
    if (r == null) return;
    await showConfirmSheet<void>(
      context,
      readOnly: true,
      builder: (_) => ConfirmSheet(
        title: MediatorPublicCopy.summaryTitle,
        cancelLabel: MediatorOffersCopy.closeDialog,
        body: PublicSummarySheet(
          title: r.typeName,
          subtitle: PublicRequestsCopy.publicIn(
            summaryDistrict(r.summary) ?? r.districtLabel,
          ),
          reference: r.ref.isEmpty ? null : r.ref,
          rows: summaryRows(r.summary),
          showSimplifications: false,
          selectable: false,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final bp = AppBreakpoints.fromContext(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        c,
        services.connectivity,
        services.session,
      ]),
      builder: (context, _) {
        final online = services.connectivity.online;
        final session = services.session;
        final ready = c.load == OfferFormLoad.ready;
        return MediatorFrame(
          tabLabel: session.session?.officeName ?? MediatorCopy.fallbackOffice,
          accountName: accountNameFor(session.session),
          onSignOut: session.signOut,
          backLabel: MediatorOffersCopy.backToPublicRequests,
          onBack: _toRequest,
          maxWidth: bp == Breakpoint.largo
              ? AppSize.larguraLista
              : AppSize.larguraLeitura,
          banner: OfflineBar(
            visible: !online,
            message: c.mode == OfferFormMode.edit
                ? MediatorOffersCopy.formOfflineEdit
                : MediatorOffersCopy.formOffline,
          ),
          bottom: ready && bp != Breakpoint.compacto ? _bar(context) : null,
          colophon: const SessionColophon(),
          child: Padding(
            padding: const EdgeInsets.only(top: PageFrame.contentTop),
            child: _content(context, bp, online),
          ),
        );
      },
    );
  }

  Widget _title(Breakpoint bp, String text) => Focus(
    autofocus: bp != Breakpoint.compacto,
    child: Semantics(
      header: true,
      child: Text(text, style: AppType.tituloPara(bp)),
    ),
  );

  Widget _content(BuildContext context, Breakpoint bp, bool online) {
    final muted = AppType.corpo.copyWith(color: AppColors.tintaMedia);
    final editing = c.mode == OfferFormMode.edit;
    final titleText = editing
        ? MediatorOffersCopy.formTitleEdit
        : MediatorOffersCopy.formTitleCreate;
    switch (c.load) {
      case OfferFormLoad.unavailable:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _title(bp, MediatorOffersCopy.unavailableTitle),
            const SizedBox(height: AppSpace.s8),
            Text(MediatorOffersCopy.unavailableBody, style: muted),
            const SizedBox(height: AppSpace.s24),
            PrimaryButton(
              label: MediatorOffersCopy.viewPublicRequests,
              onPressed: _toList,
            ),
          ],
        );
      case OfferFormLoad.notEditable:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _title(bp, titleText),
            const SizedBox(height: AppSpace.s24),
            InlineNotice(
              kind: NoticeKind.aviso,
              message: MediatorOffersCopy.alreadyEdited,
            ),
            const SizedBox(height: AppSpace.s24),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: PrimaryButton(
                label: MediatorOffersCopy.backToRequest,
                onPressed: _toRequest,
              ),
            ),
          ],
        );
      case OfferFormLoad.readLimited:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _title(bp, titleText),
            const SizedBox(height: AppSpace.s24),
            InlineNotice(
              kind: NoticeKind.aviso,
              message: MediatorOffersCopy.readLimited,
              actionLabel: MediatorOffersCopy.retry,
              onAction: online ? c.retry : null,
            ),
          ],
        );
      case OfferFormLoad.error:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _title(bp, titleText),
            const SizedBox(height: AppSpace.s24),
            InlineNotice(
              kind: NoticeKind.erro,
              message: MediatorOffersCopy.loadError,
              actionLabel: MediatorOffersCopy.retry,
              onAction: online ? c.retry : null,
            ),
          ],
        );
      case OfferFormLoad.loading:
      case OfferFormLoad.ready:
        break;
    }

    final r = c.request;
    final wide = bp == Breakpoint.largo;
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _title(bp, titleText),
        if (r != null) ...[
          const SizedBox(height: AppSpace.s8),
          Text(
            MediatorOffersCopy.formRequestLine(
              r.typeName,
              r.districtLabel,
              r.ref,
            ),
            style: muted,
          ),
          const SizedBox(height: AppSpace.s12),
          Wrap(
            spacing: AppSpace.s12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (requestSummaryLine(r).isNotEmpty)
                Text(requestSummaryLine(r), style: AppType.registo),
              TextAction(
                label: MediatorOffersCopy.viewSummary,
                onPressed: _viewSummary,
              ),
            ],
          ),
        ],
        if (editing) ...[
          const SizedBox(height: AppSpace.s24),
          InlineNotice(
            kind: NoticeKind.info,
            message: MediatorOffersCopy.editNoticeTitle,
            detail: MediatorOffersCopy.editNoticeBodyOn(
              c.existing?.content.editedAt ?? DateTime.now(),
            ),
          ),
        ],
      ],
    );

    final form = _form(context);
    final preview = _Preview(controller: c);
    final Widget body = wide
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: AppSize.larguraFormulario, child: form),
              const SizedBox(width: AppSpace.s48),
              SizedBox(width: AppSize.larguraFormulario, child: preview),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              form,
              const SizedBox(height: AppSpace.s48),
              preview,
              if (bp == Breakpoint.compacto &&
                  c.load == OfferFormLoad.ready) ...[
                const SizedBox(height: AppSpace.s32),
                _bar(context),
              ],
            ],
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        head,
        const SizedBox(height: AppSpace.s48),
        body,
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }

  // ---- Formulário -----------------------------------------------------------

  String? _err(OfferField f) {
    final e = c.visibleErrors[f];
    if (e == null) return null;
    return MediatorOffersCopy.fieldError(
      e,
      maxAllowed: c.maxAllowed?.format(),
      noteMax: c.noteMax,
    );
  }

  Widget _form(BuildContext context) {
    final cat = c.catalog;
    final loading = c.load == OfferFormLoad.loading;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final locked = c.sending;

    Widget keyed(OfferField f, Widget child) =>
        KeyedSubtree(key: _keys[f], child: child);

    // 1. Seguradora
    final insurer = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        keyed(
          OfferField.insurer,
          ChoiceField(
            label: MediatorOffersCopy.sectionInsurer,
            options: [
              for (final o in cat?.insurers ?? const <PublicRequestOption>[])
                ChoiceOption(value: o.value, label: o.label),
            ],
            value: c.insurer,
            enabled: !loading && !locked,
            hideLabel: true,
            helperText: MediatorOffersCopy.insurerHelp,
            errorText: _err(OfferField.insurer),
            onChanged: c.setInsurer,
          ),
        ),
        if (c.needsInsurerOther) ...[
          const SizedBox(height: AppSpace.s16),
          keyed(
            OfferField.insurerOther,
            LabeledField(
              label: MediatorOffersCopy.insurerOtherLabel,
              controller: _other,
              enabled: !locked,
              errorText: _err(OfferField.insurerOther),
              onChanged: c.setInsurerOther,
            ),
          ),
        ],
      ],
    );

    // 2. Prémio anual
    final p = c.preview;
    final showLive =
        p.premiumMin != null &&
        p.premiumMax != null &&
        c.visibleErrors[OfferField.premiumMin] == null &&
        c.visibleErrors[OfferField.premiumMax] == null;
    final money = TextInputType.numberWithOptions(decimal: true);
    final premium = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: keyed(
                OfferField.premiumMin,
                LabeledField(
                  label: MediatorOffersCopy.premiumMin,
                  controller: _min,
                  enabled: !locked,
                  keyboardType: money,
                  errorText: _err(OfferField.premiumMin),
                  // Centrado na altura do campo (o sufixo tem 48 de altura mínima).
                  trailing: const Center(
                    widthFactor: 1,
                    child: Text(MediatorOffersCopy.euro),
                  ),
                  onChanged: c.setPremiumMin,
                ),
              ),
            ),
            const SizedBox(width: AppSpace.s16),
            Expanded(
              child: keyed(
                OfferField.premiumMax,
                LabeledField(
                  label: MediatorOffersCopy.premiumMax,
                  controller: _max,
                  enabled: !locked,
                  keyboardType: money,
                  errorText: _err(OfferField.premiumMax),
                  // Centrado na altura do campo (o sufixo tem 48 de altura mínima).
                  trailing: const Center(
                    widthFactor: 1,
                    child: Text(MediatorOffersCopy.euro),
                  ),
                  onChanged: c.setPremiumMax,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s8),
        Text(MediatorOffersCopy.premiumHelp, style: muted),
        if (showLive) ...[
          const SizedBox(height: AppSpace.s8),
          Semantics(
            liveRegion: true,
            child: Text(
              MediatorOffersCopy.clientSees(
                offerPremiumText(p)!,
                p.monthlyMin,
                p.monthlyMax,
              ),
              style: muted,
            ),
          ),
        ],
      ],
    );

    // 3. Coberturas
    final covError = _err(OfferField.coverages);
    final coverages = keyed(
      OfferField.coverages,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading)
            const SkeletonRows(count: 3)
          else
            Semantics(
              container: true,
              label:
                  '${MediatorOffersCopy.sectionCoverages}, escolha pelo menos uma',
              child: RuledList(
                children: [
                  for (final o
                      in cat?.coverages ?? const <PublicRequestOption>[])
                    CheckRow(
                      label: o.label,
                      checked: c.coverages.contains(o.value),
                      onChanged: locked
                          ? null
                          : (_) => c.toggleCoverage(o.value),
                    ),
                ],
              ),
            ),
          if (covError != null) ...[
            const SizedBox(height: AppSpace.s8),
            _ErrorLine(covError),
          ],
        ],
      ),
    );

    // 4. Franquia e validade
    final deductible = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        keyed(
          OfferField.deductible,
          ChoiceField(
            label: MediatorOffersCopy.deductibleLabel,
            options: [
              for (final o in cat?.deductibles ?? const <PublicRequestOption>[])
                ChoiceOption(value: o.value, label: o.label),
            ],
            value: c.deductible,
            enabled: !loading && !locked,
            errorText: _err(OfferField.deductible),
            onChanged: c.setDeductible,
          ),
        ),
        const SizedBox(height: AppSpace.s16),
        keyed(
          OfferField.validDays,
          ChoiceField(
            label: MediatorOffersCopy.validityLabel,
            options: [
              for (final d in c.validDayOptions)
                ChoiceOption(
                  value: '$d',
                  label: MediatorOffersCopy.validityOption(
                    d,
                    c.validUntilFor(d),
                  ),
                ),
            ],
            value: '${c.validDays}',
            enabled: !loading && !locked,
            helperText: MediatorOffersCopy.validityHelp,
            errorText: _err(OfferField.validDays),
            onChanged: (v) => c.setValidDays(int.parse(v)),
          ),
        ),
      ],
    );

    // 5. Nota
    final noteError = _err(OfferField.note);
    final tooLong =
        c.visibleErrors[OfferField.note] == OfferFieldError.noteTooLong;
    final note = keyed(
      OfferField.note,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTextBox(
            controller: _note,
            semanticsLabel: MediatorOffersCopy.noteLabel,
            enabled: !locked,
            minLines: 4,
            maxLines: 8,
            minHeight: AppSize.campoMensagem,
            error: noteError != null,
            onChanged: c.setNote,
          ),
          const SizedBox(height: AppSpace.s8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: noteError != null
                    ? _ErrorLine(noteError)
                    : Text(MediatorOffersCopy.noteHelp, style: muted),
              ),
              const SizedBox(width: AppSpace.s12),
              Text(
                MediatorOffersCopy.noteCounter(c.noteLength, c.noteMax),
                style: AppType.registo.copyWith(
                  color: tooLong ? AppColors.erro : AppColors.tintaTenue,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _OfferSection(
          number: 1,
          title: MediatorOffersCopy.sectionInsurer,
          child: insurer,
        ),
        const SizedBox(height: AppSpace.s48),
        _OfferSection(
          number: 2,
          title: MediatorOffersCopy.sectionPremium,
          child: premium,
        ),
        const SizedBox(height: AppSpace.s48),
        _OfferSection(
          number: 3,
          title: MediatorOffersCopy.sectionCoverages,
          count: cat == null
              ? null
              : MediatorOffersCopy.coveragesCount(
                  c.coverageCount,
                  c.coverageTotal,
                ),
          child: coverages,
        ),
        const SizedBox(height: AppSpace.s48),
        _OfferSection(
          number: 4,
          title: MediatorOffersCopy.sectionDeductible,
          child: deductible,
        ),
        const SizedBox(height: AppSpace.s48),
        _OfferSection(
          number: 5,
          title: MediatorOffersCopy.sectionNote,
          count: MediatorOffersCopy.noteOptional,
          child: note,
        ),
      ],
    );
  }

  // ---- Barra ----------------------------------------------------------------

  Widget _bar(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final editing = c.mode == OfferFormMode.edit;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final error = c.error;

    // Recusada pelo servidor: nada mais a fazer aqui.
    if (error == OfferSendError.closed ||
        error == OfferSendError.alreadyEdited) {
      final closed = error == OfferSendError.closed;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          InlineNotice(
            kind: NoticeKind.erro,
            message: closed
                ? MediatorOffersCopy.closedTitle
                : MediatorOffersCopy.alreadyEdited,
            detail: closed ? MediatorOffersCopy.closedBody : null,
          ),
          const SizedBox(height: AppSpace.s12),
          Align(
            alignment: compact
                ? AlignmentDirectional.centerStart
                : AlignmentDirectional.centerEnd,
            child: PrimaryButton(
              label: closed
                  ? MediatorOffersCopy.viewPublicRequests
                  : MediatorOffersCopy.backToRequest,
              principal: compact,
              expand: compact,
              onPressed: closed ? _toList : _toRequest,
            ),
          ),
        ],
      );
    }

    final notice = offerSendErrorText(error, c.mode);
    final retry =
        error == OfferSendError.network || error == OfferSendError.unknown;

    final sendLabel = editing
        ? MediatorOffersCopy.saveChanges
        : MediatorOffersCopy.send;
    final String? reason = switch (c.block) {
      OfferSendBlock.offline =>
        editing
            ? MediatorOffersCopy.saveOffline
            : MediatorOffersCopy.sendOffline,
      _ when editing && !c.hasChanges => MediatorOffersCopy.noChanges,
      _ => null,
    };
    final enabled = c.canSend && !(editing && !c.hasChanges);
    final send = PrimaryButton(
      label: sendLabel,
      loadingLabel: editing
          ? MediatorOffersCopy.saving
          : MediatorOffersCopy.sending,
      loading: c.sending,
      principal: compact,
      // Iguais à largura do par (polimento da 006b: "Cancelar" e "Enviar
      // oferta" ficavam com larguras diferentes e afastados).
      expand: true,
      reasonAlignEnd: !compact,
      disabledReason: c.sending ? null : reason,
      onPressed: enabled || c.sending ? _submit : null,
    );
    final cancel = SecondaryButton(
      label: MediatorOffersCopy.cancel,
      principal: compact,
      expand: true,
      onPressed: c.canCancel ? _toRequest : null,
    );

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(MediatorOffersCopy.barLine, style: AppType.corpoForte),
        Text(MediatorOffersCopy.barSub, style: muted),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (notice != null) ...[
          InlineNotice(
            kind: NoticeKind.erro,
            message: notice,
            actionLabel: retry ? MediatorOffersCopy.retry : null,
            onAction: retry && c.canSend ? _submit : null,
          ),
          const SizedBox(height: AppSpace.s12),
        ],
        if (compact) ...[
          text,
          const SizedBox(height: AppSpace.s12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              cancel,
              const SizedBox(height: AppSpace.s8),
              send,
            ],
          ),
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: text),
              const SizedBox(width: AppSpace.s24),
              SizedBox(
                width: AppSize.larguraFormulario,
                child: ButtonPair(fill: true, first: cancel, second: send),
              ),
            ],
          ),
      ],
    );
  }
}

/// A secção numerada do formulário (como as do pedido público): régua,
/// número, título e, opcionalmente, uma contagem em `registo`.
class _OfferSection extends StatelessWidget {
  const _OfferSection({
    required this.number,
    required this.title,
    required this.child,
    this.count,
  });

  final int number;
  final String title;
  final String? count;
  final Widget child;

  static const double _indent = AppSpace.s16 + AppSpace.s12;

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionHeader(number: number, title: title, count: count),
        Padding(
          padding: EdgeInsetsDirectional.only(start: compact ? 0 : _indent),
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpace.s16),
            child: child,
          ),
        ),
      ],
    );
  }
}

class _ErrorLine extends StatelessWidget {
  const _ErrorLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline,
            size: AppSize.iconePequeno,
            color: AppColors.erro,
          ),
          const SizedBox(width: AppSpace.s8),
          Expanded(
            child: Text(
              text,
              style: AppType.corpoPequeno.copyWith(color: AppColors.erro),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Assim o cliente vê a sua oferta": a folha ao vivo, com o nome e o n.º
/// ASF do escritório, e a frase sobre a ordem de chegada. Mostra só a oferta
/// deste escritório.
class _Preview extends StatelessWidget {
  const _Preview({required this.controller});

  final OfferFormController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final content = c.preview;
    var data = offerSheetDataFor(content, receivedLabel: 'Enviada a');
    if (data.kicker.isEmpty) {
      data = OfferSheetData(
        name: data.name,
        kicker: ['Oferta de ${content.officeName}'],
        place: data.place,
        edited: data.edited,
        premium: data.premium,
        premiumSub: data.premiumSub,
        insurer: data.insurer,
        coverages: data.coverages,
        deductible: data.deductible,
        validUntil: data.validUntil,
        note: data.note,
      );
    }
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            MediatorOffersCopy.previewTitle,
            style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        const AppRule(),
        const SizedBox(height: AppSpace.s16),
        OfferSheet(data: data, semanticsLabel: MediatorOffersCopy.previewTitle),
        const SizedBox(height: AppSpace.s12),
        if (c.previewEmpty) ...[
          Text(MediatorOffersCopy.previewEmpty, style: muted),
          const SizedBox(height: AppSpace.s8),
        ],
        Text(MediatorOffersCopy.previewSide, style: muted),
      ],
    );
  }
}
