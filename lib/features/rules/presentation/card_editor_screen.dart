import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:munchkin_companion/core/theme/app_colors.dart';
import 'package:munchkin_companion/core/theme/app_theme.dart';
import 'package:uuid/uuid.dart';

import '../../host_session/application/host_session_controller.dart';
import '../../player_session/application/player_session_controller.dart';
import '../application/card_ocr_service.dart';
import '../application/glossary_service.dart';
import '../application/rules_controller.dart';
import '../application/tesseract_card_ocr_service.dart';
import '../domain/rules_category.dart';
import '../domain/rules_entities.dart';
import '../domain/rules_glossary.dart';
import 'widgets/interactive_rule_text.dart';

class _EditableSection {
  final TextEditingController heading;
  final TextEditingController text;

  _EditableSection({String heading = '', String text = ''})
    : heading = TextEditingController(text: heading),
      text = TextEditingController(text: text);

  void dispose() {
    heading.dispose();
    text.dispose();
  }
}

class CardEditorScreen extends ConsumerStatefulWidget {
  /// Existing entity to edit, or `null` to create a new card (e.g. a missing
  /// Munchkin 2.0 card).
  final RuleEntity? initialEntity;

  /// Default setId when creating a new card.
  final String defaultSetId;

  const CardEditorScreen({
    super.key,
    this.initialEntity,
    this.defaultSetId = 'm2e',
  });

  @override
  ConsumerState<CardEditorScreen> createState() => _CardEditorScreenState();
}

class _CardEditorScreenState extends ConsumerState<CardEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _aliasesCtrl;
  late String _kind;
  late String _setId;

  final List<_EditableSection> _baseSections = [];
  final List<_EditableSection> _epicSections = [];
  final Set<TextEditingController> _previewOpen = {};
  final Set<TextEditingController> _lineBreaksOpen = {};

  bool _isScanning = false;
  bool _isSaving = false;

  bool get _isEditing => widget.initialEntity != null;

  static const List<(String id, String label)> _setOptions = [
    ('m2e', 'Манчкин 2.0'),
    ('core', 'Базовый Манчкин'),
    ('exp2', 'Манчкин 2: Дикий топор'),
    ('exp3', 'Манчкин 3: Клирические ошибки'),
    ('exp4', 'Манчкин 4: Тяга к коняге'),
    ('exp5', 'Манчкин 5: Следопуты'),
    ('exp6', 'Манчкин 6: Подземелья & 6.5'),
    ('exp7', 'Манчкин 7: Двуручный чит'),
    ('exp8', 'Манчкин 8: В хвост и в гриву'),
    ('exp9', 'Манчкин 9: Пранк юрского периода'),
    ('exp10', 'Манчкин 10: Искривляние времени'),
    ('super', 'Супер Манчкин 1 & 2'),
    ('star', 'Звёздный Манчкин'),
    ('bites', 'Вампирский Манчкин'),
    ('apocalypse', 'Манчкин Апокалипсис'),
    ('booty', 'Пиратский Манчкин'),
    ('cthulhu', 'Манчкин Ктулху'),
    ('fu', 'Манчкин Фу'),
    ('good_bad', 'Хороший, плохой, Манчкин'),
    ('zombies', 'Манчкин Зомби'),
    ('pathfinder', 'Манчкин Pathfinder'),
    ('custom', 'Пользовательская карта'),
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.initialEntity;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _aliasesCtrl = TextEditingController(text: e?.aliases.join(', ') ?? '');
    _kind = e?.kind ?? 'class';
    _setId = e?.setId ?? widget.defaultSetId;

    if (e != null && e.ruleSections.isNotEmpty) {
      for (final s in e.ruleSections) {
        _baseSections.add(
          _EditableSection(heading: s.heading ?? '', text: s.text),
        );
      }
    } else {
      _baseSections.add(_EditableSection());
    }

    if (e?.epic != null) {
      for (final s in e!.epic!.ruleSections) {
        _epicSections.add(
          _EditableSection(heading: s.heading ?? '', text: s.text),
        );
      }
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _aliasesCtrl.dispose();
    for (final s in _baseSections) {
      s.dispose();
    }
    for (final s in _epicSections) {
      s.dispose();
    }
    super.dispose();
  }

  Future<String?> _pickImagePath() async {
    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    if (isMobile) {
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        sheetAnimationStyle: AppTheme.sheetAnimationStyle,
        backgroundColor: AppColors.darkSurface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (ctx) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: AppColors.darkCardBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const Text(
                  'Сканировать карту (офлайн OCR)',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(
                    Icons.photo_camera,
                    color: AppColors.primaryGold,
                  ),
                  title: const Text('Сфотографировать камерой'),
                  onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.photo_library,
                    color: AppColors.accentBlue,
                  ),
                  title: const Text('Выбрать из галереи'),
                  onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
                ),
              ],
            ),
          ),
        ),
      );
      if (source == null) return null;
      final picked = await ImagePicker().pickImage(
        source: source,
        imageQuality: 92,
      );
      return picked?.path;
    }

    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return null;
    return files.first.path;
  }

  Future<void> _scanCard({required _EditableSection targetSection}) async {
    if (_isScanning) return;
    final path = await _pickImagePath();
    if (path == null || !mounted) return;

    final previewPath = await TesseractCardOcrService.preparePreview(path);
    if (!mounted) return;

    final options = await showModalBottomSheet<CardOcrOptions>(
      context: context,
      isScrollControlled: true,
      sheetAnimationStyle: AppTheme.sheetAnimationStyle,
      backgroundColor: AppColors.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _OcrCropRotateSheet(previewPath: previewPath),
    );
    if (options == null || !mounted) return;

    setState(() => _isScanning = true);
    try {
      final result = await ref
          .read(cardOcrServiceProvider)
          .scanImage(path, options: options);
      if (!mounted) return;

      if (result.rawText.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Текст не найден. Поверните или обрежьте область с текстом без рисунка.',
            ),
          ),
        );
        return;
      }

      setState(() {
        if (_titleCtrl.text.trim().isEmpty &&
            result.suggestedTitle.isNotEmpty) {
          _titleCtrl.text = result.suggestedTitle;
          targetSection.text.text = result.suggestedBody;
        } else {
          final existing = targetSection.text.text.trim();
          targetSection.text.text = existing.isEmpty
              ? result.rawText
              : '$existing\n${result.rawText}';
        }
        _previewOpen.add(targetSection.text);
        _lineBreaksOpen.add(targetSection.text);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Текст распознан. Проверьте и подправьте при необходимости.',
          ),
        ),
      );
    } on CardOcrException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: AppColors.accentCrimson,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  Future<void> _insertSmartLink(TextEditingController targetCtrl) async {
    final terms = ref.read(glossaryServiceProvider).allTerms
      ..sort((a, b) => a.term.compareTo(b.term));
    final entities = ref.read(allRuleEntitiesProvider);
    final selectedText =
        targetCtrl.selection.isValid && !targetCtrl.selection.isCollapsed
        ? targetCtrl.text.substring(
            targetCtrl.selection.start,
            targetCtrl.selection.end,
          )
        : '';

    final inserted = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      sheetAnimationStyle: AppTheme.sheetAnimationStyle,
      backgroundColor: AppColors.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _SmartLinkPickerSheet(
        terms: terms,
        entities: entities,
        initialLabel: selectedText,
      ),
    );
    if (inserted == null || !mounted) return;

    final text = targetCtrl.text;
    final sel = targetCtrl.selection;
    final start = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
    final end = sel.isValid ? sel.end.clamp(0, text.length) : text.length;
    final updated = text.replaceRange(start, end, inserted);
    targetCtrl.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + inserted.length),
    );
    setState(() => _previewOpen.add(targetCtrl));
  }

  Future<void> _save() async {
    if (_isSaving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isSaving = true);

    try {
      final base = _baseSections
          .map(
            (s) => RuleSection(
              heading: s.heading.text.trim().isEmpty
                  ? null
                  : s.heading.text.trim(),
              text: s.text.text.trim(),
            ),
          )
          .where((s) => s.text.isNotEmpty)
          .toList();

      final epic = _epicSections
          .map(
            (s) => RuleSection(
              heading: s.heading.text.trim().isEmpty
                  ? null
                  : s.heading.text.trim(),
              text: s.text.text.trim(),
            ),
          )
          .where((s) => s.text.isNotEmpty)
          .toList();

      final aliases = _aliasesCtrl.text
          .split(',')
          .map((a) => a.trim())
          .where((a) => a.isNotEmpty)
          .toList();

      final entityId =
          widget.initialEntity?.id ??
          '$_setId.$_kind.${const Uuid().v4().substring(0, 8)}';

      final entity = RuleEntity(
        id: entityId,
        kind: _kind,
        title: _titleCtrl.text.trim(),
        aliases: aliases,
        setId: _setId,
        ruleSections: base,
        epic: epic.isNotEmpty ? EpicProperties(ruleSections: epic) : null,
      );

      final nextRules = await ref
          .read(rulesProvider.notifier)
          .saveEntity(entity);
      final isHosting = ref.read(hostSessionProvider) != null;
      if (isHosting) {
        ref
            .read(hostSessionProvider.notifier)
            .propagateRulesOverrides(
              hash: nextRules.rulesHash,
              overrides: nextRules.overrides.toJson(),
              broadcast: true,
            );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isHosting
                  ? 'Карта сохранена и отправлена всем игрокам.'
                  : 'Карта сохранена локально (хэш обновлён).',
            ),
          ),
        );
        Navigator.of(context).pop(entity);
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _resetToDefault() async {
    final entityId = widget.initialEntity?.id;
    if (entityId == null) return;
    final nextRules = await ref
        .read(rulesProvider.notifier)
        .resetEntity(entityId);
    final isHosting = ref.read(hostSessionProvider) != null;
    if (isHosting) {
      ref
          .read(hostSessionProvider.notifier)
          .propagateRulesOverrides(
            hash: nextRules.rulesHash,
            overrides: nextRules.overrides.toJson(),
            broadcast: true,
          );
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isHosting
                ? 'Карта сброшена к стандарту и обновлена у игроков.'
                : 'Карта сброшена к стандарту.',
          ),
        ),
      );
      Navigator.of(context).pop();
    }
  }

  Widget _buildSyncBanner() {
    final isHost = ref.watch(hostSessionProvider) != null;
    final isClient = ref.watch(clientSessionProvider) != null;

    final (IconData icon, Color color, String text) = isHost
        ? (
            Icons.wifi_tethering,
            AppColors.accentGreen,
            'Вы ведущий: после сохранения карта сразу обновится у всех игроков.',
          )
        : isClient
        ? (
            Icons.info_outline,
            AppColors.secondaryAmber,
            'Вы подключены как игрок: правка сохранится локально (стол синхронизируется с ведущим).',
          )
        : (
            Icons.offline_pin,
            AppColors.primaryGold,
            'Офлайн-режим: правки сохранятся локально и автоматически синхронизируются, когда вы станете ведущим.',
          );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionEditor({
    required _EditableSection section,
    required bool isEpic,
    required VoidCallback? onRemove,
  }) {
    final showPreview = _previewOpen.contains(section.text);
    final showLines = _lineBreaksOpen.contains(section.text);
    final hasNewline = section.text.text.contains('\n');
    final lineCount = section.text.text.isEmpty
        ? 0
        : section.text.text.split('\n').length;
    final accent = isEpic ? AppColors.epicPurple : AppColors.primaryGold;

    return Card(
      color: isEpic ? AppColors.epicCardBg : AppColors.darkCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isEpic
              ? AppColors.epicPurple.withValues(alpha: 0.65)
              : AppColors.darkCardBorder,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: section.heading,
                    decoration: InputDecoration(
                      labelText: isEpic
                          ? 'Заголовок (эпик)'
                          : 'Заголовок способности',
                      isDense: true,
                    ),
                  ),
                ),
                if (onRemove != null) ...[
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Удалить раздел',
                    icon: const Icon(
                      Icons.delete_outline,
                      color: AppColors.accentCrimson,
                    ),
                    onPressed: onRemove,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: section.text,
              maxLines: null,
              minLines: 4,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(height: 1.5, fontSize: 14),
              decoration: const InputDecoration(
                labelText: 'Описание способности',
                hintText: 'Обычный текст автоматически связывается с глоссарием. Можно вставить [[Текст|id]].',
                helperText: '↵ = перенос строки • пустая строка = новый абзац',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: _isScanning
                      ? null
                      : () => _scanCard(targetSection: section),
                  icon: _isScanning
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.document_scanner_outlined, size: 16),
                  label: const Text(
                    'Скан (OCR)',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: () {
                    final text = section.text.text;
                    final sel = section.text.selection;
                    final start = sel.isValid
                        ? sel.start.clamp(0, text.length)
                        : text.length;
                    final end = sel.isValid
                        ? sel.end.clamp(0, text.length)
                        : text.length;
                    final updated = text.replaceRange(start, end, '\n\n');
                    section.text.value = TextEditingValue(
                      text: updated,
                      selection: TextSelection.collapsed(offset: start + 2),
                    );
                    setState(() => _lineBreaksOpen.add(section.text));
                  },
                  icon: const Icon(Icons.keyboard_return, size: 16),
                  label: const Text('Абзац', style: TextStyle(fontSize: 12)),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: () => _insertSmartLink(section.text),
                  icon: Icon(Icons.link, size: 16, color: accent),
                  label: const Text('Ссылка', style: TextStyle(fontSize: 12)),
                ),
                if (hasNewline)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: () {
                      setState(() {
                        if (showLines) {
                          _lineBreaksOpen.remove(section.text);
                        } else {
                          _lineBreaksOpen.add(section.text);
                        }
                      });
                    },
                    icon: const Icon(Icons.wrap_text, size: 16),
                    label: Text(
                      showLines ? 'Скрыть строки' : 'Строки ($lineCount)',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: () {
                    setState(() {
                      if (showPreview) {
                        _previewOpen.remove(section.text);
                      } else {
                        _previewOpen.add(section.text);
                      }
                    });
                  },
                  icon: Icon(
                    showPreview ? Icons.visibility_off : Icons.visibility,
                    size: 16,
                  ),
                  label: Text(
                    showPreview ? 'Скрыть ссылки' : 'Предпросмотр',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
            if (showLines && hasNewline) ...[
              const SizedBox(height: 8),
              _LineBreaksInspector(
                text: section.text.text,
                onChanged: (nextText) {
                  setState(() {
                    section.text.value = TextEditingValue(
                      text: nextText,
                      selection: TextSelection.collapsed(
                        offset: nextText.length,
                      ),
                    );
                  });
                },
                onSplitSections: (suggestedSections) {
                  final list = isEpic ? _epicSections : _baseSections;
                  final idx = list.indexOf(section);
                  if (idx < 0 || suggestedSections.length < 2) return;
                  setState(() {
                    section.heading.text = suggestedSections.first.heading;
                    section.text.text = suggestedSections.first.text;
                    for (var i = 1; i < suggestedSections.length; i++) {
                      final sec = suggestedSections[i];
                      final editable = _EditableSection(
                        heading: sec.heading,
                        text: sec.text,
                      );
                      list.insert(idx + i, editable);
                      _previewOpen.add(editable.text);
                    }
                    _lineBreaksOpen.remove(section.text);
                  });
                },
              ),
            ],
            if (showPreview) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.darkSurface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.darkCardBorder),
                ),
                child: InteractiveRuleText(
                  text: section.text.text,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final overrides = ref.watch(rulesOverridesProvider);
    final hasOverride =
        _isEditing && overrides.hasEntityOverride(widget.initialEntity!.id);

    final effectiveSetItems = [
      ..._setOptions,
      if (!_setOptions.any((s) => s.$1 == _setId)) (_setId, _setId),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Редактировать карту' : 'Новая карта'),
        actions: [
          if (hasOverride)
            IconButton(
              tooltip: 'Сбросить к стандарту',
              icon: const Icon(Icons.restore, color: AppColors.secondaryAmber),
              onPressed: _resetToDefault,
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: const BoxDecoration(
            color: AppColors.darkSurface,
            border: Border(top: BorderSide(color: AppColors.darkCardBorder)),
          ),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _isSaving
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: const Text('Отмена'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _isSaving ? null : _save,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('Сохранить'),
                ),
              ),
            ],
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            _buildSyncBanner(),
            const SizedBox(height: 14),
            TextFormField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Название карты',
                hintText: 'Например: Волшебник (Wizard) 2.0',
              ),
              validator: (val) => (val == null || val.trim().isEmpty)
                  ? 'Введите название карты'
                  : null,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _aliasesCtrl,
              decoration: const InputDecoration(
                labelText: 'Псевдонимы (через запятую)',
                hintText: 'волшебник 2.0, wizard 2.0, маг',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _kind,
                    decoration: const InputDecoration(labelText: 'Категория'),
                    isExpanded: true,
                    items: RuleCategoryType.values
                        .map(
                          (c) => DropdownMenuItem(
                            value: c.id,
                            child: Text(
                              c.title,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _isEditing
                        ? null
                        : (v) {
                            if (v != null) setState(() => _kind = v);
                          },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _setId,
                    decoration: const InputDecoration(labelText: 'Набор'),
                    isExpanded: true,
                    items: effectiveSetItems
                        .map(
                          (s) => DropdownMenuItem(
                            value: s.$1,
                            child: Text(s.$2, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                    onChanged: _isEditing
                        ? null
                        : (v) {
                            if (v != null) setState(() => _setId = v);
                          },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Способности',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    setState(() => _baseSections.add(_EditableSection()));
                  },
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Раздел'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < _baseSections.length; i++)
              _buildSectionEditor(
                section: _baseSections[i],
                isEpic: false,
                onRemove: _baseSections.length > 1
                    ? () {
                        setState(() {
                          final removed = _baseSections.removeAt(i);
                          _previewOpen.remove(removed.text);
                          removed.dispose();
                        });
                      }
                    : null,
              ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Эпические правила',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppColors.epicPurple,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    setState(() => _epicSections.add(_EditableSection()));
                  },
                  icon: const Icon(
                    Icons.auto_awesome,
                    size: 16,
                    color: AppColors.epicPurple,
                  ),
                  label: const Text(
                    'Добавить эпик',
                    style: TextStyle(color: AppColors.epicPurple),
                  ),
                ),
              ],
            ),
            for (var i = 0; i < _epicSections.length; i++)
              _buildSectionEditor(
                section: _epicSections[i],
                isEpic: true,
                onRemove: () {
                  setState(() {
                    final removed = _epicSections.removeAt(i);
                    _previewOpen.remove(removed.text);
                    removed.dispose();
                  });
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _SmartLinkPickerSheet extends StatefulWidget {
  final List<RuleTerm> terms;
  final List<RuleEntity> entities;
  final String initialLabel;

  const _SmartLinkPickerSheet({
    required this.terms,
    required this.entities,
    required this.initialLabel,
  });

  @override
  State<_SmartLinkPickerSheet> createState() => _SmartLinkPickerSheetState();
}

class _SmartLinkPickerSheetState extends State<_SmartLinkPickerSheet> {
  final TextEditingController _queryCtrl = TextEditingController();
  bool _showCards = false;

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _queryCtrl.text.trim().toLowerCase();
    final filteredTerms = widget.terms
        .where((t) => q.isEmpty || t.term.toLowerCase().contains(q))
        .toList();
    final filteredEntities = widget.entities
        .where((e) => q.isEmpty || e.title.toLowerCase().contains(q))
        .toList();

    final maxH = MediaQuery.of(context).size.height * 0.72;
    return SafeArea(
      top: false,
      child: SizedBox(
        height: maxH,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            12 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.darkCardBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const Text(
                'Вставить умную ссылку',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Термин')),
                  ButtonSegment(value: true, label: Text('Карта')),
                ],
                selected: {_showCards},
                onSelectionChanged: (s) => setState(() => _showCards = s.first),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _queryCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search, size: 18),
                  hintText: 'Поиск термина или карты…',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  itemCount: _showCards
                      ? filteredEntities.length
                      : filteredTerms.length,
                  itemBuilder: (ctx, i) {
                    if (_showCards) {
                      final ent = filteredEntities[i];
                      return ListTile(
                        dense: true,
                        leading: const Icon(
                          Icons.style,
                          size: 18,
                          color: AppColors.accentBlue,
                        ),
                        title: Text(ent.title, overflow: TextOverflow.ellipsis),
                        onTap: () {
                          final label = widget.initialLabel.isNotEmpty
                              ? widget.initialLabel
                              : ent.title;
                          Navigator.of(ctx).pop(
                            GlossaryService.formatEntityLink(label, ent.id),
                          );
                        },
                      );
                    }
                    final term = filteredTerms[i];
                    return ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.link,
                        size: 18,
                        color: AppColors.primaryGold,
                      ),
                      title: Text(term.term, overflow: TextOverflow.ellipsis),
                      subtitle: term.englishTerm != null
                          ? Text(term.englishTerm!)
                          : null,
                      onTap: () {
                        final label = widget.initialLabel.isNotEmpty
                            ? widget.initialLabel
                            : term.term;
                        Navigator.of(
                          ctx,
                        ).pop(GlossaryService.formatTermLink(label, term.id));
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OcrCropRotateSheet extends StatefulWidget {
  final String previewPath;

  const _OcrCropRotateSheet({required this.previewPath});

  @override
  State<_OcrCropRotateSheet> createState() => _OcrCropRotateSheetState();
}

class _OcrCropRotateSheetState extends State<_OcrCropRotateSheet> {
  int _quarterTurns = 0;
  RangeValues _vertical = const RangeValues(0.04, 0.58);
  RangeValues _horizontal = const RangeValues(0.12, 0.88);
  bool _mixedEnglish = false;

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.of(context).size.height * 0.86;
    return SafeArea(
      top: false,
      child: SizedBox(
        height: maxH,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: AppColors.darkCardBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Выделите текст карты',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      setState(() => _quarterTurns = (_quarterTurns + 1) % 4);
                    },
                    icon: const Icon(Icons.rotate_right, size: 18),
                    label: const Text('Повернуть'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.darkCardBorder),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Center(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return Stack(
                          fit: StackFit.loose,
                          children: [
                            RotatedBox(
                              quarterTurns: _quarterTurns,
                              child: Image.file(
                                File(widget.previewPath),
                                fit: BoxFit.contain,
                              ),
                            ),
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _CropMaskPainter(
                                  left: _horizontal.start,
                                  top: _vertical.start,
                                  right: _horizontal.end,
                                  bottom: _vertical.end,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Высота (уберите рисунок снизу)',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              RangeSlider(
                values: _vertical,
                min: 0.0,
                max: 1.0,
                onChanged: (v) {
                  if (v.end - v.start >= 0.08) {
                    setState(() => _vertical = v);
                  }
                },
              ),
              const Text(
                'Ширина (уберите рамку по бокам)',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              RangeSlider(
                values: _horizontal,
                min: 0.0,
                max: 1.0,
                onChanged: (v) {
                  if (v.end - v.start >= 0.1) {
                    setState(() => _horizontal = v);
                  }
                },
              ),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  FilterChip(
                    selected: _mixedEnglish,
                    label: const Text('RU + EN'),
                    onSelected: (v) => setState(() => _mixedEnglish = v),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _vertical = const RangeValues(0.0, 1.0);
                        _horizontal = const RangeValues(0.0, 1.0);
                      });
                    },
                    child: const Text('Вся карта'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Отмена'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop(
                          CardOcrOptions(
                            quarterTurns: _quarterTurns,
                            cropLeft: _horizontal.start,
                            cropTop: _vertical.start,
                            cropRight: _horizontal.end,
                            cropBottom: _vertical.end,
                            mixedEnglish: _mixedEnglish,
                          ),
                        );
                      },
                      icon: const Icon(
                        Icons.document_scanner_outlined,
                        size: 18,
                      ),
                      label: const Text('Распознать'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CropMaskPainter extends CustomPainter {
  final double left;
  final double top;
  final double right;
  final double bottom;

  const _CropMaskPainter({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTRB(
      size.width * left,
      size.height * top,
      size.width * right,
      size.height * bottom,
    );
    final maskPaint = Paint()..color = Colors.black.withValues(alpha: 0.58);
    final path = Path()
      ..addRect(Offset.zero & size)
      ..addRect(rect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, maskPaint);

    final borderPaint = Paint()
      ..color = AppColors.primaryGold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRect(rect, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _CropMaskPainter oldDelegate) {
    return oldDelegate.left != left ||
        oldDelegate.top != top ||
        oldDelegate.right != right ||
        oldDelegate.bottom != bottom;
  }
}

/// Visualizes exact raw line breaks produced by OCR (or typed manually) and
/// lets the user merge lines, turn breaks into paragraph breaks, or opt into
/// the smart reflow / section-split suggestion.
class _LineBreaksInspector extends StatelessWidget {
  final String text;
  final ValueChanged<String> onChanged;
  final ValueChanged<List<CardOcrSection>> onSplitSections;

  const _LineBreaksInspector({
    required this.text,
    required this.onChanged,
    required this.onSplitSections,
  });

  @override
  Widget build(BuildContext context) {
    final lines = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    final suggestion = CardOcrSuggestions.suggest(text);
    final canSuggestReflow =
        suggestion.reflowedText.isNotEmpty &&
        suggestion.reflowedText != text.trim();
    final canSplitSections = suggestion.sections.length > 1;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.darkSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.darkCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                'Разбивка строк (${lines.length}):',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  if (canSuggestReflow)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 30),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => onChanged(suggestion.reflowedText),
                      icon: const Icon(
                        Icons.auto_fix_high,
                        size: 14,
                        color: AppColors.primaryGold,
                      ),
                      label: const Text(
                        'Предложить склейку',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ),
                  if (canSplitSections)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 30),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => onSplitSections(suggestion.sections),
                      icon: const Icon(
                        Icons.call_split,
                        size: 14,
                        color: AppColors.accentBlue,
                      ),
                      label: Text(
                        'По разделам (${suggestion.sections.length})',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.accentBlue,
                        ),
                      ),
                    ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 30),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () {
                      final joined = lines
                          .map((l) => l.trim())
                          .where((l) => l.isNotEmpty)
                          .join(' ');
                      onChanged(joined);
                    },
                    child: const Text(
                      'Склеить все',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < lines.length; i++) ...[
            _buildLineRow(lines, i),
            if (i < lines.length - 1) _buildBreakControls(lines, i),
          ],
        ],
      ),
    );
  }

  Widget _buildLineRow(List<String> lines, int i) {
    final line = lines[i];
    final isEmpty = line.trim().isEmpty;
    final hasTrailingBreak = i < lines.length - 1;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: isEmpty
            ? AppColors.primaryGold.withValues(alpha: 0.08)
            : AppColors.darkCard,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isEmpty
              ? AppColors.primaryGold.withValues(alpha: 0.35)
              : AppColors.darkCardBorder,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${i + 1}.',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              isEmpty ? 'пустая строка (новый абзац)' : line,
              style: TextStyle(
                fontSize: 12.5,
                fontStyle: isEmpty ? FontStyle.italic : FontStyle.normal,
                color: isEmpty ? AppColors.primaryGold : AppColors.textPrimary,
              ),
            ),
          ),
          if (hasTrailingBreak) ...[
            const SizedBox(width: 6),
            Text(
              isEmpty ? '↵↵' : '↵',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isEmpty ? AppColors.primaryGold : AppColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBreakControls(List<String> lines, int i) {
    final curEmpty = lines[i].trim().isEmpty;
    final nextEmpty = lines[i + 1].trim().isEmpty;
    if (curEmpty || nextEmpty) return const SizedBox(height: 3);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () {
              final next = List<String>.from(lines);
              next[i] = '${next[i].trimRight()} ${next[i + 1].trimLeft()}'
                  .trim();
              next.removeAt(i + 1);
              onChanged(next.join('\n'));
            },
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                'Склеить',
                style: TextStyle(fontSize: 11, color: AppColors.accentGreen),
              ),
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () {
              final next = List<String>.from(lines);
              next.insert(i + 1, '');
              onChanged(next.join('\n'));
            },
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                '↵↵ Абзац',
                style: TextStyle(fontSize: 11, color: AppColors.primaryGold),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
