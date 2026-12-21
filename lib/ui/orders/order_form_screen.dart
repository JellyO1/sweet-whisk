import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_exception.dart';
import '../../core/money.dart';
import '../../core/ui_format.dart';
import '../../data/models.dart';
import '../../data/shop_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../helpers.dart';
import '../presentation.dart';
import '../widgets/app_card.dart';
import '../widgets/brand_app_bar.dart';
import '../widgets/empty_state.dart';
import '../widgets/status_chip.dart';
import 'order_detail_screen.dart';

class OrderFormScreen extends StatefulWidget {
  const OrderFormScreen({super.key, this.existing});

  /// When set, the form edits this open order. Details stay editable, while
  /// lines are locked once a delivery has been recorded.
  final OrderDetail? existing;

  @override
  State<OrderFormScreen> createState() => _OrderFormScreenState();
}

class _EditableLine {
  _EditableLine({
    required this.itemId,
    required this.itemName,
    required this.category,
    required this.unitLabel,
    required this.allowsFraction,
    required String initialQty,
    required int? initialPriceCents,
  })  : qty = TextEditingController(text: initialQty),
        price = TextEditingController(
          text: initialPriceCents == null ? '' : moneyToInput(initialPriceCents),
        );

  final int itemId;
  final String itemName;
  final ItemCategory category;
  final String unitLabel;
  final bool allowsFraction;
  final TextEditingController qty;
  final TextEditingController price;

  void dispose() {
    qty.dispose();
    price.dispose();
  }
}

class _OrderFormScreenState extends State<OrderFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _customer;
  late final TextEditingController _instagram;
  late final TextEditingController _notes;
  late DateTime _dueDate;
  late List<_EditableLine> _lines;
  String? _contactId;
  String? _contactName;
  String? _contactPhone;
  List<StockItem> _activeItems = const [];
  bool _itemsLoaded = false;
  bool _saving = false;
  bool _pickingContact = false;
  String? _linesError;

  bool get _isEditing => widget.existing != null;
  bool get _linesLocked => widget.existing?.hasAnyFulfillment ?? false;

  @override
  void initState() {
    super.initState();
    final order = widget.existing?.order;
    final state = context.read<AppState>();
    _customer = TextEditingController(text: order?.customerName ?? '');
    _instagram = TextEditingController(
      text: order?.instagramHandle == null ? '' : '@${order!.instagramHandle}',
    );
    _notes = TextEditingController(text: order?.notes ?? '');
    _contactId = order?.contactId;
    _contactName = order?.contactName;
    _contactPhone = order?.contactPhone;
    _dueDate = order?.dueDate ?? state.today;
    _lines = (widget.existing?.lines ?? const <OrderLineView>[])
        .map(
          (line) => _EditableLine(
            itemId: line.itemId,
            itemName: line.itemName,
            category: line.itemCategory,
            unitLabel: line.unitLabel,
            allowsFraction: line.allowsFraction,
            initialQty: quantityToInput(
              line.qtyOrderedMilli,
              allowsFraction: line.allowsFraction,
            ),
            initialPriceCents: line.unitPriceCents,
          ),
        )
        .toList();
    _loadActiveItems();
  }

  Future<void> _loadActiveItems() async {
    try {
      final items = await context.read<AppState>().repository.listItems();
      if (!mounted) return;
      setState(() {
        _activeItems = items;
        _itemsLoaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _itemsLoaded = true);
    }
  }

  @override
  void dispose() {
    _customer.dispose();
    _instagram.dispose();
    _notes.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final picked = await showAppDatePicker(
      context,
      initialDate: _dueDate,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(2100, 12, 31),
      helpText: context.l10n.tr('order.due_date'),
    );
    if (picked != null && mounted) {
      setState(() => _dueDate = picked);
    }
  }

  Future<void> _pickContact() async {
    if (_pickingContact) return;
    final device = context.read<AppState>().device;
    if (!device.supportsContactPicker) {
      showErrorSnack(context, const AppException('contacts_unavailable'));
      return;
    }
    setState(() => _pickingContact = true);
    try {
      final picked = await device.pickContact();
      if (!mounted) return;
      setState(() {
        _pickingContact = false;
        if (picked != null) {
          _contactId = picked.id;
          _contactName = picked.name;
          _contactPhone = picked.phone;
          if (_customer.text.trim().isEmpty &&
              picked.name.trim().isNotEmpty &&
              picked.name.trim() != (picked.phone ?? '').trim()) {
            _customer.text = picked.name.trim();
          }
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _pickingContact = false);
      showErrorSnack(context, error);
    }
  }

  Future<void> _addItem() async {
    if (!_itemsLoaded) return;
    final l10n = context.l10n;
    if (_activeItems.isEmpty) {
      showAppSnack(context, l10n.tr('order.no_items_available'));
      return;
    }
    final existingIds = _lines.map((l) => l.itemId).toSet();
    final picked = await showAppSheet<StockItem>(
      context,
      builder: (_) => _AddItemSheet(
        items: _activeItems,
        addedIds: existingIds,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _linesError = null;
      _lines.add(
        _EditableLine(
          itemId: picked.id,
          itemName: picked.name,
          category: picked.category,
          unitLabel: picked.unitLabel,
          allowsFraction: picked.allowsFraction,
          initialQty: '1',
          initialPriceCents: picked.defaultPriceCents,
        ),
      );
    });
  }

  void _removeLine(int index) {
    final removed = _lines[index];
    setState(() => _lines.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Future<void> _save() async {
    if (_saving) return;
    final l10n = context.l10n;
    final formValid = _formKey.currentState?.validate() ?? false;
    if (!formValid) return;
    List<OrderLineDraft> lineDrafts;
    if (_linesLocked) {
      final existing = widget.existing!;
      lineDrafts = existing.lines
          .map(
            (line) => OrderLineDraft(
              itemId: line.itemId,
              quantityMilli: line.qtyOrderedMilli,
              unitPriceCents: line.unitPriceCents,
            ),
          )
          .toList();
    } else {
      if (_lines.isEmpty) {
        setState(() => _linesError = l10n.tr('error.empty_order'));
        return;
      }
      final drafts = <OrderLineDraft>[];
      for (final line in _lines) {
        final qty = parseQuantityToMilli(
          line.qty.text,
          allowsFraction: line.allowsFraction,
        );
        final price = parseMoneyToCents(line.price.text);
        if (qty == null || qty <= 0 || price == null) {
          // Field validators normally catch this before we get here.
          return;
        }
        drafts.add(
          OrderLineDraft(
            itemId: line.itemId,
            quantityMilli: qty,
            unitPriceCents: price,
          ),
        );
      }
      lineDrafts = drafts;
    }

    final draft = OrderDraft(
      dueDate: _dueDate,
      customerName: _customer.text,
      contactId: _contactId,
      contactName: _contactName,
      contactPhone: _contactPhone,
      instagramHandle: _instagram.text,
      notes: _notes.text,
      lines: lineDrafts,
    );

    final state = context.read<AppState>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final existing = widget.existing;
    setState(() => _saving = true);
    try {
      if (existing == null) {
        final orderId = await state.run(
          () => state.repository.createOrder(draft),
        );
        if (!mounted) return;
        navigator.pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => OrderDetailScreen(orderId: orderId),
          ),
        );
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(l10n.tr('order.created_snack'))),
          );
      } else {
        await state.run(
          () => state.repository.updateOrder(existing.order.id, draft),
        );
        if (!mounted) return;
        showAppSnack(context, l10n.tr('order.updated_snack'));
        navigator.pop(true);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showErrorSnack(context, error);
    }
  }

  String? _validateQuantity(String? value, _EditableLine line) {
    final l10n = context.l10n;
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
    return null;
  }

  String? _validatePrice(String? value) {
    if (parseMoneyToCents(value ?? '') == null) {
      return context.l10n.tr('validation.invalid_price');
    }
    return null;
  }

  String? _validateInstagram(String? value) {
    try {
      ShopRepository.normalizeInstagram(value);
      return null;
    } on AppException catch (error) {
      return localizedError(context.l10n, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final locale = context.intlLocale;
    final existing = widget.existing;
    final contactLinked = (_contactName?.trim().isNotEmpty ?? false) ||
        (_contactPhone?.trim().isNotEmpty ?? false);
    final showLinkButton =
        context.read<AppState>().device.supportsContactPicker;

    return Scaffold(
      appBar: detailAppBar(
        context,
        l10n.tr(_isEditing ? 'order.edit_title' : 'order.new_title'),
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
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: AppColors.ivory,
                        ),
                      )
                    : Text(
                        l10n.tr(
                          _isEditing ? 'common.save_changes' : 'order.create',
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            PageWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Due date selector
                  AppCard(
                    onTap: _pickDueDate,
                    padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.creamDeep,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.event_outlined,
                            size: 21,
                            color: AppColors.cocoa,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.tr('order.due_date'),
                                style: theme.textTheme.bodySmall!.copyWith(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                formatLongDate(_dueDate, locale),
                                style: theme.textTheme.titleMedium!.copyWith(
                                  fontSize: 15.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.only(right: 4),
                          child: Icon(
                            Icons.edit_calendar_outlined,
                            size: 20,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),

                  SectionHeader(
                    l10n.tr('order.customer_section'),
                    padding: const EdgeInsets.fromLTRB(0, 24, 0, 10),
                  ),
                  TextFormField(
                    controller: _customer,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    maxLength: 120,
                    decoration: InputDecoration(
                      labelText: l10n.tr('order.customer_name'),
                      hintText: l10n.tr('order.customer_name_hint'),
                      counterText: '',
                      prefixIcon: const Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _instagram,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: l10n.tr('order.instagram'),
                      hintText: l10n.tr('order.instagram_hint'),
                      helperText: l10n.tr('order.instagram_helper'),
                      helperMaxLines: 2,
                      prefixIcon: const Icon(Icons.alternate_email_rounded),
                    ),
                    validator: _validateInstagram,
                  ),
                  if (showLinkButton) ...[
                    const SizedBox(height: 14),
                    if (contactLinked)
                      AppCard(
                        onTap: _pickingContact ? null : _pickContact,
                        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: AppColors.creamDeep,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: const Icon(
                                Icons.contact_page_outlined,
                                size: 20,
                                color: AppColors.cocoa,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _contactName == null ||
                                            _contactName!.trim().isEmpty
                                        ? l10n.tr('order.contact')
                                        : _contactName!.trim(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  if (_contactPhone != null &&
                                      _contactPhone!.trim().isNotEmpty)
                                    Text(
                                      _contactPhone!.trim(),
                                      style: theme.textTheme.bodySmall,
                                    ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: l10n.tr('order.unlink_contact'),
                              onPressed: _pickingContact
                                  ? null
                                  : () => setState(() {
                                        _contactId = null;
                                        _contactName = null;
                                        _contactPhone = null;
                                      }),
                              icon: const Icon(
                                Icons.link_off_rounded,
                                size: 21,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: _pickingContact ? null : _pickContact,
                          icon: _pickingContact
                              ? const SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.contact_page_outlined,
                                  size: 19,
                                ),
                          label: Text(l10n.tr('order.link_contact')),
                        ),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      l10n.tr('order.contact_helper'),
                      style: theme.textTheme.bodySmall!.copyWith(fontSize: 12.5),
                    ),
                  ],

                  SectionHeader(
                    l10n.tr('order.items_section'),
                    padding: const EdgeInsets.fromLTRB(0, 24, 0, 10),
                    trailing: _linesLocked
                        ? null
                        : TextButton.icon(
                            onPressed: _itemsLoaded ? _addItem : null,
                            icon: const Icon(Icons.add_rounded, size: 19),
                            label: Text(l10n.tr('order.add_item')),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                            ),
                          ),
                  ),
                  if (_linesLocked) ...[
                    AppCard(
                      color: AppColors.creamDeep,
                      borderColor: AppColors.lineStrong,
                      padding: const EdgeInsets.all(13),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.lock_outline_rounded,
                              size: 18,
                              color: AppColors.cocoa,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              l10n.tr('order.lines_locked_note'),
                              style: theme.textTheme.bodySmall!.copyWith(
                                fontSize: 12.8,
                                color: AppColors.cocoa,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (_lines.isEmpty)
                    AppCard(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.add_shopping_cart_outlined,
                              size: 19,
                              color: AppColors.muted,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _itemsLoaded && _activeItems.isEmpty
                                  ? l10n.tr('order.no_items_available')
                                  : l10n.tr('order.no_items_yet'),
                              style: theme.textTheme.bodySmall!.copyWith(
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (_linesLocked)
                    for (var i = 0; i < _lines.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      _LockedLineCard(
                        line: _lines[i],
                        existingLine: existing!.lines[i],
                      ),
                    ]
                  else
                    for (var i = 0; i < _lines.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      _EditableLineCard(
                        key: ObjectKey(_lines[i]),
                        line: _lines[i],
                        onRemove: () => _removeLine(i),
                        onChanged: () => setState(() {}),
                        quantityValidator: (v) => _validateQuantity(v, _lines[i]),
                        priceValidator: _validatePrice,
                        onRemoveTooltip: l10n.tr('order.remove_line'),
                      ),
                    ],
                  if (_linesError != null) ...[
                    const SizedBox(height: 10),
                    InlineError(_linesError!, margin: EdgeInsets.zero),
                  ],

                  SectionHeader(
                    l10n.tr('common.notes'),
                    padding: const EdgeInsets.fromLTRB(0, 24, 0, 10),
                  ),
                  TextFormField(
                    controller: _notes,
                    textCapitalization: TextCapitalization.sentences,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 1000,
                    decoration: InputDecoration(
                      hintText: l10n.tr('order.notes_hint'),
                      counterText: '',
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LockedLineCard extends StatelessWidget {
  const _LockedLineCard({required this.line, required this.existingLine});

  final _EditableLine line;
  final OrderLineView existingLine;

  @override
  Widget build(BuildContext context) {
    final locale = context.intlLocale;
    final theme = Theme.of(context);
    final qtyText = formatQuantity(
      existingLine.qtyOrderedMilli,
      locale,
      allowsFraction: line.allowsFraction,
    );
    final price = existingLine.unitPriceCents;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.creamDeep,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              categoryIcon(line.category),
              size: 20,
              color: AppColors.cocoa,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.itemName, style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  '$qtyText ${line.unitLabel} × ${formatMoney(price, locale)}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            context.money(
              lineAmountCents(price, existingLine.qtyOrderedMilli),
            ),
            style: theme.textTheme.titleSmall!.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _EditableLineCard extends StatelessWidget {
  const _EditableLineCard({
    super.key,
    required this.line,
    required this.onRemove,
    required this.onChanged,
    required this.quantityValidator,
    required this.priceValidator,
    required this.onRemoveTooltip,
  });

  final _EditableLine line;
  final VoidCallback onRemove;
  final VoidCallback onChanged;
  final FormFieldValidator<String> quantityValidator;
  final FormFieldValidator<String> priceValidator;
  final String onRemoveTooltip;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final locale = context.intlLocale;
    final qty = parseQuantityToMilli(
      line.qty.text,
      allowsFraction: line.allowsFraction,
    );
    final price = parseMoneyToCents(line.price.text);
    final hasPreview = qty != null && qty > 0 && price != null;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.creamDeep,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  categoryIcon(line.category),
                  size: 19,
                  color: AppColors.cocoa,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      line.itemName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      '${categoryLabel(l10n, line.category, singular: true)} · ${line.unitLabel}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: onRemoveTooltip,
                onPressed: onRemove,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: line.qty,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => onChanged(),
                    decoration: InputDecoration(
                      labelText: l10n.tr('common.quantity'),
                      suffixText: line.unitLabel,
                      isDense: true,
                    ),
                    validator: quantityValidator,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: line.price,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => onChanged(),
                    decoration: InputDecoration(
                      labelText: l10n.tr('order.unit_price'),
                      prefixIcon: const Icon(Icons.euro_rounded, size: 19),
                      prefixIconConstraints:
                          const BoxConstraints(minWidth: 34, minHeight: 36),
                      isDense: true,
                    ),
                    validator: priceValidator,
                  ),
                ),
              ],
            ),
          ),
          if (hasPreview)
            Padding(
              padding: const EdgeInsets.only(top: 10, right: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    '${l10n.tr('order.line_total')}: ',
                    style: theme.textTheme.bodySmall,
                  ),
                  Text(
                    formatMoney(lineAmountCents(price, qty), locale),
                    style: theme.textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _AddItemSheet extends StatelessWidget {
  const _AddItemSheet({required this.items, required this.addedIds});

  final List<StockItem> items;
  final Set<int> addedIds;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = context.intlLocale;
    final theme = Theme.of(context);
    return AppSheet(
      title: l10n.tr('order.add_item_sheet_title'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                l10n.tr('order.no_items_available'),
                style: theme.textTheme.bodyMedium,
              ),
            ),
          for (final item in items) ...[
            Builder(
              builder: (context) {
                final added = addedIds.contains(item.id);
                final stockText = item.stockQtyMilli > 0
                    ? l10n.tr('order.add_item_stock', {
                        'qty': formatQuantity(
                          item.stockQtyMilli,
                          locale,
                          allowsFraction: item.allowsFraction,
                        ),
                        'unit': item.unitLabel,
                      })
                    : l10n.tr('order.add_item_no_stock');
                final priceText = item.defaultPriceCents == null
                    ? null
                    : formatMoney(item.defaultPriceCents!, locale);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Opacity(
                    opacity: added ? 0.6 : 1,
                    child: AppCard(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      onTap: added
                          ? null
                          : () => Navigator.of(context).pop(item),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.creamDeep,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(
                              categoryIcon(item.category),
                              size: 21,
                              color: AppColors.cocoa,
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  style: theme.textTheme.titleSmall,
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  [stockText, ?priceText]
                                      .join(' · '),
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (added)
                            StatusChip(
                              label: l10n.tr('order.add_item_already'),
                              tone: BrandTone.muted,
                            )
                          else
                            const Icon(
                              Icons.add_circle_outline_rounded,
                              color: AppColors.cocoa,
                              size: 24,
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
