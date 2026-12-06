import 'package:flutter/material.dart';

import 'app_theme.dart';

class PermissionPromptCard extends StatelessWidget {
  const PermissionPromptCard({
    super.key,
    required this.missingPermissions,
    required this.onTurnOn,
    this.compact = false,
  });

  final List<String> missingPermissions;
  final VoidCallback onTurnOn;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 10 : 12),
      decoration: BoxDecoration(
        color: AppTheme.warningOrange.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppTheme.warningOrange.withValues(alpha: 0.32),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.lock_open_rounded,
            size: 18,
            color: AppTheme.warningOrange,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Permissions needed',
                  style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  missingPermissions.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onTurnOn,
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: AppTheme.warningOrange,
            ),
            child: const Text('TURN ON'),
          ),
        ],
      ),
    );
  }
}
