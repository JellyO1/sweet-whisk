import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/money.dart';
import '../../core/ui_format.dart';
import '../../core/units.dart';
import '../../data/models.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../helpers.dart';

Future<bool?> showAddStockSheet(BuildContext context, StockItem item) {
  return showAppSheet<bool>(
    context,
    builder: (_) => _AddStockSheet(item: item),
  );
}

Future<bool?> showCorrectStockSheet(BuildContext context, StockItem item) {
  return showAppSheet<bool>(
    context,
    builder: (_) => _CorrectStockSheet(item: item),
  );
}

class _SheetActions extends StatelessWidget {
  const _SheetActions({
    required this.confirmLabel,
    required this.onConfirm,
    required this.busy,
  });

  final String confirmLabel;
  final VoidCallback? onConfirm;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: busy ? null : () => Navigator.of(context).pop(false),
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

const int _kMaxQuantityMilli = 999999999999;

class _QuantityStepper extends StatefulWidget {
  const _QuantityStepper({
    required this.controller,
    required this.allowsFraction,
    required this.minMilli,
    required this.labelText,
    required this.validator,
    required this.onChanged,
    this.hintText,
    this.suffixText,
    this.helperText,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final bool allowsFraction;
  final int minMilli;
  final String labelText;
  final String? hintText;
  final String? suffixText;
  final String? helperText;
  final bool autofocus;
  final FormFieldValidator<String> validator;
  final VoidCallback onChanged;

  @override
  State<_QuantityStepper> createState() => _QuantityStepperState();
}

class _QuantityStepperState extends State<_QuantityStepper> {
  int get _stepMilli => widget.allowsFraction ? 100 : kMilli;

  int? get _currentMilli => parseQuantityToMilli(
    widget.controller.text,
    allowsFraction: widget.allowsFraction,
  );

  void _setMilli(int milli) {
    final text = quantityToInput(
      milli,
      allowsFraction: widget.allowsFraction,
      decimalSeparator: decimalSeparatorForLocale(context.intlLocale),
    );
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() {});
    widget.onChanged();
  }

  void _increment() {
    final current = _currentMilli;
    final next = current == null || current <= 0
        ? kMilli
        : current + _stepMilli;
    if (next > _kMaxQuantityMilli) return;
    _setMilli(next);
  }

  void _decrement() {
    final current = _currentMilli;
    if (current == null || current <= widget.minMilli) return;
    final next = (current - _stepMilli).clamp(
      widget.minMilli,
      _kMaxQuantityMilli,
    );
    _setMilli(next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final current = _currentMilli;
    final canDecrement = current != null && current > widget.minMilli;
    final canIncrement = (current ?? 0) + _stepMilli <= _kMaxQuantityMilli;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StepButton(
          icon: Icons.remove_rounded,
          tooltip: l10n.tr('stock.stepper_decrease'),
          onPressed: canDecrement ? _decrement : null,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextFormField(
            controller: widget.controller,
            autofocus: widget.autofocus,
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: widget.labelText,
              hintText: widget.hintText,
              suffixText: widget.suffixText,
              helperText: widget.helperText,
              helperMaxLines: 3,
            ),
            validator: widget.validator,
            onChanged: (_) {
              setState(() {});
              widget.onChanged();
            },
          ),
        ),
        const SizedBox(width: 8),
        _StepButton(
          icon: Icons.add_rounded,
          tooltip: l10n.tr('stock.stepper_increase'),
          onPressed: canIncrement ? _increment : null,
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon),
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        maximumSize: const Size(48, 48),
        padding: EdgeInsets.zero,
        foregroundColor: AppColors.cocoa,
        backgroundColor: AppColors.creamDeep,
        disabledForegroundColor: AppColors.mutedLight,
        disabledBackgroundColor: AppColors.creamDeep.withValues(alpha: 0.45),
        side: const BorderSide(color: AppColors.lineStrong),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

class _AddStockSheet extends StatefulWidget {
  const _AddStockSheet({required this.item});
  final StockItem item;

  @override
  State<_AddStockSheet> createState() => _AddStockSheetState();
}

class _AddStockSheetState extends State<_AddStockSheet> {
  final _formKey = GlobalKey<FormState>();
  final _qty = TextEditingController();
  final _cost = TextEditingController();
  final _note = TextEditingController();
  late DateTime _date;
  bool _perUnit = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _date = context.read<AppState>().today;
  }

  @override
  void dispose() {
    _qty.dispose();
    _cost.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showAppDatePicker(
      context,
      initialDate: _date,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(2100, 12, 31),
      helpText: context.l10n.tr('common.date'),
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
      allowsFraction: widget.item.allowsFraction,
    );
    final costInput = parseMoneyToCents(_cost.text);
    if (qty == null || qty <= 0 || costInput == null) return;
    final totalCost = _perUnit ? lineAmountCents(costInput, qty) : costInput;
    final state = context.read<AppState>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await state.run(
        () => state.repository.addStock(
          widget.item.id,
          quantityMilli: qty,
          totalCostCents: totalCost,
          addedOn: _date,
          note: _note.text,
        ),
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
    final separator = decimalSeparatorForLocale(locale);
    final item = widget.item;
    final quantityMilli = parseQuantityToMilli(
      _qty.text,
      allowsFraction: item.allowsFraction,
    );
    final unitCostCents = parseMoneyToCents(_cost.text);
    final computedTotal =
        _perUnit &&
            quantityMilli != null &&
            quantityMilli > 0 &&
            unitCostCents != null
        ? lineAmountCents(unitCostCents, quantityMilli)
        : null;
    return AppSheet(
      title: l10n.tr('stock.add_title'),
      subtitle: '${item.name} · ${item.unitLabel}',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _QuantityStepper(
              controller: _qty,
              allowsFraction: item.allowsFraction,
              minMilli: item.allowsFraction ? 100 : kMilli,
              autofocus: true,
              labelText: l10n.tr('stock.quantity'),
              hintText: item.allowsFraction ? '0${separator}5' : '1',
              suffixText: item.unitLabel,
              validator: (value) {
                final qty = parseQuantityToMilli(
                  value ?? '',
                  allowsFraction: item.allowsFraction,
                );
                if (qty == null) {
                  return l10n.tr(
                    !item.allowsFraction && hasFractionalPart(value ?? '')
                        ? 'validation.whole_quantity'
                        : 'validation.invalid_quantity',
                  );
                }
                if (qty <= 0) return l10n.tr('validation.quantity_positive');
                return null;
              },
              onChanged: () => setState(() {}),
            ),
            const SizedBox(height: 14),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: false,
                  label: Text(l10n.tr('stock.cost_mode_total')),
                ),
                ButtonSegment(
                  value: true,
                  label: Text(l10n.tr('stock.cost_mode_unit')),
                ),
              ],
              selected: {_perUnit},
              onSelectionChanged: _busy
                  ? null
                  : (selection) => setState(() => _perUnit = selection.first),
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _cost,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: l10n.tr(
                  _perUnit ? 'stock.cost_per_unit' : 'stock.total_cost',
                ),
                hintText: '0${separator}00',
                helperText: _perUnit
                    ? (computedTotal != null
                          ? l10n.tr('stock.computed_total', {
                              'amount': context.money(computedTotal),
                            })
                          : l10n.tr('stock.cost_per_unit_helper'))
                    : l10n.tr('stock.total_cost_helper'),
                helperMaxLines: 3,
                prefixIcon: const Icon(Icons.euro_rounded),
              ),
              validator: (value) {
                if (parseMoneyToCents(value ?? '') == null) {
                  return l10n.tr('validation.invalid_price');
                }
                return null;
              },
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            Text(l10n.tr('common.date'), style: theme.textTheme.titleSmall),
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                side: const BorderSide(color: AppColors.lineStrong),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 300,
              decoration: InputDecoration(
                labelText: l10n.tr('stock.note'),
                hintText: l10n.tr('stock.note_hint'),
                counterText: '',
                prefixIcon: const Icon(Icons.notes_rounded),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 4),
              InlineError(_error!),
            ],
            const SizedBox(height: 12),
            _SheetActions(
              confirmLabel: l10n.tr('stock.add'),
              onConfirm: _save,
              busy: _busy,
            ),
          ],
        ),
      ),
    );
  }
}

class _CorrectStockSheet extends StatefulWidget {
  const _CorrectStockSheet({required this.item});
  final StockItem item;

  @override
  State<_CorrectStockSheet> createState() => _CorrectStockSheetState();
}

class _CorrectStockSheetState extends State<_CorrectStockSheet> {
  final _formKey = GlobalKey<FormState>();
  final _qty = TextEditingController();
  final _reason = TextEditingController();
  bool _qtyInitialized = false;
  bool _busy = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_qtyInitialized) {
      _qtyInitialized = true;
      _qty.text = quantityToInput(
        widget.item.stockQtyMilli,
        allowsFraction: widget.item.allowsFraction,
        decimalSeparator: decimalSeparatorForLocale(context.intlLocale),
      );
    }
  }

  @override
  void dispose() {
    _qty.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final l10n = context.l10n;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final qty = parseQuantityToMilli(
      _qty.text,
      allowsFraction: widget.item.allowsFraction,
    );
    if (qty == null) return;
    final state = context.read<AppState>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await state.run(
        () => state.repository.correctStock(
          widget.item.id,
          newQuantityMilli: qty,
          reason: _reason.text,
        ),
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
    final item = widget.item;
    final locale = context.intlLocale;
    final quantityMilli = parseQuantityToMilli(
      _qty.text,
      allowsFraction: item.allowsFraction,
    );
    final deltaQuantityMilli =
        quantityMilli != null && quantityMilli >= item.allocatedMilli
        ? quantityMilli - item.stockQtyMilli
        : null;
    final int? valueDeltaCents;
    if (deltaQuantityMilli == null) {
      valueDeltaCents = null;
    } else if (quantityMilli == 0 || item.stockQtyMilli == 0) {
      valueDeltaCents = -item.stockValueCents;
    } else {
      valueDeltaCents =
          roundDiv(item.stockValueCents * quantityMilli!, item.stockQtyMilli) -
          item.stockValueCents;
    }
    String? quantityPreview;
    String? valuePreview;
    if (deltaQuantityMilli != null && deltaQuantityMilli != 0) {
      quantityPreview = formatQuantityWithUnit(
        deltaQuantityMilli,
        locale,
        allowsFraction: item.allowsFraction,
        unitLabel: item.unitLabel,
        unitPluralLabel: item.unitPluralLabel,
        signed: true,
      );
      final delta = valueDeltaCents!;
      valuePreview = delta == 0
          ? context.money(0)
          : '${delta < 0 ? '−' : '+'}${context.money(delta.abs())}';
    }
    return AppSheet(
      title: l10n.tr('stock.correct_title'),
      subtitle: '${item.name} · ${item.unitLabel}',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.tr('stock.correct_helper'),
              style: theme.textTheme.bodySmall!.copyWith(fontSize: 13.5),
            ),
            const SizedBox(height: 16),
            _QuantityStepper(
              controller: _qty,
              allowsFraction: item.allowsFraction,
              minMilli: item.allocatedMilli,
              autofocus: true,
              labelText: l10n.tr('stock.correct_field'),
              suffixText: item.unitLabel,
              helperText: item.allocatedMilli > 0
                  ? l10n.tr('stock.correct_reserved_hint', {
                      'qty': formatQuantityWithUnit(
                        item.allocatedMilli,
                        locale,
                        allowsFraction: item.allowsFraction,
                        unitLabel: item.unitLabel,
                        unitPluralLabel: item.unitPluralLabel,
                      ),
                    })
                  : null,
              validator: (value) {
                final qty = parseQuantityToMilli(
                  value ?? '',
                  allowsFraction: item.allowsFraction,
                );
                if (qty == null) {
                  return l10n.tr(
                    !item.allowsFraction && hasFractionalPart(value ?? '')
                        ? 'validation.whole_quantity'
                        : 'validation.invalid_quantity',
                  );
                }
                if (qty < item.allocatedMilli) {
                  return l10n.tr('validation.correct_min', {
                    'min': formatQuantityWithUnit(
                      item.allocatedMilli,
                      locale,
                      allowsFraction: item.allowsFraction,
                      unitLabel: item.unitLabel,
                      unitPluralLabel: item.unitPluralLabel,
                    ),
                  });
                }
                if (qty == item.stockQtyMilli) {
                  return l10n.tr('error.no_change');
                }
                return null;
              },
              onChanged: () => setState(() {}),
            ),
            if (quantityPreview != null && valuePreview != null) ...[
              const SizedBox(height: 10),
              Text(
                l10n.tr('stock.correct_preview', {
                  'qty': quantityPreview,
                  'amount': valuePreview,
                }),
                style: theme.textTheme.bodySmall!.copyWith(
                  color: AppColors.sageDark,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            TextFormField(
              controller: _reason,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 300,
              decoration: InputDecoration(
                labelText: l10n.tr('stock.correct_reason'),
                hintText: l10n.tr('stock.correct_reason_hint'),
                counterText: '',
                prefixIcon: const Icon(Icons.notes_rounded),
              ),
            ),
            if (_error != null) InlineError(_error!),
            const SizedBox(height: 8),
            _SheetActions(
              confirmLabel: l10n.tr('stock.correct'),
              onConfirm: _save,
              busy: _busy,
            ),
          ],
        ),
      ),
    );
  }
}
