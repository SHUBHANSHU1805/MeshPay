import 'package:flutter/material.dart';
import '../backend.dart';
import '../theme/neopop_theme.dart';
import '../widgets/mesh_view.dart';
import '../widgets/neopop_components.dart';

class MeshScreen extends StatelessWidget {
  const MeshScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: B,
        builder: (context, _) => SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const MeshPayWordmark(suffix: 'mesh'),
                const SizedBox(height: 20),
                NeoPopCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const MeshView(),
                      const SizedBox(height: 14),
                      Text(
                        'Rounds: ${B.rounds}  ·  ${B.timer != null ? 'gossip running automatically' : 'idle'}',
                        style: NeoPopType.bodySmall.copyWith(color: NeoPopColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                NeoPopPrimaryButton(
                  text: 'Test tamper attack',
                  leadingIcon: Icons.shield_outlined,
                  onTap: B.attack,
                ),
                const SizedBox(height: 10),
                NeoPopSecondaryButton(
                  text: 'Test duplicate upload',
                  leadingIcon: Icons.content_copy,
                  onTap: B.duplicate,
                ),
                const SizedBox(height: 20),
                Text('EVENT LOG', style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.accent)),
                const SizedBox(height: 8),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: NeoPopColors.surface,
                      border: Border.all(color: NeoPopColors.border),
                    ),
                    padding: const EdgeInsets.all(14),
                    child: B.logs.isEmpty
                        ? Center(
                            child: Text(
                              'No mesh events yet — send an offline payment to watch packets hop.',
                              style: NeoPopType.bodySmall,
                              textAlign: TextAlign.center,
                            ),
                          )
                        : ListView.builder(
                            itemCount: B.logs.length,
                            itemBuilder: (context, idx) => Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                B.logs[idx],
                                style: NeoPopType.mono.copyWith(fontSize: 11, color: NeoPopColors.textSecondary),
                              ),
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
