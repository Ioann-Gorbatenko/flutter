import 'package:flutter/material.dart';

import '../services/library_collections.dart';
import 'library_collection_dialogs.dart';

class LibraryTagsScreen extends StatelessWidget {
  const LibraryTagsScreen({super.key, required this.collections, this.workKey});

  final LibraryCollections collections;
  final String? workKey;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: collections,
    builder:
        (context, _) => Scaffold(
          appBar: AppBar(
            title: Text(workKey == null ? 'Мои теги' : 'Теги произведения'),
            actions: [
              IconButton(
                tooltip: 'Создать тег',
                icon: const Icon(Icons.add),
                onPressed: () => editLibraryTag(context, collections),
              ),
            ],
          ),
          body:
              collections.tags.isEmpty
                  ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Создайте тег, чтобы отметить им произведения.',
                      ),
                    ),
                  )
                  : ListView(
                    children: [
                      for (final tag in collections.tags)
                        ListTile(
                          leading: Icon(
                            Icons.label_outline,
                            color: Color(tag.color),
                          ),
                          title: Text(tag.name),
                          subtitle:
                              workKey == null
                                  ? Text('Произведений: ${tag.works.length}')
                                  : null,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (workKey != null)
                                Checkbox(
                                  value: tag.works.contains(workKey),
                                  semanticLabel: tag.name,
                                  onChanged:
                                      (checked) => saveLibraryChange(
                                        context,
                                        () => collections.setTag(
                                          tag.id,
                                          workKey!,
                                          checked == true,
                                        ),
                                      ),
                                ),
                              PopupMenuButton<String>(
                                tooltip: 'Действия с тегом',
                                onSelected: (action) async {
                                  if (action == 'edit') {
                                    await editLibraryTag(
                                      context,
                                      collections,
                                      tag,
                                    );
                                  } else if (await confirmLibraryAction(
                                        context,
                                        'Удалить тег?',
                                        'Тег будет снят с произведений.',
                                      ) &&
                                      context.mounted) {
                                    await saveLibraryChange(
                                      context,
                                      () => collections.deleteTag(tag.id),
                                    );
                                  }
                                },
                                itemBuilder:
                                    (_) => const [
                                      PopupMenuItem(
                                        value: 'edit',
                                        child: Text('Изменить'),
                                      ),
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Удалить'),
                                      ),
                                    ],
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
        ),
  );
}

typedef TagFilter = ({Set<String> common, Set<String> personal});

Future<TagFilter?> selectLibraryTags(
  BuildContext context,
  LibraryCollections collections,
  List<String> commonTags,
  TagFilter selected,
) {
  final common = {...selected.common};
  final personal = {...selected.personal};
  return showDialog<TagFilter>(
    context: context,
    builder:
        (context) => StatefulBuilder(
          builder:
              (context, update) => ListenableBuilder(
                listenable: collections,
                builder:
                    (context, _) => AlertDialog(
                      scrollable: true,
                      title: const Text('Фильтры по тегам'),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Общие теги',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          if (commonTags.isEmpty)
                            const Text('В каталоге пока нет общих тегов.'),
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final tag in commonTags)
                                FilterChip(
                                  label: Text(tag),
                                  selected: common.contains(tag),
                                  onSelected:
                                      (value) => update(() {
                                        if (value) {
                                          common.add(tag);
                                        } else {
                                          common.remove(tag);
                                        }
                                      }),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Мои теги',
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Управлять моими тегами',
                                icon: const Icon(Icons.settings_outlined),
                                onPressed:
                                    () => Navigator.of(context).push<void>(
                                      MaterialPageRoute(
                                        builder:
                                            (_) => LibraryTagsScreen(
                                              collections: collections,
                                            ),
                                      ),
                                    ),
                              ),
                            ],
                          ),
                          if (collections.tags.isEmpty)
                            const Text('Личных тегов пока нет.'),
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final tag in collections.tags)
                                FilterChip(
                                  avatar: Icon(
                                    Icons.label,
                                    size: 15,
                                    color: Color(tag.color),
                                  ),
                                  label: Text(tag.name),
                                  selected: personal.contains(tag.id),
                                  onSelected:
                                      (value) => update(() {
                                        if (value) {
                                          personal.add(tag.id);
                                        } else {
                                          personal.remove(tag.id);
                                        }
                                      }),
                                ),
                            ],
                          ),
                        ],
                      ),
                      actions: [
                        TextButton(
                          onPressed:
                              () => update(() {
                                common.clear();
                                personal.clear();
                              }),
                          child: const Text('Сбросить'),
                        ),
                        FilledButton(
                          onPressed:
                              () => Navigator.pop(context, (
                                common: common,
                                personal:
                                    personal
                                        .where(
                                          (id) => collections.tag(id) != null,
                                        )
                                        .toSet(),
                              )),
                          child: const Text('Применить'),
                        ),
                      ],
                    ),
              ),
        ),
  );
}
