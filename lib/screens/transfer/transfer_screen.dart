import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/providers.dart';
import '../../models/models.dart';
import '../../repositories/transfer_repository.dart';
import '../../theme.dart';

class TransferScreen extends ConsumerStatefulWidget {
  const TransferScreen({super.key});

  @override
  ConsumerState<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ConsumerState<TransferScreen> {
  PriorityConnection? _selectedConnection;
  int _reportedDelay = 0;
  TransferResult? _result;
  bool _showPolicyEditor = false;

  @override
  Widget build(BuildContext context) {
    final connectionsAsync = ref.watch(priorityConnectionsProvider);
    final policy = ref.watch(transferPolicyProvider);

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Přípojový asistent'),
        actions: [
          IconButton(
            icon: Icon(
              _showPolicyEditor ? Icons.close_rounded : Icons.tune_rounded,
              color: AppTheme.primary,
            ),
            onPressed: () {
              setState(() => _showPolicyEditor = !_showPolicyEditor);
            },
            tooltip: 'Nastavení politiky',
          ),
        ],
      ),
      body: connectionsAsync.when(
        data: (connections) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Policy editor
              if (_showPolicyEditor) ...[
                _PolicyEditor(
                  maxHold: policy.maxHoldMinutes,
                  onChanged: (val) {
                    ref.read(transferPolicyProvider.notifier).setMaxHold(val);
                    // Recompute if we had a result
                    if (_selectedConnection != null) {
                      _compute(policy.maxHoldMinutes);
                    }
                  },
                ),
                const SizedBox(height: 16),
              ],

              // Step 1: Select connection
              const Text(
                '1. Vyberte přípoj',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
              const SizedBox(height: 10),
              ...connections.map((conn) => _ConnectionCard(
                    connection: conn,
                    isSelected: _selectedConnection == conn,
                    onTap: () {
                      setState(() {
                        _selectedConnection = conn;
                        _result = null;
                      });
                    },
                  )),

              if (_selectedConnection != null) ...[
                const SizedBox(height: 20),
                // Step 2: Report delay
                const Text(
                  '2. Nahlásit zpoždění příjezdu',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
                const SizedBox(height: 10),
                _DelaySelector(
                  value: _reportedDelay,
                  onChanged: (val) {
                    setState(() {
                      _reportedDelay = val;
                      _result = null;
                    });
                  },
                ),
                const SizedBox(height: 20),

                // Compute button
                SizedBox(
                  height: 56,
                  child: ElevatedButton.icon(
                    onPressed: () => _compute(policy.maxHoldMinutes),
                    icon: const Icon(Icons.calculate_rounded),
                    label: const Text('Vypočítat rozhodnutí'),
                  ),
                ),
              ],

              if (_result != null) ...[
                const SizedBox(height: 20),
                _DecisionCard(result: _result!),
              ],
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }

  void _compute(int maxHold) {
    if (_selectedConnection == null) return;
    final repo = ref.read(transferRepositoryProvider);
    final result = repo.computeHoldDecision(
      connection: _selectedConnection!,
      feederDelayMinutes: _reportedDelay,
      maxHoldMinutes: maxHold,
    );
    setState(() => _result = result);
  }
}

class _PolicyEditor extends StatelessWidget {
  final int maxHold;
  final ValueChanged<int> onChanged;

  const _PolicyEditor({required this.maxHold, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.tune_rounded, color: AppTheme.primary, size: 20),
                SizedBox(width: 8),
                Text(
                  'Nastavení čekání',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('Max. čekání: ',
                    style: TextStyle(fontSize: 14)),
                const Spacer(),
                ...([3, 5, 7, 10].map((val) => Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: ChoiceChip(
                        label: Text('${val}m'),
                        selected: maxHold == val,
                        onSelected: (sel) {
                          if (sel) onChanged(val);
                        },
                        selectedColor: AppTheme.primary.withOpacity(0.15),
                        labelStyle: TextStyle(
                          fontWeight:
                              maxHold == val ? FontWeight.w700 : FontWeight.w500,
                          color: maxHold == val
                              ? AppTheme.primary
                              : AppTheme.textPrimary,
                        ),
                      ),
                    ))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ConnectionCard extends StatelessWidget {
  final PriorityConnection connection;
  final bool isSelected;
  final VoidCallback onTap;

  const _ConnectionCard({
    required this.connection,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final priorityLabel = connection.priority == 1
        ? 'VYSOKÁ'
        : connection.priority == 2
            ? 'STŘEDNÍ'
            : 'NÍZKÁ';
    final priorityColor = connection.priority == 1
        ? AppTheme.danger
        : connection.priority == 2
            ? AppTheme.accent
            : AppTheme.textSecondary;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: isSelected
            ? const BorderSide(color: AppTheme.primary, width: 2)
            : BorderSide.none,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.place_rounded,
                      size: 16, color: AppTheme.primary),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      connection.hubStopName,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: priorityColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      priorityLabel,
                      style: TextStyle(
                        color: priorityColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Příjezd',
                            style: TextStyle(
                                fontSize: 11,
                                color: AppTheme.textSecondary)),
                        Text(
                          'Linka ${connection.feederLine} @ ${connection.feederArrival}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                        Text(
                          connection.feederDirection,
                          style: const TextStyle(
                              fontSize: 11, color: AppTheme.textSecondary),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(Icons.arrow_forward_rounded,
                        color: AppTheme.primary, size: 20),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Navazuje',
                            style: TextStyle(
                                fontSize: 11,
                                color: AppTheme.textSecondary)),
                        Text(
                          'Linka ${connection.connectingLine} @ ${connection.connectingDeparture}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                        Text(
                          connection.connectingDirection,
                          style: const TextStyle(
                              fontSize: 11, color: AppTheme.textSecondary),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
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

class _DelaySelector extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;

  const _DelaySelector({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Zpoždění příjezdu: $value min',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [0, 2, 5, 8, 10, 15, 20].map((d) {
                final selected = value == d;
                return ChoiceChip(
                  label: Text(d == 0 ? 'Včas' : '+${d}m'),
                  selected: selected,
                  onSelected: (sel) {
                    if (sel) onChanged(d);
                  },
                  selectedColor: AppTheme.primary.withOpacity(0.15),
                  labelStyle: TextStyle(
                    fontWeight:
                        selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? AppTheme.primary
                        : AppTheme.textPrimary,
                    fontSize: 14,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            // Slider for fine control
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: AppTheme.primary,
                thumbColor: AppTheme.primary,
                overlayColor: AppTheme.primary.withOpacity(0.2),
              ),
              child: Slider(
                value: value.toDouble(),
                min: 0,
                max: 30,
                divisions: 30,
                label: '${value}m',
                onChanged: (val) => onChanged(val.round()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DecisionCard extends StatelessWidget {
  final TransferResult result;

  const _DecisionCard({required this.result});

  @override
  Widget build(BuildContext context) {
    Color bgColor;
    Color textColor;
    IconData icon;

    switch (result.decision) {
      case HoldDecision.hold:
        bgColor = AppTheme.success;
        textColor = Colors.white;
        icon = Icons.check_circle_rounded;
        break;
      case HoldDecision.doNotHold:
        bgColor = AppTheme.danger;
        textColor = Colors.white;
        icon = Icons.cancel_rounded;
        break;
      case HoldDecision.askDispatch:
        bgColor = AppTheme.accent;
        textColor = Colors.white;
        icon = Icons.help_rounded;
        break;
    }

    return Card(
      margin: EdgeInsets.zero,
      color: bgColor,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(icon, color: textColor, size: 48),
            const SizedBox(height: 10),
            Text(
              result.decisionLabel,
              style: TextStyle(
                color: textColor,
                fontWeight: FontWeight.w800,
                fontSize: 28,
              ),
            ),
            if (result.recommendedHoldMinutes != null &&
                result.recommendedHoldMinutes! > 0)
              Text(
                'Čekejte ${result.recommendedHoldMinutes} minut',
                style: TextStyle(
                  color: textColor.withOpacity(0.9),
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
            const SizedBox(height: 10),
            Text(
              result.reason,
              style: TextStyle(
                color: textColor.withOpacity(0.9),
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
