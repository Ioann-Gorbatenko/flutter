import 'package:flutter/material.dart';

import '../services/catalog_pins.dart';

Future<void> toggleCatalogPin(
  BuildContext context,
  Map<String, dynamic> item,
) async {
  final before = CatalogPins.isPinned(item);
  try {
    await CatalogPins.toggle(item);
    if (!context.mounted || CatalogPins.isPinned(item) == before) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            before ? 'Произведение откреплено' : 'Произведение закреплено',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  } catch (error) {
    debugPrint('Could not save library pin: $error');
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Не удалось сохранить закрепление. Попробуйте ещё раз.'),
      ),
    );
  }
}

class CatalogPinMark extends StatelessWidget {
  const CatalogPinMark({super.key});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Закреплено',
    child: Icon(
      Icons.push_pin_outlined,
      size: 16,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}

class OfflineMark extends StatelessWidget {
  const OfflineMark(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Icon(
      Icons.download_done_outlined,
      size: 16,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}

class CatalogPinnedHeader extends StatelessWidget {
  const CatalogPinnedHeader({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
    child: Semantics(
      header: true,
      child: Text(
        'Мои произведения',
        style: Theme.of(context).textTheme.titleSmall,
      ),
    ),
  );
}
