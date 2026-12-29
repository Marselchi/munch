import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:munchkin_companion/core/theme/app_colors.dart';
import 'package:munchkin_companion/core/widgets/empty_state.dart';

import '../../host_session/application/host_session_controller.dart';
import '../application/rules_controller.dart';
import '../data/pack_registry.dart';

class RulesSettingsScreen extends ConsumerStatefulWidget {
  const RulesSettingsScreen({super.key});

  @override
  ConsumerState<RulesSettingsScreen> createState() =>
      _RulesSettingsScreenState();
}

class _RulesSettingsScreenState extends ConsumerState<RulesSettingsScreen> {
  List<InstalledPackInfo> _packs = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadPacks();
  }

  Future<void> _loadPacks() async {
    setState(() => _isLoading = true);
    final list = await PackRegistry.getInstalledPacksList();
    if (mounted) {
      setState(() {
        _packs = list;
        _isLoading = false;
      });
    }
  }

  Future<void> _importFromFile() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );

      if (files.isNotEmpty && files.first.path != null) {
        final content = await File(files.first.path!).readAsString();

        await ref.read(rulesProvider.notifier).importPack(content);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Пакет правил успешно импортирован!')),
          );
        }
        await _loadPacks();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка импорта: $e'),
            backgroundColor: AppColors.accentCrimson,
          ),
        );
      }
    }
  }

  void _showPasteJsonDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.darkSurface,
        title: const Text('Вставить JSON пакета'),
        content: SizedBox(
          width: double.maxFinite,
          child: TextField(
            controller: controller,
            maxLines: 10,
            decoration: const InputDecoration(
              hintText: 'Вставьте содержимое JSON пакета правил…',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () async {
              final text = controller.text.trim();
              if (text.isEmpty) return;
              Navigator.of(ctx).pop();
              try {
                await ref.read(rulesProvider.notifier).importPack(text);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Пакет успешно импортирован!'),
                    ),
                  );
                }
                await _loadPacks();
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Ошибка импорта: $e'),
                      backgroundColor: AppColors.accentCrimson,
                    ),
                  );
                }
              }
            },
            child: const Text('Импортировать'),
          ),
        ],
      ),
    );
  }

  Future<void> _deletePack(String contentId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.darkSurface,
        title: const Text('Удалить пакет?'),
        content: Text('Вы действительно хотите удалить пакет "$contentId"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentCrimson,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(rulesProvider.notifier).removePack(contentId);
      await _loadPacks();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Пакет удален.')));
      }
    }
  }

  Future<void> _resetAllCardEdits() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.darkSurface,
        title: const Text('Сбросить все правки карт?'),
        content: const Text(
          'Все отредактированные и добавленные вручную карты будут удалены, '
          'и справочник вернётся к встроенной версии.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentCrimson,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Сбросить'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    final next = await ref.read(rulesProvider.notifier).resetAllOverrides();
    if (ref.read(hostSessionProvider) != null) {
      ref
          .read(hostSessionProvider.notifier)
          .propagateRulesOverrides(
            hash: next.rulesHash,
            overrides: next.overrides.toJson(),
            broadcast: true,
          );
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Правки карт сброшены к стандарту.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final rulesState = ref.watch(rulesProvider);
    final shortHash = rulesState.rulesHash.length >= 12
        ? rulesState.rulesHash.substring(0, 12)
        : rulesState.rulesHash;
    final editsCount = rulesState.overrides.totalCount;

    return Scaffold(
      appBar: AppBar(title: const Text('Пакеты правил')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _packs.isEmpty
          ? EmptyState(
              icon: Icons.library_books,
              title: 'Нет установленных пакетов',
              action: ElevatedButton.icon(
                onPressed: _importFromFile,
                icon: const Icon(Icons.file_upload),
                label: const Text('Импортировать JSON'),
              ),
            )
          : ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.tag,
                              size: 18,
                              color: AppColors.primaryGold,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Хэш карт: ${shortHash.isEmpty ? "—" : shortHash}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            if (editsCount > 0)
                              TextButton.icon(
                                onPressed: _resetAllCardEdits,
                                icon: const Icon(
                                  Icons.restore,
                                  size: 16,
                                  color: AppColors.accentCrimson,
                                ),
                                label: const Text(
                                  'Сбросить',
                                  style: TextStyle(
                                    color: AppColors.accentCrimson,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          editsCount == 0
                              ? 'Встроенные тексты без локальных правок.'
                              : 'Локальных правок/новых карт: $editsCount. Автоматически синхронизируется с игроками при входе и изменении ведущим.',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                ..._packs.map((pack) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: pack.isBundled
                                  ? AppColors.primaryGold.withValues(
                                      alpha: 0.15,
                                    )
                                  : AppColors.accentBlue.withValues(
                                      alpha: 0.15,
                                    ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              pack.isBundled ? Icons.verified : Icons.extension,
                              color: pack.isBundled
                                  ? AppColors.primaryGold
                                  : AppColors.accentBlue,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        pack.title,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.textPrimary,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'v${pack.contentVersion}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${pack.entityCount} сущностей • ${pack.ruleBlockCount} статей правил'
                                  '${pack.isBundled ? " • Встроенный" : " • Пользовательский"}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!pack.isBundled)
                            IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                color: AppColors.accentCrimson,
                              ),
                              onPressed: () => _deletePack(pack.contentId),
                            ),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _importFromFile,
                        icon: const Icon(Icons.file_upload),
                        label: const Text('Файл JSON'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _showPasteJsonDialog,
                        icon: const Icon(Icons.paste),
                        label: const Text('Вставить текст'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}
