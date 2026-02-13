import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../providers/providers.dart';
import '../../models/models.dart';
import '../../theme.dart';
import 'passenger_display_screen.dart';

class PassengerScreen extends ConsumerStatefulWidget {
  const PassengerScreen({super.key});

  @override
  ConsumerState<PassengerScreen> createState() => _PassengerScreenState();
}

class _PassengerScreenState extends ConsumerState<PassengerScreen> {
  Map<String, String> _variables = {};
  String? _previewContent;

  @override
  Widget build(BuildContext context) {
    final announcements = ref.watch(announcementsProvider);
    final stopsAsync = ref.watch(stopsProvider);

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Komunikace s cestujícími'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Rychlá hlášení',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 10),
          ...kAnnouncementTemplates.map(
            (tpl) => _TemplateCard(
              template: tpl,
              stopsAsync: stopsAsync,
              onPublish: (content) => _publish(tpl.id, content),
              onPreview: (content) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        PassengerDisplayScreen(content: content),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 12),
          const Text(
            'Historie hlášení',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 10),
          if (announcements.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Žádná hlášení dosud nebyla publikována.',
                style: TextStyle(color: AppTheme.textSecondary),
              ),
            ),
          ...announcements.map((ann) => _AnnouncementHistoryCard(
                announcement: ann,
                onDisplay: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          PassengerDisplayScreen(content: ann.content),
                    ),
                  );
                },
              )),
        ],
      ),
    );
  }

  Future<void> _publish(String templateId, String content) async {
    await ref.read(announcementsProvider.notifier).publish(
          templateId: templateId,
          content: content,
        );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ Hlášení publikováno!'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}

class _TemplateCard extends StatefulWidget {
  final AnnouncementTemplate template;
  final AsyncValue<List<Stop>> stopsAsync;
  final ValueChanged<String> onPublish;
  final ValueChanged<String> onPreview;

  const _TemplateCard({
    required this.template,
    required this.stopsAsync,
    required this.onPublish,
    required this.onPreview,
  });

  @override
  State<_TemplateCard> createState() => _TemplateCardState();
}

class _TemplateCardState extends State<_TemplateCard> {
  bool _expanded = false;
  final Map<String, String> _vars = {};
  final _customController = TextEditingController();

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  String _buildContent() {
    if (widget.template.id == 'custom') {
      return _customController.text.isNotEmpty
          ? _customController.text
          : widget.template.template;
    }
    String result = widget.template.template;
    for (final entry in _vars.entries) {
      result = result.replaceAll('{${entry.key}}', entry.value);
    }
    // Replace remaining unfilled variables with placeholder
    result = result.replaceAll(RegExp(r'\{(\w+)\}'), '___');
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final hasVars = widget.template.variables.isNotEmpty;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          InkWell(
            onTap: () {
              if (hasVars) {
                setState(() => _expanded = !_expanded);
              } else {
                // Direct publish for no-variable templates
                final content = _buildContent();
                widget.onPublish(content);
              }
            },
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Text(widget.template.icon,
                      style: const TextStyle(fontSize: 24)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.template.label,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.template.template,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (hasVars)
                    Icon(
                      _expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      color: AppTheme.primary,
                    )
                  else
                    const Icon(Icons.send_rounded,
                        color: AppTheme.primary, size: 20),
                ],
              ),
            ),
          ),
          if (_expanded && hasVars) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...widget.template.variables.map((v) {
                    if (v == 'stop') {
                      return _StopVariableSelector(
                        stopsAsync: widget.stopsAsync,
                        value: _vars['stop'],
                        onChanged: (val) =>
                            setState(() => _vars['stop'] = val),
                      );
                    } else if (v == 'line') {
                      return _ChipSelector(
                        label: 'Line',
                        options: ['4', '16', '29'],
                        value: _vars['line'],
                        onChanged: (val) =>
                            setState(() => _vars['line'] = val),
                      );
                    } else if (v == 'minutes') {
                      return _ChipSelector(
                        label: 'Minutes',
                        options: ['5', '10', '15', '20', '30'],
                        value: _vars['minutes'],
                        onChanged: (val) =>
                            setState(() => _vars['minutes'] = val),
                      );
                    } else if (v == 'message') {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextField(
                          controller: _customController,
                          maxLines: 3,
                          decoration: InputDecoration(
                            hintText: 'Zadejte vlastní hlášení...',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  }),
                  // Preview
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _buildContent(),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              widget.onPreview(_buildContent()),
                          icon: const Icon(Icons.preview_rounded, size: 18),
                          label: const Text('Zobrazit'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () =>
                              widget.onPublish(_buildContent()),
                          icon: const Icon(Icons.send_rounded, size: 18),
                          label: const Text('Publikovat'),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StopVariableSelector extends StatelessWidget {
  final AsyncValue<List<Stop>> stopsAsync;
  final String? value;
  final ValueChanged<String> onChanged;

  const _StopVariableSelector({
    required this.stopsAsync,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Zastávka',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          const SizedBox(height: 6),
          stopsAsync.when(
            data: (stops) {
              return SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: stops.map((s) {
                    final selected = value == s.name;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(s.name),
                        selected: selected,
                        onSelected: (sel) {
                          if (sel) onChanged(s.name);
                        },
                        labelStyle: TextStyle(
                          fontSize: 12,
                          color: selected ? AppTheme.primary : null,
                        ),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize:
                            MaterialTapTargetSize.shrinkWrap,
                      ),
                    );
                  }).toList(),
                ),
              );
            },
            loading: () => const SizedBox(
                height: 40, child: CircularProgressIndicator()),
            error: (_, __) => const Text('Nelze načíst zastávky'),
          ),
        ],
      ),
    );
  }
}

class _ChipSelector extends StatelessWidget {
  final String label;
  final List<String> options;
  final String? value;
  final ValueChanged<String> onChanged;

  const _ChipSelector({
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style:
                  const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: options.map((opt) {
              final selected = value == opt;
              return ChoiceChip(
                label: Text(opt),
                selected: selected,
                onSelected: (sel) {
                  if (sel) onChanged(opt);
                },
                visualDensity: VisualDensity.compact,
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _AnnouncementHistoryCard extends StatelessWidget {
  final PassengerAnnouncement announcement;
  final VoidCallback onDisplay;

  const _AnnouncementHistoryCard({
    required this.announcement,
    required this.onDisplay,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onDisplay,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      announcement.content,
                      style: const TextStyle(fontSize: 14),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${announcement.createdAt.hour.toString().padLeft(2, '0')}:${announcement.createdAt.minute.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.tv_rounded,
                  color: AppTheme.primary, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
