import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_exception.dart';
import '../../data/models.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../../summary/order_summary_content.dart';
import '../../summary/order_summary_pdf.dart';
import '../helpers.dart';
import '../widgets/empty_state.dart';
import '../widgets/app_card.dart';

/// Preview and share sheet for the customer-facing order summary. The preview
/// defaults to the app language with notes hidden; both can be changed before
/// sharing a PDF or a portrait PNG image.
class OrderSummaryScreen extends StatefulWidget {
  const OrderSummaryScreen({super.key, required this.detail});

  final OrderDetail detail;

  @override
  State<OrderSummaryScreen> createState() => _OrderSummaryScreenState();
}

class _OrderSummaryScreenState extends State<OrderSummaryScreen> {
  final GlobalKey _previewKey = GlobalKey();
  bool _initialized = false;
  bool _includeNotes = false;
  bool _sharing = false;
  String _language = 'en';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _language = AppLocalizations.of(context).isPortuguese ? 'pt' : 'en';
  }

  AppLocalizations get _summaryL10n => AppLocalizations(_language);

  String _fileName(String extension) {
    final id = widget.detail.order.id.toString().padLeft(4, '0');
    return 'sweet-whisk-order-$id-$_language.$extension';
  }

  Future<Uint8List> _capturePng() async {
    await WidgetsBinding.instance.endOfFrame;
    final object = _previewKey.currentContext?.findRenderObject();
    if (object is! RenderRepaintBoundary) {
      throw const AppException('share_failed');
    }
    final image = await object.toImage(pixelRatio: 2.5);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw const AppException('share_failed');
      return data.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  Future<void> _share({required bool pdf}) async {
    if (_sharing) return;
    final l10n = context.l10n;
    final state = context.read<AppState>();
    final summaryL10n = _summaryL10n;
    final includeNotes = _includeNotes;
    final order = widget.detail.order;
    setState(() => _sharing = true);
    try {
      final bytes = pdf
          ? await buildOrderSummaryPdf(
              detail: widget.detail,
              l10n: summaryL10n,
              includeNotes: includeNotes,
            )
          : await _capturePng();
      await state.device.shareBinaryFile(
        fileName: _fileName(pdf ? 'pdf' : 'png'),
        bytes: bytes,
        subject: '${summaryL10n.tr('summary.title')} ${order.displayNumber}',
        mimeType: pdf ? 'application/pdf' : 'image/png',
      );
      if (!mounted) return;
      showAppSnack(context, l10n.tr('summary.ready'));
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final order = widget.detail.order;
    final hasNotes = (order.notes ?? '').trim().isNotEmpty;
    final content = OrderSummaryContent.build(
      detail: widget.detail,
      l10n: _summaryL10n,
      includeNotes: _includeNotes,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.tr('summary.title'),
          style: const TextStyle(
            fontFamily: 'Fraunces',
            fontWeight: FontWeight.w600,
            fontSize: 22,
            color: AppColors.cocoa,
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                onPressed: _sharing ? null : () => _share(pdf: true),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
                label: Text(l10n.tr('summary.share_pdf')),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _sharing ? null : () => _share(pdf: false),
                icon: const Icon(Icons.image_outlined, size: 20),
                label: Text(l10n.tr('summary.share_image')),
              ),
            ],
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          PageWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l10n.tr('summary.language'),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(
                            value: 'en',
                            label: Text(l10n.tr('summary.language_en')),
                          ),
                          ButtonSegment(
                            value: 'pt',
                            label: Text(l10n.tr('summary.language_pt')),
                          ),
                        ],
                        selected: {_language},
                        onSelectionChanged: _sharing
                            ? null
                            : (selection) =>
                                  setState(() => _language = selection.first),
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                      if (hasNotes) ...[
                        const SizedBox(height: 6),
                        SwitchListTile(
                          value: _includeNotes,
                          onChanged: _sharing
                              ? null
                              : (value) =>
                                    setState(() => _includeNotes = value),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(l10n.tr('summary.include_notes')),
                          secondary: const Icon(
                            Icons.notes_rounded,
                            size: 20,
                            color: AppColors.cocoa,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth > 380
                        ? 380.0
                        : constraints.maxWidth;
                    return Center(
                      child: RepaintBoundary(
                        key: _previewKey,
                        child: OrderSummaryCard(content: content, width: width),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Branded customer-facing summary card. This exact widget is rendered into
/// the shared PNG, so it stays self-contained and portrait-shaped.
class OrderSummaryCard extends StatelessWidget {
  const OrderSummaryCard({
    super.key,
    required this.content,
    required this.width,
  });

  final OrderSummaryContent content;
  final double width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    return SizedBox(
      width: width,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: width * 1.45),
        child: IntrinsicHeight(
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.cream,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.cocoa, width: 1.4),
            ),
            padding: const EdgeInsets.all(5),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: AppColors.cocoa.withValues(alpha: 0.32),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.asset(
                          'assets/brand/logo.png',
                          width: 76,
                          height: 76,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              content.title,
                              style: textTheme.titleSmall!.copyWith(
                                color: AppColors.cocoaSoft,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              content.orderNumber,
                              style: const TextStyle(
                                fontFamily: 'Fraunces',
                                fontWeight: FontWeight.w600,
                                fontSize: 30,
                                height: 1.08,
                                color: AppColors.cocoa,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${content.dueLabel}: ${content.dueDate}',
                              style: textTheme.bodySmall!.copyWith(
                                fontSize: 11.8,
                                color: AppColors.cocoaSoft,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const _Rule(),
                  const SizedBox(height: 12),
                  if (content.hasCustomer) ...[
                    _SectionLabel(content.customerLabel),
                    if (content.customer != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        content.customer!,
                        style: textTheme.titleMedium!.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.cocoa,
                          fontSize: 15.5,
                        ),
                      ),
                    ],
                    if (content.instagram != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        content.instagram!,
                        style: textTheme.bodySmall!.copyWith(
                          color: AppColors.sageDark,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                  ],
                  if (content.hasNotes) ...[
                    Container(
                      padding: const EdgeInsets.fromLTRB(11, 9, 11, 10),
                      decoration: BoxDecoration(
                        color: AppColors.ivory,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SectionLabel(content.notesLabel),
                          const SizedBox(height: 3),
                          Text(
                            content.notes!,
                            style: textTheme.bodySmall!.copyWith(
                              color: AppColors.cocoaSoft,
                              fontSize: 12.2,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _SectionLabel(content.itemsLabel),
                  const SizedBox(height: 3),
                  for (var i = 0; i < content.lines.length; i++) ...[
                    if (i > 0)
                      const Divider(
                        height: 1,
                        thickness: 0.7,
                        color: AppColors.line,
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  content.lines[i].name,
                                  style: textTheme.titleSmall!.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.cocoa,
                                    fontSize: 13.2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                content.lines[i].lineTotal,
                                style: textTheme.titleSmall!.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.cocoa,
                                  fontSize: 13.2,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            content.lines[i].detail,
                            style: textTheme.bodySmall!.copyWith(
                              color: AppColors.muted,
                              fontSize: 11.6,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            content.lines[i].status,
                            style: textTheme.bodySmall!.copyWith(
                              fontSize: 11.6,
                              fontWeight: FontWeight.w600,
                              color: content.lines[i].done
                                  ? AppColors.sageDark
                                  : content.lines[i].partial
                                  ? AppColors.honey
                                  : AppColors.terracotta,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                    decoration: BoxDecoration(
                      color: AppColors.ivory,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.cocoa, width: 1),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                content.totalLabel,
                                style: textTheme.titleSmall!.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.cocoa,
                                ),
                              ),
                            ),
                            Text(
                              content.totalValue,
                              style: const TextStyle(
                                fontFamily: 'Fraunces',
                                fontWeight: FontWeight.w600,
                                fontSize: 22,
                                color: AppColors.cocoa,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                        if (content.deliveredLabel != null) ...[
                          const SizedBox(height: 6),
                          const Divider(height: 1, color: AppColors.line),
                          const SizedBox(height: 6),
                          _AmountRow(
                            label: content.deliveredLabel!,
                            value: content.deliveredValue!,
                          ),
                        ],
                        if (content.remainingLabel != null) ...[
                          const SizedBox(height: 4),
                          _AmountRow(
                            label: content.remainingLabel!,
                            value: content.remainingValue!,
                          ),
                        ],
                        if (content.totalNote != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            content.totalNote!,
                            style: textTheme.bodySmall!.copyWith(
                              fontSize: 11.2,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Spacer(),
                  const SizedBox(height: 16),
                  const _Rule(),
                  const SizedBox(height: 10),
                  Text(
                    content.thankYou,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Fraunces',
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                      color: AppColors.cocoa,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    content.brandTagline.toUpperCase(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                      color: AppColors.sageDark,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(height: 1.1, color: AppColors.cocoa),
        const SizedBox(height: 2),
        Container(height: 0.7, color: AppColors.cocoa.withValues(alpha: 0.35)),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 9.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.4,
        color: AppColors.sageDark,
      ),
    );
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: AppColors.cocoaSoft,
              fontSize: 12,
            ),
          ),
        ),
        Text(
          value,
          style: Theme.of(context).textTheme.bodySmall!.copyWith(
            color: AppColors.cocoa,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
