import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../../features/rules/domain/rules_entities.dart';
import '../../features/rules/domain/rules_category.dart';

class TraitsPickerSheet extends StatefulWidget {
  final String playerName;
  final List<RuleEntity> allEntities;
  final List<String> initialSelected;
  final ValueChanged<List<String>> onSave;

  const TraitsPickerSheet({
    super.key,
    required this.playerName,
    required this.allEntities,
    required this.initialSelected,
    required this.onSave,
  });

  static Future<void> show({
    required BuildContext context,
    required String playerName,
    required List<RuleEntity> allEntities,
    required List<String> initialSelected,
    required ValueChanged<List<String>> onSave,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppTheme.sheetAnimationStyle,
      backgroundColor: AppColors.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => TraitsPickerSheet(
        playerName: playerName,
        allEntities: allEntities,
        initialSelected: initialSelected,
        onSave: onSave,
      ),
    );
  }

  @override
  State<TraitsPickerSheet> createState() => _TraitsPickerSheetState();
}

class _TraitsPickerSheetState extends State<TraitsPickerSheet> {
  late final Set<String> _selected;
  final TextEditingController _searchCtrl = TextEditingController();
  String _selectedCategory = 'all';

  @override
  void initState() {
    super.initState();
    _selected = Set<String>.from(widget.initialSelected);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  static const Set<String> _allowedTraitKinds = {
    'class',
    'race',
    'enhancer',
    'faction',
    'mojo',
    'power',
    'style',
    'accent',
    'training',
  };

  List<String> _getAvailableCategories() {
    final kinds = widget.allEntities
        .map((e) => e.kind.toLowerCase().trim())
        .where((k) => _allowedTraitKinds.contains(k))
        .toSet()
        .toList();

    const priority = [
      'class',
      'race',
      'enhancer',
      'faction',
      'mojo',
      'power',
      'style',
      'training',
      'accent',
    ];

    kinds.sort((a, b) {
      final idxA = priority.indexOf(a);
      final idxB = priority.indexOf(b);
      if (idxA != -1 && idxB != -1) return idxA.compareTo(idxB);
      if (idxA != -1) return -1;
      if (idxB != -1) return 1;
      return a.compareTo(b);
    });

    return ['all', ...kinds];
  }

  List<RuleEntity> _getFilteredEntities() {
    final query = _searchCtrl.text.trim().toLowerCase();

    return widget.allEntities.where((e) {
      final kind = e.kind.toLowerCase().trim();
      if (!_allowedTraitKinds.contains(kind)) return false;

      // Category filter
      if (_selectedCategory != 'all' && kind != _selectedCategory) {
        return false;
      }

      // Search query filter
      if (query.isEmpty) return true;

      if (e.title.toLowerCase().contains(query)) return true;
      for (final alias in e.aliases) {
        if (alias.toLowerCase().contains(query)) return true;
      }
      return false;
    }).toList();
  }

  String _getKindTitle(String kind) {
    switch (kind.toLowerCase().trim()) {
      case 'all':
        return 'Все';
      case 'class':
        return 'Классы';
      case 'race':
        return 'Расы';
      case 'enhancer':
        return 'Усилители рас/классов';
      case 'faction':
        return 'Фракции';
      case 'mojo':
        return 'Моджо';
      case 'power':
        return 'Силы';
      case 'style':
        return 'Стили';
      case 'accent':
        return 'Акценты';
      case 'training':
        return 'Подготовка';
      case 'steed':
        return 'Скакуны';
      case 'ship':
        return 'Корабли';
      case 'hireling':
        return 'Наёмники';
      case 'madness':
        return 'Безумие';
      default:
        return RuleCategoryType.fromKind(kind).title;
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _getFilteredEntities();
    final categories = _getAvailableCategories();
    final viewInsets = MediaQuery.of(context).viewInsets;
    final padding = MediaQuery.of(context).padding;
    final bottomSafePadding = viewInsets.bottom > 0
        ? 10.0
        : math.max(16.0, padding.bottom + 12.0);

    final screenSize = MediaQuery.of(context).size;
    final availableHeight = math.max(
      240.0,
      screenSize.height - padding.top - viewInsets.bottom,
    );

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: Container(
        height: math.min(screenSize.height * 0.85, availableHeight),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header Handle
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

            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Классы и свойства: ${widget.playerName}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.close,
                    size: 20,
                    color: AppColors.textMuted,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Scrollable search, filters, selected chips, and lazy list so small viewports
            // with an open keyboard never overflow vertically.
            Expanded(
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Search Bar
                        TextField(
                          controller: _searchCtrl,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            prefixIcon: const Icon(
                              Icons.search,
                              size: 20,
                              color: AppColors.primaryGold,
                            ),
                            suffixIcon: _searchCtrl.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 18),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() {});
                                    },
                                  )
                                : null,
                            hintText:
                                'Поиск (воин, эльф, вампир, мутант, моджо...)',
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Concrete Category Filter Chips
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: categories.map((cat) {
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: _buildCategoryChip(
                                  cat,
                                  _getKindTitle(cat),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Selected traits chips preview (scrollable horizontally so it never shifts the list)
                        AnimatedSize(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: _selected.isNotEmpty
                              ? Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: SizedBox(
                                    height: 38,
                                    child: ListView.separated(
                                      scrollDirection: Axis.horizontal,
                                      itemCount: _selected.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(width: 6),
                                      itemBuilder: (context, idx) {
                                        final t = _selected.elementAt(idx);
                                        return Chip(
                                          label: Text(
                                            t,
                                            style: const TextStyle(
                                              fontSize: 12,
                                            ),
                                          ),
                                          backgroundColor: const Color(
                                            0xFF2C3038,
                                          ),
                                          deleteIcon: const Icon(
                                            Icons.close,
                                            size: 14,
                                          ),
                                          onDeleted: () {
                                            setState(() {
                                              _selected.remove(t);
                                            });
                                          },
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                          ),
                                          materialTapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        );
                                      },
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),

                        const Divider(
                          color: AppColors.darkCardBorder,
                          height: 1,
                        ),
                      ],
                    ),
                  ),
                  if (filtered.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Text(
                          _searchCtrl.text.isNotEmpty
                              ? 'Ничего не найдено по запросу «${_searchCtrl.text}»'
                              : 'Список характеристик пуст',
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    )
                  else
                    SliverList.builder(
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final entity = filtered[i];
                        final isSelected = _selected.contains(entity.title);

                        final hasEpic =
                            entity.epic != null &&
                            entity.epic!.ruleSections.isNotEmpty;

                        return CheckboxListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  entity.title,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                    color: isSelected
                                        ? AppColors.textPrimary
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ),
                              if (hasEpic) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.epicPurple.withValues(
                                      alpha: 0.16,
                                    ),
                                    borderRadius: BorderRadius.circular(5),
                                    border: Border.all(
                                      color: AppColors.epicPurple.withValues(
                                        alpha: 0.45,
                                      ),
                                    ),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.auto_awesome,
                                        size: 10,
                                        color: AppColors.epicPurple,
                                      ),
                                      SizedBox(width: 3),
                                      Text(
                                        'ЭПИК',
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.epicPurple,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                          subtitle: Text(
                            '${_getKindTitle(entity.kind)} • Набор: ${entity.setId}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                          value: isSelected,
                          activeColor: AppColors.primaryGold,
                          checkColor: Colors.black,
                          onChanged: (val) {
                            setState(() {
                              if (val == true) {
                                _selected.add(entity.title);
                              } else {
                                _selected.remove(entity.title);
                              }
                            });
                          },
                        );
                      },
                    ),
                ],
              ),
            ),

            // Safe Bottom Action Bar: Save & Cancel never overlap phone interface
            Container(
              padding: EdgeInsets.only(top: 10, bottom: bottomSafePadding),
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: AppColors.darkCardBorder, width: 1),
                ),
              ),
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_selected.isNotEmpty)
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      onPressed: () {
                        setState(() {
                          _selected.clear();
                        });
                      },
                      child: const Text(
                        'Сбросить',
                        style: TextStyle(
                          color: AppColors.accentCrimson,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(84, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Отмена'),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryGold,
                      foregroundColor: Colors.black,
                      minimumSize: const Size(98, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                    onPressed: () {
                      widget.onSave(_selected.toList());
                      Navigator.of(context).pop();
                    },
                    child: const Text(
                      'Сохранить',
                      style: TextStyle(fontWeight: FontWeight.bold),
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

  Widget _buildCategoryChip(String id, String label) {
    final isCurrent = _selectedCategory == id;
    return FilterChip(
      label: Text(label),
      selected: isCurrent,
      onSelected: (_) {
        setState(() {
          _selectedCategory = id;
        });
      },
      selectedColor: const Color(0xFF383C48),
      backgroundColor: const Color(0xFF22252C),
      labelStyle: TextStyle(
        fontSize: 11,
        color: isCurrent ? AppColors.textPrimary : AppColors.textSecondary,
        fontWeight: isCurrent ? FontWeight.w600 : FontWeight.normal,
      ),
      side: BorderSide(
        color: isCurrent ? AppColors.primaryGold : AppColors.darkCardBorder,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}
