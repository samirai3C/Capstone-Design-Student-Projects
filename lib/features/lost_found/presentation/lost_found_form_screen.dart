import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/theme.dart';
import '../../../core/constants/campus.dart';
import '../../../core/errors/friendly_error.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/lost_found_repository.dart';
import '../providers/lost_found_providers.dart';

/// "Post" form for a lost or found item.
class LostFoundFormScreen extends ConsumerStatefulWidget {
  const LostFoundFormScreen({super.key, this.initialKind = LostFoundKind.lost});

  final LostFoundKind initialKind;

  @override
  ConsumerState<LostFoundFormScreen> createState() =>
      _LostFoundFormScreenState();
}

class _LostFoundFormScreenState extends ConsumerState<LostFoundFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _location = TextEditingController();
  final _description = TextEditingController();
  final _secret = TextEditingController();
  late LostFoundKind _kind = widget.initialKind;
  LostFoundCategory? _category;
  DateTime _date = kstToday();
  Uint8List? _photo;
  bool _saving = false;

  bool get _found => _kind == LostFoundKind.found;

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _description.dispose();
    _secret.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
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
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 80,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (mounted) setState(() => _photo = bytes);
    } catch (e) {
      if (mounted) {
        showSnack(context, 'Could not add photo: ${friendlyError(e)}');
      }
    }
  }

  Future<void> _pickDate() async {
    final today = kstToday();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: today.subtract(const Duration(days: 365)),
      lastDate: today,
      helpText: _found ? 'When did you find it?' : 'When did you lose it?',
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final userId = ref.read(currentUserIdProvider).value;
    if (userId == null) return;
    setState(() => _saving = true);
    try {
      final id = await ref
          .read(lostFoundRepositoryProvider)
          .create(
            userId,
            LostFoundDraft(
              kind: _kind,
              category: _category!,
              title: _title.text,
              description: _description.text,
              location: _location.text,
              happenedOn: _date,
              photo: _photo,
              secretDetail: _found ? _secret.text : null,
            ),
          );
      if (!mounted) return;
      refreshLostFound(ref);
      showSnack(context, 'Your post is live.');
      context.pushReplacement('/lost-found/$id');
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showSnack(context, friendlyError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleSmall;
    return Scaffold(
      appBar: AppBar(
        title: Text(_found ? 'Post a found item' : 'Post a lost item'),
      ),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            SegmentedButton<LostFoundKind>(
              key: const Key('lf-form-kind'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: LostFoundKind.lost,
                  label: Text('I lost something'),
                ),
                ButtonSegment(
                  value: LostFoundKind.found,
                  label: Text('I found something'),
                ),
              ],
              selected: {_kind},
              onSelectionChanged: (s) => setState(() => _kind = s.first),
            ),
            const SizedBox(height: 20),
            Text('Photo (optional)', style: titleStyle),
            const SizedBox(height: 8),
            _PhotoPicker(
              photo: _photo,
              onPick: _pickPhoto,
              onRemove: () => setState(() => _photo = null),
            ),
            if (_found) ...[
              const SizedBox(height: 6),
              const Text(
                'Tip: don\'t show details that only the owner would know, '
                'like the inside of a wallet or a lock screen.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
            const SizedBox(height: 20),
            Text('Category', style: titleStyle),
            const SizedBox(height: 8),
            DropdownButtonFormField<LostFoundCategory>(
              key: const Key('lf-form-category'),
              initialValue: _category,
              isExpanded: true,
              hint: const Text('Choose a category'),
              items: [
                for (final c in LostFoundCategory.values)
                  DropdownMenuItem(
                    value: c,
                    child: Row(
                      children: [
                        Icon(c.icon, size: 20, color: AppColors.navy),
                        const SizedBox(width: 10),
                        Text(c.label),
                      ],
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _category = v),
              validator: (v) => v == null ? 'Choose a category' : null,
            ),
            const SizedBox(height: 20),
            Text('What is it?', style: titleStyle),
            const SizedBox(height: 8),
            TextFormField(
              key: const Key('lf-form-title'),
              controller: _title,
              maxLength: 80,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'e.g. Black AirPods case',
                counterText: '',
              ),
              validator: (v) => (v?.trim().length ?? 0) < 3
                  ? 'Please enter at least 3 characters'
                  : null,
            ),
            const SizedBox(height: 20),
            Text(
              _found ? 'Where did you find it?' : 'Where did you lose it?',
              style: titleStyle,
            ),
            const SizedBox(height: 8),
            TextFormField(
              key: const Key('lf-form-location'),
              controller: _location,
              maxLength: 120,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'e.g. Central Library, 2nd floor',
                counterText: '',
              ),
              validator: (v) =>
                  (v?.trim().length ?? 0) < 2 ? 'Please enter a place' : null,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final area in pickupAreas.where((a) => a != 'Other'))
                  ActionChip(
                    label: Text(area, style: const TextStyle(fontSize: 12.5)),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => _location.text = area),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              _found ? 'When did you find it?' : 'When did you lose it?',
              style: titleStyle,
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('lf-form-date'),
              onPressed: _pickDate,
              icon: const Icon(Icons.event_outlined),
              label: Text(
                _date == kstToday() ? 'Today' : formatShortDate(_date),
              ),
            ),
            const SizedBox(height: 20),
            Text('Description (optional)', style: titleStyle),
            const SizedBox(height: 8),
            TextFormField(
              key: const Key('lf-form-description'),
              controller: _description,
              minLines: 3,
              maxLines: 6,
              maxLength: 1000,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: _found
                    ? 'Colour, brand, where you left it (e.g. handed to the library desk)…'
                    : 'Colour, brand, stickers, anything that helps recognise it…',
                counterText: '',
              ),
            ),
            if (_found) ...[
              const SizedBox(height: 20),
              Text('Hidden detail (optional)', style: titleStyle),
              const SizedBox(height: 8),
              TextFormField(
                key: const Key('lf-form-secret'),
                controller: _secret,
                maxLength: 200,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'e.g. Has a cat sticker inside',
                  prefixIcon: Icon(Icons.lock_outline_rounded),
                  counterText: '',
                ),
                validator: (v) {
                  final t = v?.trim() ?? '';
                  return t.isNotEmpty && t.length < 2 ? 'Too short' : null;
                },
              ),
              const SizedBox(height: 6),
              const Text(
                'Only you can see this. Compare it with what people write when '
                'they claim the item, so you give it to the real owner.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
            const SizedBox(height: 28),
            FilledButton(
              key: const Key('lf-form-submit'),
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.navy,
                      ),
                    )
                  : const Text('Post'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoPicker extends StatelessWidget {
  const _PhotoPicker({
    required this.photo,
    required this.onPick,
    required this.onRemove,
  });

  final Uint8List? photo;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    if (photo == null) {
      return InkWell(
        onTap: onPick,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 120,
          decoration: BoxDecoration(
            color: AppColors.surfaceGrey,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add_a_photo_outlined, color: AppColors.textSecondary),
              SizedBox(height: 6),
              Text(
                'Add a photo',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      );
    }
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.memory(
            photo!,
            height: 180,
            width: double.infinity,
            fit: BoxFit.cover,
            cacheWidth: 1000,
          ),
        ),
        Positioned(
          top: 8,
          right: 8,
          child: IconButton.filledTonal(
            tooltip: 'Remove photo',
            onPressed: onRemove,
            icon: const Icon(Icons.close_rounded),
          ),
        ),
      ],
    );
  }
}
