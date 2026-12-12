import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum HelpTopic {
  notes('Ноты', Icons.menu_book_outlined),
  music('Музыка', Icons.library_music_outlined),
  schedule('Расписание', Icons.event_outlined),
  piano('Пианино', Icons.piano_outlined);

  const HelpTopic(this.title, this.icon);

  final String title;
  final IconData icon;
}

class HelpButton extends StatelessWidget {
  const HelpButton(this.topic, {super.key});

  final HelpTopic topic;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.help_outline),
    tooltip: 'Помощь: ${topic.title}',
    onPressed:
        () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => HelpScreen(topic: topic)),
        ),
  );
}

class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key, this.topic, this.onOpenSection});

  final HelpTopic? topic;
  final ValueChanged<HelpTopic>? onOpenSection;

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  late Future<List<_HelpTask>> _tasks = _loadTasks();
  HelpTopic? _filter;
  String _query = '';

  Future<List<_HelpTask>> _loadTasks() async {
    final json = await rootBundle.loadString('assets/categories.json');
    return (jsonDecode(json) as List<dynamic>)
        .map((item) => _HelpTask.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final topic = widget.topic;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(topic?.title ?? 'Помощь по приложению')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: FutureBuilder<List<_HelpTask>>(
            future: _tasks,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: TextButton.icon(
                    onPressed: () => setState(() => _tasks = _loadTasks()),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Не удалось открыть справку. Повторить'),
                  ),
                );
              }
              final tasks = snapshot.data;
              if (tasks == null) {
                return const Center(child: CircularProgressIndicator());
              }
              final selected = topic ?? _filter;
              final words = _normalize(_query).trim().split(RegExp(r'\s+'));
              final visible = tasks.where(
                (task) =>
                    (selected == null || task.topic == selected) &&
                    words.every(task.searchText.contains),
              );
              return ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  if (topic == null) ...[
                    TextField(
                      onChanged: (value) => setState(() => _query = value),
                      textInputAction: TextInputAction.search,
                      decoration: const InputDecoration(
                        labelText: 'Поиск по справке',
                        hintText: 'Например, минус или время сбора',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        ChoiceChip(
                          label: const Text('Все темы'),
                          selected: _filter == null,
                          onSelected: (_) => setState(() => _filter = null),
                        ),
                        for (final section in HelpTopic.values)
                          ChoiceChip(
                            label: Text(section.title),
                            selected: _filter == section,
                            onSelected:
                                (checked) => setState(
                                  () => _filter = checked ? section : null,
                                ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (visible.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        'Ничего не найдено. Попробуйте другое слово или тему.',
                        style: theme.textTheme.bodyLarge,
                      ),
                    ),
                  for (final task in visible)
                    Card(
                      key: ValueKey(task.title),
                      clipBehavior: Clip.antiAlias,
                      child: ExpansionTile(
                        leading: Icon(task.topic.icon),
                        title: Text(task.title),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          16,
                          0,
                          16,
                          12,
                        ),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (
                            var index = 0;
                            index < task.steps.length;
                            index++
                          )
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                '${index + 1}. ${task.steps[index]}',
                                style: theme.textTheme.bodyLarge,
                              ),
                            ),
                          if (widget.onOpenSection != null)
                            TextButton.icon(
                              onPressed:
                                  () => widget.onOpenSection!(task.topic),
                              icon: const Icon(Icons.arrow_forward),
                              label: Text(
                                'Перейти в раздел «${task.topic.title}»',
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

String _normalize(String value) => value.toLowerCase().replaceAll('ё', 'е');

class _HelpTask {
  _HelpTask.fromJson(Map<String, dynamic> json)
    : topic = HelpTopic.values.byName(json['topic'] as String),
      title = json['title'] as String,
      steps = List<String>.from(json['steps'] as List),
      keywords = json['keywords'] as String;

  final HelpTopic topic;
  final String title;
  final List<String> steps;
  final String keywords;

  late final String searchText = _normalize(
    '${topic.title} $title $keywords ${steps.join(' ')}',
  );
}
