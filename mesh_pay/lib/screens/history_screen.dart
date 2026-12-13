import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../backend.dart';
import '../theme/neopop_theme.dart';
import '../widgets/neopop_components.dart';

class HistoryScreen extends StatelessWidget {
  final VoidCallback onClose;
  final VoidCallback onPay;
  final ValueChanged<Txn> onPayAgain;

  const HistoryScreen({
    super.key,
    required this.onClose,
    required this.onPay,
    required this.onPayAgain,
  });

  Future<void> _confirmClearAll(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dc) => AlertDialog(
        backgroundColor: NeoPopColors.surfaceHigh,
        shape: const RoundedRectangleBorder(side: BorderSide(color: NeoPopColors.border)),
        title: Text('Clear all transactions?', style: NeoPopType.headlineLarge),
        content: Text(
          "This will delete every completed transaction in your history. This action can't be undone.",
          style: NeoPopType.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dc, false),
            child: Text('Cancel', style: NeoPopType.labelLarge.copyWith(color: NeoPopColors.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dc, true),
            child: Text('Clear all', style: NeoPopType.labelLarge.copyWith(color: NeoPopColors.danger)),
          ),
        ],
      ),
    );
    if (ok == true) B.clearHistory();
  }

  Future<void> _confirmDeleteOne(BuildContext context, Txn t) async {
    final other = B.acc[t.from == B.me ? t.to : t.from]?.upi ?? '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dc) => AlertDialog(
        backgroundColor: NeoPopColors.surfaceHigh,
        shape: const RoundedRectangleBorder(side: BorderSide(color: NeoPopColors.border)),
        title: Text('Delete this transaction?', style: NeoPopType.headlineLarge),
        content: Text("₹${t.amt.toStringAsFixed(0)} ($other). This can't be undone.", style: NeoPopType.bodyMedium),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dc, false),
            child: Text('Cancel', style: NeoPopType.labelLarge.copyWith(color: NeoPopColors.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dc, true),
            child: Text('Delete', style: NeoPopType.labelLarge.copyWith(color: NeoPopColors.danger)),
          ),
        ],
      ),
    );
    if (ok == true) B.deleteTransaction(t.tx);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: B,
        builder: (context, _) {
          final list = B.txns.where((t) => t.from == B.me || t.to == B.me).toList();
          return Scaffold(
            backgroundColor: NeoPopColors.black,
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        CornerIconButton(icon: Icons.arrow_back, onTap: onClose),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Recent', style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.accent)),
                              const SizedBox(height: 2),
                              Text(
                                list.isNotEmpty
                                    ? '${list.length} transaction${list.length == 1 ? '' : 's'}'
                                    : 'no transactions',
                                style: NeoPopType.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        if (list.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              _confirmClearAll(context);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              child: Text('Clear all', style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.danger)),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Expanded(
                      child: list.isEmpty
                          ? _EmptyHistory(onPay: onPay)
                          : ListView.separated(
                              itemCount: list.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 12),
                              itemBuilder: (context, i) {
                                final txn = list[i];
                                if (txn.status == 'PENDING') {
                                  return _TransactionCard(
                                    txn: txn,
                                    onLongPress: () {},
                                    onPayAgain: () {},
                                  );
                                }
                                return Dismissible(
                                  key: ValueKey(txn.tx),
                                  direction: DismissDirection.endToStart,
                                  onDismissed: (_) => B.deleteTransaction(txn.tx),
                                  background: Container(
                                    color: NeoPopColors.surfaceHigh,
                                    padding: const EdgeInsets.symmetric(horizontal: 20),
                                    alignment: Alignment.centerRight,
                                    child: const Icon(Icons.delete, color: NeoPopColors.danger),
                                  ),
                                  child: _TransactionCard(
                                    txn: txn,
                                    onLongPress: () => _confirmDeleteOne(context, txn),
                                    onPayAgain: () => onPayAgain(txn),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
}

class _EmptyHistory extends StatelessWidget {
  final VoidCallback onPay;

  const _EmptyHistory({required this.onPay});

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 10, height: 10, color: NeoPopColors.accent),
            const SizedBox(height: 16),
            Text('no transactions yet', style: NeoPopType.headlineLarge),
            const SizedBox(height: 8),
            Text('your payments will appear here', style: NeoPopType.bodyMedium.copyWith(color: NeoPopColors.textMuted)),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: onPay,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Text('Make a payment', style: NeoPopType.labelLarge.copyWith(color: NeoPopColors.accent)),
              ),
            ),
          ],
        ),
      );
}

class _TransactionCard extends StatefulWidget {
  final Txn txn;
  final VoidCallback onLongPress;
  final VoidCallback onPayAgain;

  const _TransactionCard({
    required this.txn,
    required this.onLongPress,
    required this.onPayAgain,
  });

  @override
  State<_TransactionCard> createState() => _TransactionCardState();
}

class _TransactionCardState extends State<_TransactionCard> {
  bool _expanded = false;

  String _formatTime(DateTime t) {
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.txn;
    final sent = t.from == B.me;
    final other = B.acc[sent ? t.to : t.from]!;
    final statusLabel = switch (t.status) {
      'SUCCESS' => sent ? '✓ paid' : '✓ received',
      'FAILED' => '✕ failed',
      _ => '⏳ pending',
    };
    final statusColor = switch (t.status) {
      'SUCCESS' => sent ? NeoPopColors.accent : NeoPopColors.success,
      'FAILED' => NeoPopColors.danger,
      _ => NeoPopColors.warn,
    };

    return GestureDetector(
      onTap: () => setState(() => _expanded = !_expanded),
      onLongPress: () {
        HapticFeedback.mediumImpact();
        widget.onLongPress();
      },
      child: NeoPopCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(other.upi, style: NeoPopType.mono.copyWith(fontSize: 14)),
                      const SizedBox(height: 4),
                      Text(_formatTime(t.time), style: NeoPopType.bodySmall),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      color: statusColor.withValues(alpha: 0.15),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      child: Text(statusLabel, style: NeoPopType.labelSmall.copyWith(color: statusColor)),
                    ),
                    const SizedBox(height: 4),
                    Text('${sent ? '' : '+'}₹${t.amt.toStringAsFixed(0)}', style: NeoPopType.monoAmount.copyWith(fontSize: 17)),
                  ],
                ),
              ],
            ),
            if (t.memo.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(t.memo, style: NeoPopType.bodySmall.copyWith(color: NeoPopColors.textSecondary)),
            ],
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              child: _expanded
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 12),
                        Container(height: 1, color: NeoPopColors.border),
                        const SizedBox(height: 12),
                        Text('Mesh reply', style: NeoPopType.labelSmall),
                        const SizedBox(height: 6),
                        Text(
                          t.status == 'PENDING' ? 'Travelling through the mesh…' : t.reply,
                          style: NeoPopType.bodyMedium,
                        ),
                        if (sent && t.status != 'PENDING') ...[
                          const SizedBox(height: 14),
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              widget.onPayAgain();
                            },
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: NeoPopColors.accent.withValues(alpha: 0.10),
                                border: Border.all(color: NeoPopColors.accent, width: 1.5),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.replay, size: 16, color: NeoPopColors.accent),
                                  const SizedBox(width: 8),
                                  Text('Pay again', style: NeoPopType.labelLarge.copyWith(color: NeoPopColors.accent)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}
