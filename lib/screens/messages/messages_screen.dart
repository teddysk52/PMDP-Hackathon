import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/providers.dart';
import '../../models/models.dart';
import '../../theme.dart';
import 'compose_message_screen.dart';

class MessagesScreen extends ConsumerStatefulWidget {
  const MessagesScreen({super.key});

  @override
  ConsumerState<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends ConsumerState<MessagesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final messagesAsync = ref.watch(messagesProvider);

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Zprávy z dispečinku'),
        actions: [
          // Simulate sync button
          TextButton.icon(
            onPressed: () async {
              await ref.read(messagesProvider.notifier).simulateSync();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                        '✅ Synchronizace dokončena! Zprávy odeslány a přijaty.'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            icon:
                const Icon(Icons.sync_rounded, size: 20, color: AppTheme.success),
            label: const Text(
              'Sync',
              style: TextStyle(
                color: AppTheme.success,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(
              child: messagesAsync.when(
                data: (messages) {
                  final count =
                      messages.where((m) => m.state == MessageState.inbox).length;
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Přijaté'),
                      if (count > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.danger,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$count',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
                loading: () => const Text('Přijaté'),
                error: (_, __) => const Text('Přijaté'),
              ),
            ),
            Tab(
              child: messagesAsync.when(
                data: (messages) {
                  final count = messages
                      .where((m) => m.state == MessageState.outbox)
                      .length;
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('K odeslání'),
                      if (count > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.accent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$count',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
                loading: () => const Text('K odeslání'),
                error: (_, __) => const Text('K odeslání'),
              ),
            ),
            const Tab(text: 'Odeslané'),
          ],
          labelColor: AppTheme.primary,
          unselectedLabelColor: AppTheme.textSecondary,
          indicatorColor: AppTheme.primary,
        ),
      ),
      body: messagesAsync.when(
        data: (messages) {
          final repo = ref.read(dispatchRepositoryProvider);
          final inbox = repo.getInbox(messages);
          final outbox = repo.getOutbox(messages);
          final sent = repo.getSent(messages);

          return TabBarView(
            controller: _tabController,
            children: [
              _MessageList(messages: inbox, emptyText: 'Žádné přijaté zprávy'),
              _MessageList(
                  messages: outbox, emptyText: 'Žádné zprávy k odeslání'),
              _MessageList(messages: sent, emptyText: 'Žádné odeslané zprávy'),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
      // Compose button
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 0),
        child: FloatingActionButton.extended(
          heroTag: 'compose_msg',
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const ComposeMessageScreen(),
              ),
            );
          },
          backgroundColor: AppTheme.primary,
          icon: const Icon(Icons.edit_rounded),
          label: const Text('Napsat'),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }
}

class _MessageList extends StatelessWidget {
  final List<DispatchMessage> messages;
  final String emptyText;

  const _MessageList({required this.messages, required this.emptyText});

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty) {
      return Center(
        child: Text(
          emptyText,
          style: const TextStyle(
            color: AppTheme.textSecondary,
            fontSize: 16,
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: messages.length,
      itemBuilder: (context, index) {
        return _MessageCard(message: messages[index]);
      },
    );
  }
}

class _MessageCard extends StatelessWidget {
  final DispatchMessage message;

  const _MessageCard({required this.message});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  message.categoryEmoji,
                  style: const TextStyle(fontSize: 18),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: _getCategoryColor(message.category).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    message.categoryLabel,
                    style: TextStyle(
                      color: _getCategoryColor(message.category),
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
                if (message.priority) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.danger,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'PRIORITA',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                Text(
                  _formatTime(message.createdAt),
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              message.body,
              style: const TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  message.senderName,
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (message.stopName != null) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.place_rounded,
                      size: 14, color: AppTheme.textSecondary),
                  const SizedBox(width: 2),
                  Text(
                    message.stopName!,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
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

  String _formatTime(DateTime dt) {
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}
