import 'package:flutter/material.dart';
import '../app/constants.dart';

Future<ExpiryDuration?> showExpiryPickerSheet(
  BuildContext context, {
  required ExpiryDuration current,
}) {
  return showModalBottomSheet<ExpiryDuration>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Expiring messages',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                'Both users will see this active setting. It applies to new messages sent after the change.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 12),
              RadioGroup<ExpiryDuration>(
                groupValue: current,
                onChanged: (selected) => Navigator.of(context).pop(selected),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final option in ExpiryDuration.values)
                      RadioListTile<ExpiryDuration>(
                        value: option,
                        contentPadding: EdgeInsets.zero,
                        title: Text(option.label),
                        subtitle: Text(option.description),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Expiry cannot prevent screenshots, screen recordings, notification previews, or copies made before expiry.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
