import 'package:flutter/material.dart';

import '../../../src/rust/api.dart' as rust;
import '../../l10n/app_localizations.dart';

class StorageSelfTestDialog extends StatelessWidget {
  const StorageSelfTestDialog({super.key, required this.report});

  final rust.StorageSelfTest report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final passed = report.steps.where((step) => step.passed).length;
    final statusColor = report.passed
        ? const Color(0xFF2FBF71)
        : theme.colorScheme.error;
    return AlertDialog(
      icon: Icon(
        report.passed ? Icons.verified_rounded : Icons.error_outline_rounded,
        color: statusColor,
        size: 34,
      ),
      title: Text(
        report.passed ? 'Storage safety verified' : 'Self-test failed',
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '$passed of ${report.steps.length} checks passed in '
                '${report.durationMs} ms.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              for (final step in report.steps) _StepRow(step: step),
              const SizedBox(height: 12),
              Text(
                'The test creates a temporary audio file, replaces it through '
                'the transactional writer, verifies the bytes and checksum, and '
                'confirms stale writes are rejected. No user file is touched.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton.tonal(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('Close')),
        ),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step});

  final rust.SelfTestStep step;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.35,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            step.passed ? Icons.check_circle_rounded : Icons.cancel_rounded,
            size: 19,
            color: step.passed
                ? const Color(0xFF2FBF71)
                : theme.colorScheme.error,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  step.name,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  step.detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
