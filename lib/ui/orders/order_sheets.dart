import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/money.dart';
import '../../core/ui_format.dart';
import '../../data/models.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../helpers.dart';
import '../widgets/app_card.dart';

Future<bool?> showReserveSheet(BuildContext context, OrderLineView line) {
  return showAppSheet<bool>(
    context,
    builder: (_) => _ReserveSheet(line: line),
  );
}

/// Returns the delivered quantity in milli-units when successful, or null
/// when the sheet was cancelled.
Future<int?> showDeliverSheet(BuildContext context, OrderLineView line) {
  return showAppSheet<int>(
    context,
    builder: (_) => _DeliverSheet(line: line),
  );
}

class _OrderSheetActions extends StatelessWidget {
  const _OrderSheetActions({
    required this.confirmLabel,
    required this.onConfirm,
    required this.busy,
  });

  final String confirmLabel;
  final VoidCallback onConfirm;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: busy ? null : () => Navigator.of(context).pop(),
            child: Text(l10n.tr('common.cancel')),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: FilledButton(
            onPressed: busy ? null : onConfirm,
            child: busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: AppColors.ivory,
                    ),
                  )
                : Text(confirmLabel),
          ),
        ),
      ],
    );
  }
}

class _ReserveSheet extends StatefulWidget {
  const _ReserveSheet({required this.line});
  final OrderLineView line;

  @override
  State<_ReserveSheet> createState() => _ReserveSheetState();
}

class _ReserveSheetState extends State<_ReserveSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _qty;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _qty = TextEditingController(
      text: quantityToInput(
        widget.line.qtyAllocatedMilli,
        allowsFraction: widget.line.allowsFraction,
      ),
    );
  }

  @override
  void dispose() {
    _qty.dispose();
    super.dispose();
  }

  void _setQty(int milli) {
    _qty.text = quantityToInput(
      milli,
      allowsFraction: widget.line.allowsFraction,
    );
    _qty.selection = TextSelection.collapsed(offset: _qty.text.length);
    setState(() => _error = null);
  }

  Future<void> _save() async {
    if (_busy) return;
    final l10n = context.l10n;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final target = parseQuantityToMilli(
      _qty.text,
      allowsFraction: widget.line.allowsFraction,
    );
    if (target == null) return;
    final state = context.read<AppState>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await state.run(
        () => state.repository.setLineAllocation(widget.line.id, target),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = localizedError(l10n, error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final locale = context.intlLocale;
    final line = widget.line;
    final remaining = formatQuantity(
      line.remainingMilli,
      locale,
      allowsFraction: line.allowsFraction,
    );
    final reserved = formatQuantity(
      line.qtyAllocatedMilli,
      locale,
      allowsFraction: line.allowsFraction,
    );
    final available = formatQuantity(
      line.itemAvailableMilli,
      locale,
      allowsFraction: line.allowsFraction,
    );
    return AppSheet(
      title: l10n.tr('order.reserve_title'),
      subtitle: line.itemName,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppCard(
              color: AppColors.cream,
              borderColor: AppColors.line,
              padding: const EdgeInsets.all(12),
              child: Text(
                l10n.tr('order.reserve_helper', {
                  'remaining': remaining,
                  'reserved': reserved,
                  'available': available,
                  'unit': line.unitLabel,
                }),
                style: theme.textTheme.bodySmall!.copyWith(
                  color: AppColors.cocoa,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _qty,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                labelText: l10n.tr('order.reserve_field'),
                suffixText: line.unitLabel,
                prefixIcon: const Icon(Icons.inventory_2_outlined),
              ),
              validator: (value) {
                final target = parseQuantityToMilli(
                  value ?? '',
                  allowsFraction: line.allowsFraction,
                );
                if (target == null) {
                  return l10n.tr(
                    !line.allowsFraction && hasFractionalPart(value ?? '')
                        ? 'validation.whole_quantity'
                        : 'validation.invalid_quantity',
                  );
                }
                if (target > line.maxReservableAllocationMilli) {
                  return l10n.tr('validation.reserve_max', {
                    'max': formatQuantity(
                      line.maxReservableAllocationMilli,
                      locale,
                      allowsFraction: line.allowsFraction,
                    ),
                    'unit': line.unitLabel,
                  });
                }
                return null;
              },
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              runSpacing: 2,
              children: [
                TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _setQty(line.maxReservableAllocationMilli),
                  icon: const Icon(Icons.done_all_rounded, size: 18),
                  label: Text(l10n.tr('order.reserve_max')),
                ),
                TextButton.icon(
                  onPressed: _busy ? null : () => _setQty(0),
                  icon: const Icon(Icons.link_off_rounded, size: 18),
                  label: Text(l10n.tr('order.release_all')),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_error != null) InlineError(_error!),
            const SizedBox(height: 4),
            _OrderSheetActions(
              confirmLabel: l10n.tr('order.save_reservation'),
              onConfirm: _save,
              busy: _busy,
            ),
          ],
        ),
      ),
    );
  }
}

class _DeliverSheet extends StatefulWidget {
  const _DeliverSheet({required this.line});
  final OrderLineView line;

  @override
  State<_DeliverSheet> createState() => _DeliverSheetState();
}

class _DeliverSheetState extends State<_DeliverSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _qty;
  late DateTime _date;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _date = context.read<AppState>().today;
    _qty = TextEditingController(
      text: widget.line.maxDeliverableMilli > 0
          ? quantityToInput(
              widget.line.maxDeliverableMilli,
              allowsFraction: widget.line.allowsFraction,
            )
          : '',
    );
  }

  @override
  void dispose() {
    _qty.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = context.read<AppState>().today;
    final picked = await showAppDatePicker(
      context,
      initialDate: _date.isAfter(today) ? today : _date,
      firstDate: DateTime(2020, 1, 1),
      lastDate: today,
      helpText: context.l10n.tr('order.deliver_date'),
    );
    if (picked != null && mounted) {
      setState(() => _date = picked);
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final l10n = context.l10n;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final qty = parseQuantityToMilli(
      _qty.text,
      allowsFraction: widget.line.allowsFraction,
    );
    if (qty == null || qty <= 0) return;
    final state = context.read<AppState>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await state.run(
        () => state.repository.deliverLine(
          widget.line.id,
          quantityMilli: qty,
          fulfilledOn: _date,
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(qty);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = localizedError(l10n, error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final locale = context.intlLocale;
    final line = widget.line;
    final maxText = formatQuantity(
      line.maxDeliverableMilli,
      locale,
      allowsFraction: line.allowsFraction,
    );
    final reservedText = formatQuantity(
      line.qtyAllocatedMilli,
      locale,
      allowsFraction: line.allowsFraction,
    );
    return AppSheet(
      title: l10n.tr('order.deliver_title'),
      subtitle: line.itemName,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppCard(
              color: AppColors.cream,
              borderColor: AppColors.line,
              padding: const EdgeInsets.all(12),
              child: Text(
                l10n.tr('order.deliver_helper', {
                  'max': maxText,
                  'reserved': reservedText,
                  'unit': line.unitLabel,
                }),
                style: theme.textTheme.bodySmall!.copyWith(
                  color: AppColors.cocoa,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _qty,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                labelText: l10n.tr('order.deliver_field'),
                suffixText: line.unitLabel,
                prefixIcon: const Icon(Icons.local_shipping_outlined),
              ),
              validator: (value) {
                final qty = parseQuantityToMilli(
                  value ?? '',
                  allowsFraction: line.allowsFraction,
                );
                if (qty == null) {
                  return l10n.tr(
                    !line.allowsFraction && hasFractionalPart(value ?? '')
                        ? 'validation.whole_quantity'
                        : 'validation.invalid_quantity',
                  );
                }
                if (qty <= 0) return l10n.tr('validation.quantity_positive');
                if (qty > line.maxDeliverableMilli) {
                  return l10n.tr('validation.deliver_max', {
                    'max': maxText,
                    'unit': line.unitLabel,
                  });
                }
                return null;
              },
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _busy || line.maxDeliverableMilli <= 0
                    ? null
                    : () {
                        _qty.text = quantityToInput(
                          line.maxDeliverableMilli,
                          allowsFraction: line.allowsFraction,
                        );
                        _qty.selection = TextSelection.collapsed(
                          offset: _qty.text.length,
                        );
                        setState(() => _error = null);
                      },
                icon: const Icon(Icons.done_all_rounded, size: 18),
                label: Text(l10n.tr('order.deliver_all')),
              ),
            ),
            const SizedBox(height: 8),
            Text(l10n.tr('order.deliver_date'), style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy ? null : _pickDate,
              icon: const Icon(Icons.calendar_today_outlined, size: 18),
              label: Align(
                alignment: Alignment.centerLeft,
                child: Text(formatMediumDate(_date, locale)),
              ),
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                side: const BorderSide(color: AppColors.lineStrong),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              InlineError(_error!),
            ],
            const SizedBox(height: 16),
            _OrderSheetActions(
              confirmLabel: l10n.tr('order.deliver'),
              onConfirm: _save,
              busy: _busy,
            ),
          ],
        ),
      ),
    );
  }
}
