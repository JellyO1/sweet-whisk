import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/money.dart';
import '../../l10n/app_localizations.dart';

const int _kMaxQuantityMilli = 999999999999;

/// Numeric field with minus/plus stepper buttons, matching the stock quantity
/// controls. By default whole quantities step by 1 and fractional quantities
/// by 0.1; pass [stepMilli] to override the increment.
class QuantityStepperField extends StatefulWidget {
  const QuantityStepperField({
    super.key,
    required this.controller,
    required this.allowsFraction,
    required this.minMilli,
    required this.labelText,
    required this.validator,
    required this.onChanged,
    this.stepMilli,
    this.hintText,
    this.suffixText,
    this.helperText,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final bool allowsFraction;
  final int? stepMilli;
  final int minMilli;
  final String labelText;
  final String? hintText;
  final String? suffixText;
  final String? helperText;
  final bool autofocus;
  final FormFieldValidator<String> validator;
  final VoidCallback onChanged;

  @override
  State<QuantityStepperField> createState() => _QuantityStepperFieldState();
}

class _QuantityStepperFieldState extends State<QuantityStepperField> {
  final _fieldKey = GlobalKey<FormFieldState<String>>();

  int get _stepMilli =>
      widget.stepMilli ?? (widget.allowsFraction ? 100 : kMilli);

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
    _fieldKey.currentState?.didChange(text);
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
            key: _fieldKey,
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
