import 'package:flutter/material.dart';

import '../services/catalog_pins.dart';
import '../services/library_collections.dart';
import '../services/music_library_repository.dart';
import '../services/user_error_message.dart';

const libraryColors = [
  0xFF6750A4,
  0xFF166B65,
  0xFF9B421E,
  0xFF245A97,
  0xFF8F426E,
];
const libraryFolderIcons = {
  'folder': Icons.folder_outlined,
  'concert': Icons.mic_outlined,
  'rehearsal': Icons.groups_outlined,
  'favorite': Icons.favorite_border,
  'music': Icons.library_music_outlined,
};

Future<bool> confirmLibraryAction(
  BuildContext context,
  String title,
  String body,
) async =>
    await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(title),
            content: Text(body),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Удалить'),
              ),
            ],
          ),
    ) ??
    false;

Future<void> saveLibraryChange(
  BuildContext context,
  Future<void> Function() save,
) async {
  try {
    await save();
  } catch (error) {
    if (context.mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            userErrorMessage(error, 'Не удалось сохранить изменения'),
          ),
        ),
      );
  }
}

Future<void> editLibraryFolder(
  BuildContext context,
  LibraryCollections collections, [
  MusicFolder? folder,
]) async {
  final draft = await _editNameAndColor(
    context,
    title: folder == null ? 'Новая папка' : 'Настроить папку',
    name: folder?.name ?? '',
    color: folder?.color ?? libraryColors.first,
    icon: folder?.icon ?? 'folder',
  );
  if (draft != null && context.mounted) {
    await saveLibraryChange(
      context,
      () => collections.saveFolder(
        draft.name,
        draft.color,
        draft.icon!,
        id: folder?.id,
      ),
    );
  }
}

Future<void> editLibraryTag(
  BuildContext context,
  LibraryCollections collections, [
  UserTag? tag,
]) async {
  final draft = await _editNameAndColor(
    context,
    title: tag == null ? 'Новый тег' : 'Настроить тег',
    name: tag?.name ?? '',
    color: tag?.color ?? libraryColors.first,
  );
  if (draft != null && context.mounted) {
    await saveLibraryChange(
      context,
      () => collections.saveTag(draft.name, draft.color, id: tag?.id),
    );
  }
}

Future<({String name, int color, String? icon})?> _editNameAndColor(
  BuildContext context, {
  required String title,
  required String name,
  required int color,
  String? icon,
}) => showDialog(
  context: context,
  builder:
      (context) => StatefulBuilder(
        builder:
            (context, update) => AlertDialog(
              scrollable: true,
              title: Text(title),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    initialValue: name,
                    maxLength: 80,
                    autofocus: true,
                    onChanged: (value) => update(() => name = value),
                    decoration: const InputDecoration(labelText: 'Название'),
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final (index, option) in libraryColors.indexed)
                        IconButton(
                          tooltip: 'Цвет ${index + 1}',
                          icon: Icon(
                            option == color ? Icons.check_circle : Icons.circle,
                            color: Color(option),
                          ),
                          onPressed: () => update(() => color = option),
                        ),
                    ],
                  ),
                  if (icon != null)
                    Wrap(
                      spacing: 4,
                      children: [
                        for (final entry in libraryFolderIcons.entries)
                          ChoiceChip(
                            label: Icon(
                              entry.value,
                              semanticLabel: switch (entry.key) {
                                'concert' => 'Концерт',
                                'rehearsal' => 'Репетиция',
                                'favorite' => 'Избранное',
                                'music' => 'Музыка',
                                _ => 'Папка',
                              },
                            ),
                            selected: icon == entry.key,
                            onSelected: (_) => update(() => icon = entry.key),
                          ),
                      ],
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed:
                      name.trim().isEmpty
                          ? null
                          : () => Navigator.pop(context, (
                            name: name.trim(),
                            color: color,
                            icon: icon,
                          )),
                  child: const Text('Сохранить'),
                ),
              ],
            ),
      ),
);

Future<List<Map<String, dynamic>>?> pickFolderWorks(
  BuildContext context,
  MusicFolder folder,
  MusicLibraryRepository library,
) {
  final selected = <String, Map<String, dynamic>>{};
  var query = '';
  final options =
      library.items
          .where((item) => !folder.works.contains(CatalogPins.keyFor(item)))
          .toList()
        ..sort((a, b) => library.compare(a, b, LibrarySort.ascending));
  return showDialog(
    context: context,
    builder:
        (context) => StatefulBuilder(
          builder: (context, update) {
            final visible =
                options
                    .where(
                      (item) => MusicLibraryRepository.matches(item, query),
                    )
                    .toList();
            return AlertDialog(
              title: const Text('Добавить произведения'),
              content: SizedBox(
                width: 440,
                height: 360,
                child: Column(
                  children: [
                    TextField(
                      decoration: const InputDecoration(
                        labelText: 'Поиск произведений',
                      ),
                      onChanged: (value) => update(() => query = value),
                    ),
                    Expanded(
                      child:
                          visible.isEmpty
                              ? const Center(
                                child: Text('Нет произведений для добавления'),
                              )
                              : ListView.builder(
                                itemCount: visible.length,
                                itemBuilder: (_, index) {
                                  final item = visible[index];
                                  final key = CatalogPins.keyFor(item);
                                  return CheckboxListTile(
                                    title: Text(
                                      item['title']?.toString() ??
                                          'Без названия',
                                    ),
                                    value: selected.containsKey(key),
                                    onChanged:
                                        (checked) => update(() {
                                          if (checked == true) {
                                            selected[key] = item;
                                          } else {
                                            selected.remove(key);
                                          }
                                        }),
                                  );
                                },
                              ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed:
                      selected.isEmpty
                          ? null
                          : () =>
                              Navigator.pop(context, selected.values.toList()),
                  child: Text('Добавить (${selected.length})'),
                ),
              ],
            );
          },
        ),
  );
}
