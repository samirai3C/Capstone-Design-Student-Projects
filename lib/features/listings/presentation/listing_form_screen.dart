import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/theme.dart';
import '../../../core/constants/campus.dart';
import '../../../core/errors/friendly_error.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../shared/models/item.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/items_repository.dart';
import '../providers/items_providers.dart';
import 'widgets/item_widgets.dart';

const _maxPhotos = 5;
const _maxDayOptions = [1, 2, 3, 5, 7, 10, 14, 30];

/// Create a new listing (itemId == null) or edit an existing one.
class ListingFormScreen extends ConsumerWidget {
  const ListingFormScreen({super.key, this.itemId});

  final String? itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = Text(itemId == null ? 'Lend an item' : 'Edit listing');
    if (itemId == null) {
      return Scaffold(
        appBar: AppBar(leading: const CloseButton(), title: title),
        body: const _ListingForm(existing: null),
      );
    }
    final item = ref.watch(itemDetailProvider(itemId!));
    return Scaffold(
      appBar: AppBar(title: title),
      body: item.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(itemDetailProvider(itemId!)),
        ),
        data: (i) => i == null
            ? const Center(child: Text('Listing not found.'))
            : _ListingForm(existing: i),
      ),
    );
  }
}

class _ListingForm extends ConsumerStatefulWidget {
  const _ListingForm({required this.existing});

  final Item? existing;

  @override
  ConsumerState<_ListingForm> createState() => _ListingFormState();
}

class _ListingFormState extends ConsumerState<_ListingForm> {
  final _formKey = GlobalKey<FormState>();
  late final Item? _e = widget.existing;

  late final _title = TextEditingController(text: _e?.title);
  late final _description = TextEditingController(text: _e?.description);
  late final _price = TextEditingController(
    text: (_e?.pricePerDay ?? 0) > 0 ? '${_e!.pricePerDay}' : '',
  );
  late final _deposit = TextEditingController(
    text: (_e?.depositAmount ?? 0) > 0 ? '${_e!.depositAmount}' : '',
  );
  late final _size = TextEditingController(text: _e?.clothingSize);
  late final _brand = TextEditingController(text: _e?.clothingBrand);
  late final _material = TextEditingController(text: _e?.clothingMaterial);
  late final _fit = TextEditingController(text: _e?.clothingFit);
  late final _cleaning = TextEditingController(
    text: _e?.clothingCleaningStatus,
  );

  late String? _categoryId = _e?.category.id;
  late ItemCondition? _condition = _e?.condition;
  late bool _paid = (_e?.pricePerDay ?? 0) > 0;
  late bool _depositRequired = (_e?.depositAmount ?? 0) > 0;
  late String? _pickupArea = _e?.pickupArea;
  late DateTimeRange? _availability = _e == null
      ? null
      : DateTimeRange(start: _e.availableFrom, end: _e.availableUntil);
  late int _maxDays = _e?.maxDays ?? 7;

  late final List<String> _keptPaths = [...?_e?.imagePaths];
  final List<String> _removedPaths = [];
  final List<Uint8List> _newPhotos = [];

  bool _saving = false;
  String? _photoError;
  String? _dateError;

  int get _photoCount => _keptPaths.length + _newPhotos.length;

  @override
  void dispose() {
    for (final c in [
      _title,
      _description,
      _price,
      _deposit,
      _size,
      _brand,
      _material,
      _fit,
      _cleaning,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _addPhotos() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final picker = ImagePicker();
      final remaining = _maxPhotos - _photoCount;
      final files = source == ImageSource.camera
          ? [
              ?await picker.pickImage(
                source: source,
                maxWidth: 1600,
                imageQuality: 80,
              ),
            ]
          : await picker.pickMultiImage(
              maxWidth: 1600,
              imageQuality: 80,
              limit: remaining < 2 ? 2 : remaining,
            );
      final bytes = [
        for (final f in files.take(remaining)) await f.readAsBytes(),
      ];
      if (!mounted) return;
      setState(() {
        _newPhotos.addAll(bytes);
        if (_photoCount > 0) _photoError = null;
      });
      if (files.length > remaining) {
        showSnack(context, 'You can add up to $_maxPhotos photos.');
      }
    } catch (e) {
      if (mounted) {
        showSnack(context, 'Could not add photos: ${friendlyError(e)}');
      }
    }
  }

  Future<void> _pickDates() async {
    final today = kstToday();
    final initial =
        _availability ??
        DateTimeRange(start: today, end: today.add(const Duration(days: 90)));
    final range = await showDateRangePicker(
      context: context,
      firstDate: _e != null && _e.availableFrom.isBefore(today)
          ? _e.availableFrom
          : today,
      lastDate: today.add(const Duration(days: 365)),
      initialDateRange: initial,
      helpText: 'When can students borrow it?',
      saveText: 'Done',
    );
    if (range != null) {
      setState(() {
        _availability = range;
        _dateError = null;
      });
    }
  }

  Future<void> _submit() async {
    final formOk = _formKey.currentState!.validate();
    setState(() {
      _photoError = _photoCount == 0 ? 'Add at least one photo' : null;
      _dateError = _availability == null
          ? 'Choose when the item is available'
          : null;
    });
    if (!formOk || _photoError != null || _dateError != null) {
      showSnack(context, 'Please check the highlighted fields.');
      return;
    }

    final categories = ref.read(categoriesProvider).value ?? const <Category>[];
    final isClothing = categories.any(
      (c) => c.id == _categoryId && c.isClothing,
    );
    final draft = ItemDraft(
      categoryId: _categoryId!,
      title: _title.text,
      description: _description.text,
      condition: _condition!,
      pricePerDay: _paid ? int.parse(_price.text) : 0,
      depositAmount: _depositRequired ? int.parse(_deposit.text) : 0,
      pickupArea: _pickupArea!,
      availableFrom: dateOnly(_availability!.start),
      availableUntil: dateOnly(_availability!.end),
      maxDays: _maxDays,
      clothingSize: isClothing ? _size.text : null,
      clothingBrand: isClothing ? _brand.text : null,
      clothingMaterial: isClothing ? _material.text : null,
      clothingFit: isClothing ? _fit.text : null,
      clothingCleaningStatus: isClothing ? _cleaning.text : null,
    );

    setState(() => _saving = true);
    final repo = ref.read(itemsRepositoryProvider);
    final userId = ref.read(currentUserIdProvider).value!;
    try {
      if (_e == null) {
        final id = await repo.createItem(
          ownerId: userId,
          draft: draft,
          newImages: _newPhotos,
        );
        invalidateItemLists(ref);
        if (!mounted) return;
        showSnack(context, 'Your item is now listed!');
        context.pushReplacement('/items/$id');
      } else {
        await repo.updateItem(
          ownerId: userId,
          itemId: _e.id,
          draft: draft,
          keptPaths: _keptPaths,
          removedPaths: _removedPaths,
          newImages: _newPhotos,
        );
        invalidateItemLists(ref);
        if (!mounted) return;
        showSnack(context, 'Listing updated.');
        context.pop();
      }
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _label(String text, {bool optional = false}) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 8),
    child: Text.rich(
      TextSpan(
        text: text,
        style: Theme.of(context).textTheme.titleSmall,
        children: [
          if (optional)
            const TextSpan(
              text: '  optional',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
        ],
      ),
    ),
  );

  String? _amount(
    String? v, {
    required int min,
    required int max,
    required String what,
  }) {
    final n = int.tryParse(v ?? '');
    if (n == null) return 'Enter the $what in won';
    if (n < min) return 'Minimum ${formatWon(min)}';
    if (n > max) return 'Maximum ${formatWon(max)}';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider);
    final isClothing =
        categories.value?.any((c) => c.id == _categoryId && c.isClothing) ??
        false;

    return Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                // ---------- Photos ----------
                _label('Photos ($_photoCount/$_maxPhotos)'),
                SizedBox(
                  height: 92,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      if (_photoCount < _maxPhotos)
                        _AddPhotoTile(
                          onTap: _saving ? null : _addPhotos,
                          hasError: _photoError != null,
                        ),
                      for (final p in _keptPaths)
                        _PhotoTile(
                          child: ItemImage(path: p, categorySlug: ''),
                          onRemove: () => setState(() {
                            _keptPaths.remove(p);
                            _removedPaths.add(p);
                          }),
                        ),
                      for (final b in _newPhotos)
                        _PhotoTile(
                          child: Image.memory(b, fit: BoxFit.cover),
                          onRemove: () => setState(() => _newPhotos.remove(b)),
                        ),
                    ],
                  ),
                ),
                if (_photoError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _photoError!,
                      style: const TextStyle(
                        color: AppColors.danger,
                        fontSize: 12,
                      ),
                    ),
                  ),

                // ---------- Basics ----------
                _label('Item name'),
                TextFormField(
                  key: const Key('listing-title'),
                  controller: _title,
                  textCapitalization: TextCapitalization.sentences,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Canon EOS Camera',
                    counterText: '',
                  ),
                  validator: (v) => (v?.trim().length ?? 0) < 2
                      ? 'Enter the item name'
                      : null,
                ),
                _label('Category'),
                categories.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text(friendlyError(e)),
                  data: (list) => DropdownButtonFormField<String>(
                    key: const Key('listing-category'),
                    initialValue: _categoryId,
                    isExpanded: true,
                    hint: const Text('Choose a category'),
                    items: [
                      for (final c in list)
                        DropdownMenuItem(value: c.id, child: Text(c.name)),
                    ],
                    onChanged: (v) => setState(() => _categoryId = v),
                    validator: (v) => v == null ? 'Choose a category' : null,
                  ),
                ),
                _label('Description', optional: true),
                TextFormField(
                  key: const Key('listing-description'),
                  controller: _description,
                  textCapitalization: TextCapitalization.sentences,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 2000,
                  decoration: const InputDecoration(
                    hintText: 'Camera in good condition.\nIncludes battery and carrying case.',
                    counterText: '',
                  ),
                ),
                _label('Condition'),
                FormField<ItemCondition>(
                  initialValue: _condition,
                  validator: (_) =>
                      _condition == null ? 'Choose the condition' : null,
                  builder: (state) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final c in ItemCondition.values)
                            ChoiceChip(
                              label: Text(c.label),
                              selected: _condition == c,
                              onSelected: (_) {
                                setState(() => _condition = c);
                                state.didChange(c);
                              },
                            ),
                        ],
                      ),
                      if (state.hasError)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            state.errorText!,
                            style: const TextStyle(
                              color: AppColors.danger,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // ---------- Price & deposit ----------
                _label('Borrowing type'),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      label: Text('Free'),
                      icon: Icon(Icons.volunteer_activism_outlined),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text('Paid'),
                      icon: Icon(Icons.payments_outlined),
                    ),
                  ],
                  selected: {_paid},
                  onSelectionChanged: (s) => setState(() => _paid = s.first),
                ),
                if (_paid) ...[
                  const SizedBox(height: 10),
                  TextFormField(
                    key: const Key('listing-price'),
                    controller: _price,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      prefixText: '₩ ',
                      hintText: 'Price per day',
                      suffixText: '/ day',
                    ),
                    validator: (v) => _amount(
                      v,
                      min: 100,
                      max: 1000000,
                      what: 'price per day',
                    ),
                  ),
                ],
                _label('Security deposit'),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('No deposit')),
                    ButtonSegment(value: true, label: Text('Deposit required')),
                  ],
                  selected: {_depositRequired},
                  onSelectionChanged: (s) =>
                      setState(() => _depositRequired = s.first),
                ),
                if (_depositRequired) ...[
                  const SizedBox(height: 10),
                  TextFormField(
                    key: const Key('listing-deposit'),
                    controller: _deposit,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      prefixText: '₩ ',
                      hintText: 'Deposit amount',
                    ),
                    validator: (v) =>
                        _amount(v, min: 1000, max: 5000000, what: 'deposit'),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Paid to you directly at pickup and returned when the item comes back. '
                      'BorrowSafe never holds money.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],

                // ---------- Pickup & availability ----------
                _label('Pickup area'),
                DropdownButtonFormField<String>(
                  key: const Key('listing-pickup'),
                  initialValue: pickupAreas.contains(_pickupArea)
                      ? _pickupArea
                      : null,
                  isExpanded: true,
                  hint: const Text('Approximate campus location'),
                  items: [
                    for (final a in pickupAreas)
                      DropdownMenuItem(value: a, child: Text(a)),
                  ],
                  onChanged: (v) => setState(() => _pickupArea = v),
                  validator: (v) => v == null ? 'Choose a pickup area' : null,
                ),
                _label('Availability'),
                OutlinedButton.icon(
                  key: const Key('listing-dates'),
                  style: OutlinedButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    side: BorderSide(
                      color: _dateError != null
                          ? AppColors.danger
                          : AppColors.border,
                    ),
                  ),
                  onPressed: _pickDates,
                  icon: const Icon(Icons.date_range_rounded),
                  label: Text(
                    _availability == null
                        ? 'Select available dates'
                        : formatDateRange(
                            _availability!.start,
                            _availability!.end,
                          ),
                  ),
                ),
                if (_dateError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _dateError!,
                      style: const TextStyle(
                        color: AppColors.danger,
                        fontSize: 12,
                      ),
                    ),
                  ),
                _label('Maximum borrowing duration'),
                DropdownButtonFormField<int>(
                  initialValue: _maxDayOptions.contains(_maxDays)
                      ? _maxDays
                      : 7,
                  items: [
                    for (final d in _maxDayOptions)
                      DropdownMenuItem(
                        value: d,
                        child: Text('$d ${d == 1 ? 'day' : 'days'}'),
                      ),
                  ],
                  onChanged: (v) => setState(() => _maxDays = v ?? 7),
                ),

                // ---------- Clothing (only for Clothes & Fashion) ----------
                if (isClothing) ...[
                  _label('Clothing details', optional: true),
                  for (final (c, hint) in [
                    (_size, 'Size (e.g. M, 95, 27)'),
                    (_brand, 'Brand'),
                    (_material, 'Material'),
                    (_fit, 'Fit (e.g. Regular, Slim)'),
                    (_cleaning, 'Cleaning status (e.g. Dry-cleaned)'),
                  ]) ...[
                    TextFormField(
                      controller: c,
                      decoration: InputDecoration(hintText: hint),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: FilledButton(
                key: const Key('listing-submit'),
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: AppColors.navy,
                        ),
                      )
                    : Text(_e == null ? 'Publish Listing' : 'Save changes'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddPhotoTile extends StatelessWidget {
  const _AddPhotoTile({required this.onTap, required this.hasError});

  final VoidCallback? onTap;
  final bool hasError;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 10),
    child: Material(
      color: AppColors.surfaceGrey,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: hasError ? AppColors.danger : AppColors.border),
      ),
      child: InkWell(
        key: const Key('listing-add-photo'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: const SizedBox.square(
          dimension: 88,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add_a_photo_outlined, color: AppColors.textSecondary),
              SizedBox(height: 4),
              Text(
                'Add',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.child, required this.onRemove});

  final Widget child;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 10),
    child: Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox.square(dimension: 88, child: child),
        ),
        Positioned(
          top: 2,
          right: 2,
          child: GestureDetector(
            onTap: onRemove,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.black54,
                shape: BoxShape.circle,
              ),
              padding: const EdgeInsets.all(3),
              child: const Icon(
                Icons.close_rounded,
                size: 16,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
