import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../data/models.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../helpers.dart';
import '../presentation.dart';
import '../widgets/app_card.dart';
import '../widgets/brand_app_bar.dart';
import '../widgets/empty_state.dart';
import '../widgets/status_chip.dart';

class ItemFormScreen extends StatefulWidget {
  const ItemFormScreen({super.key, this.item});

  final StockItem? item;

  @override
  State<ItemFormScreen> createState() => _ItemFormScreenState();
}

class _ItemFormScreenState extends State<ItemFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _unit;
  late final TextEditingController _unitPlural;
  late final TextEditingController _price;
  bool _priceInitialized = false;
  late ItemCategory _category;
  late bool _allowsFraction;
  bool _saving = false;

  bool get _isEditing => widget.item != null;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _name = TextEditingController(text: item?.name ?? '');
    _unit = TextEditingController(text: item?.unitLabel ?? '');
    _unitPlural = TextEditingController(
      text: item != null && item.unitPluralLabel != item.unitLabel
          ? item.unitPluralLabel
          : '',
    );
    _price = TextEditingController();
    _category = item?.category ?? ItemCategory.cookie;
    _allowsFraction = item?.allowsFraction ?? false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_priceInitialized) {
      _priceInitialized = true;
      final price = widget.item?.defaultPriceCents;
      if (price != null) {
        _price.text = moneyToInput(
          price,
          decimalSeparator: decimalSeparatorForLocale(context.intlLocale),
        );
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _unit.dispose();
    _unitPlural.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final l10n = context.l10n;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final priceText = _price.text.trim();
    final price = priceText.isEmpty ? null : parseMoneyToCents(priceText);
    final draft = StockItemDraft(
      name: _name.text.trim(),
      category: _category,
      unitLabel: _unit.text.trim(),
      unitPluralLabel: _unitPlural.text.trim(),
      allowsFraction: _allowsFraction,
      defaultPriceCents: price,
    );
    final state = context.read<AppState>();
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      await state.run(() async {
        if (_isEditing) {
          await state.repository.updateItem(widget.item!.id, draft);
        } else {
          await state.repository.createItem(draft);
        }
      });
      if (!mounted) return;
      showAppSnack(context, l10n.tr('item.saved_snack'));
      navigator.pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final separator = decimalSeparatorForLocale(context.intlLocale);
    return Scaffold(
      appBar: detailAppBar(
        context,
        l10n.tr(_isEditing ? 'item.edit_title' : 'item.new_title'),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: PageWidth(
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(
                  l10n.tr(
                    _isEditing ? 'common.save_changes' : 'inventory.add_item',
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
        child: PageWidth(
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  maxLength: 80,
                  decoration: InputDecoration(
                    labelText: l10n.tr('item.name'),
                    hintText: l10n.tr('item.name_hint'),
                    counterText: '',
                    prefixIcon: const Icon(Icons.label_outline_rounded),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return l10n.tr('error.name_required');
                    }
                    if (value.trim().length > 80) {
                      return l10n.tr('validation.too_long');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                Text(
                  l10n.tr('item.category'),
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final category in ItemCategory.values)
                      AppFilterChip(
                        label: categoryLabel(l10n, category, singular: true),
                        icon: categoryIcon(category),
                        selected: _category == category,
                        onTap: () => setState(() => _category = category),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _unit,
                  textInputAction: TextInputAction.next,
                  maxLength: 24,
                  decoration: InputDecoration(
                    labelText: l10n.tr('item.unit_label'),
                    hintText: l10n.tr('item.unit_hint'),
                    helperText: l10n.tr('item.unit_helper'),
                    helperMaxLines: 2,
                    counterText: '',
                    prefixIcon: const Icon(Icons.straighten_rounded),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return l10n.tr('error.unit_required');
                    }
                    if (value.trim().length > 24) {
                      return l10n.tr('validation.too_long');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _unitPlural,
                  textInputAction: TextInputAction.next,
                  maxLength: 24,
                  decoration: InputDecoration(
                    labelText: l10n.tr('item.unit_plural_label'),
                    hintText: l10n.tr('item.unit_plural_hint'),
                    helperText: l10n.tr('item.unit_plural_helper'),
                    helperMaxLines: 3,
                    counterText: '',
                    prefixIcon: const Icon(Icons.straighten_rounded),
                  ),
                  validator: (value) {
                    if ((value?.trim().length ?? 0) > 24) {
                      return l10n.tr('validation.too_long');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: SwitchListTile(
                    value: _allowsFraction,
                    onChanged: (value) =>
                        setState(() => _allowsFraction = value),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    title: Text(
                      l10n.tr('item.allows_fraction'),
                      style: theme.textTheme.titleSmall,
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        l10n.tr('item.allows_fraction_helper'),
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    secondary: const Icon(Icons.percent_rounded),
                  ),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _price,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: l10n.tr('item.default_price'),
                    hintText: '0${separator}00',
                    helperText: l10n.tr('item.default_price_helper'),
                    prefixIcon: const Icon(Icons.euro_rounded),
                  ),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) return null;
                    if (parseMoneyToCents(text) == null) {
                      return l10n.tr('error.invalid_price');
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
