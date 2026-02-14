import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/providers.dart';
import '../../models/models.dart';
import '../../theme.dart';

class ComposeMessageScreen extends ConsumerStatefulWidget {
  const ComposeMessageScreen({super.key});

  @override
  ConsumerState<ComposeMessageScreen> createState() =>
      _ComposeMessageScreenState();
}

class _ComposeMessageScreenState extends ConsumerState<ComposeMessageScreen> {
  MessageCategory _selectedCategory = MessageCategory.delay;
  String? _selectedStopId;
  String? _selectedStopName;
  final _bodyController = TextEditingController();

  final _quickStatuses = [
    ('Zpoždění 5 min', MessageCategory.delay),
    ('Zpoždění 10 min', MessageCategory.delay),
    ('Trasa blokována', MessageCategory.blocked),
    ('Potřebuji pomoc', MessageCategory.incident),
    ('Lékařská pohotovost', MessageCategory.medical),
    ('V pořádku', MessageCategory.other),
  ];

  @override
  void dispose() {
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _send(String body, MessageCategory cat) async {
    final driver = ref.read(currentDriverProvider);
    await ref.read(messagesProvider.notifier).sendMessage(
          category: cat,
          body: body,
          stopId: _selectedStopId,
          stopName: _selectedStopName,
          senderName: driver?.name ?? 'Driver',
        );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Zpráva přidána do fronty k odeslání.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stopsAsync = ref.watch(stopsProvider);

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Nová zpráva'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Quick status buttons
          const Text(
            'Rychlý stav (jedno klepnutí)',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _quickStatuses.map((qs) {
              return SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: () => _send(qs.$1, qs.$2),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _getCategoryColor(qs.$2),
                    foregroundColor: Colors.white,
                    textStyle: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  child: Text(qs.$1),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 16),

          // Custom message
          const Text(
            'Vlastní zpráva',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 12),

          // Category selector
          const Text('Kategorie',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: MessageCategory.values.map((cat) {
              final selected = _selectedCategory == cat;
              return ChoiceChip(
                label: Text(cat.name[0].toUpperCase() +
                    cat.name.substring(1)),
                selected: selected,
                onSelected: (val) {
                  setState(() => _selectedCategory = cat);
                },
                selectedColor: AppTheme.primary.withOpacity(0.15),
                labelStyle: TextStyle(
                  color: selected ? AppTheme.primary : AppTheme.textPrimary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          // Location selector
          const Text('Poloha (nepovinné)',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          const SizedBox(height: 8),
          stopsAsync.when(
            data: (stops) {
              return DropdownButtonFormField<String>(
                value: _selectedStopId,
                decoration: InputDecoration(
                  hintText: 'Vyberte zastávku...',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 14),
                ),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Bez polohy'),
                  ),
                  ...stops.map((s) => DropdownMenuItem(
                        value: s.id,
                        child: Text(s.name),
                      )),
                ],
                onChanged: (val) {
                  setState(() {
                    _selectedStopId = val;
                    _selectedStopName =
                        val != null ? stops.firstWhere((s) => s.id == val).name : null;
                  });
                },
              );
            },
            loading: () => const CircularProgressIndicator(),
            error: (_, __) => const Text('Nelze načíst zastávky'),
          ),
          const SizedBox(height: 16),

          // Message body
          const Text('Zpráva',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          const SizedBox(height: 8),
          TextField(
            controller: _bodyController,
            maxLines: 4,
            decoration: InputDecoration(
              hintText: 'Zadejte zprávu...',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 20),

          ElevatedButton.icon(
            onPressed: () {
              if (_bodyController.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Zadejte text zprávy.'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
                return;
              }
              _send(_bodyController.text.trim(), _selectedCategory);
            },
            icon: const Icon(Icons.send_rounded),
            label: const Text('Odeslat'),
          ),
        ],
      ),
    );
  }

  Color _getCategoryColor(MessageCategory cat) {
    switch (cat) {
      case MessageCategory.incident:
        return AppTheme.danger;
      case MessageCategory.delay:
        return AppTheme.accent;
      case MessageCategory.blocked:
        return AppTheme.danger;
      case MessageCategory.medical:
        return Colors.purple;
      case MessageCategory.other:
        return AppTheme.primary;
    }
  }
}
