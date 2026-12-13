import 'package:flutter/material.dart';
import '../backend.dart';
import '../theme/neopop_theme.dart';

/// Live topology visualizer for the 4-node MeshPay gossip path:
/// Layer A -> Layer B -> Layer C -> Bridge -> Server.
class MeshView extends StatelessWidget {
  final String? highlightTx;

  const MeshView({super.key, this.highlightTx});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: B,
        builder: (context, _) {
          final children = <Widget>[];
          for (var i = 0; i < 4; i++) {
            final hasPacket = highlightTx != null
                ? B.inbox[i].any((p) => p.tx == highlightTx)
                : B.inbox[i].isNotEmpty;
            children.add(
              Column(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 350),
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: hasPacket ? NeoPopColors.accent : NeoPopColors.surface,
                      border: Border.all(
                        color: hasPacket ? NeoPopColors.accent : NeoPopColors.borderStrong,
                        width: 2,
                      ),
                    ),
                    child: Icon(
                      i == 3 ? Icons.router : Icons.smartphone,
                      size: 20,
                      color: hasPacket ? NeoPopColors.black : NeoPopColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(B.nodes[i], style: NeoPopType.labelSmall.copyWith(color: NeoPopColors.textPrimary)),
                  Text('${B.inbox[i].length} pkt', style: NeoPopType.labelSmall.copyWith(fontSize: 10)),
                ],
              ),
            );
            if (i < 3) {
              children.add(
                const Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(top: 22),
                    child: Divider(thickness: 2, color: NeoPopColors.border, height: 2),
                  ),
                ),
              );
            }
          }
          children.add(
            const Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: 22),
                child: Divider(thickness: 2, color: NeoPopColors.textMuted, height: 2),
              ),
            ),
          );
          final settledCount = B.settled.length;
          children.add(
            Column(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: settledCount > 0 ? NeoPopColors.success.withValues(alpha: 0.16) : NeoPopColors.surface,
                    border: Border.all(
                      color: settledCount > 0 ? NeoPopColors.success : NeoPopColors.borderStrong,
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    Icons.cloud_done,
                    size: 20,
                    color: settledCount > 0 ? NeoPopColors.success : NeoPopColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Text('Server', style: NeoPopType.labelSmall.copyWith(color: NeoPopColors.textPrimary)),
                Text('$settledCount ok', style: NeoPopType.labelSmall.copyWith(fontSize: 10)),
              ],
            ),
          );

          return SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 310, maxWidth: 420),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: children),
              ),
            ),
          );
        },
      );
}
