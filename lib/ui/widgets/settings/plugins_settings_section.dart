import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/plugin_provider.dart';
import '../../screens/addons_manager_page.dart';
import '../../theme/app_tokens.dart';
import '../tv_focusable.dart';

/// Settings entry point for add-ons on mobile and desktop.
///
/// The directory and installed list used to be rendered inline here, which made
/// the Settings page very long and built every add-on row at once. The full
/// management surface now lives on its own page; Settings only shows a compact
/// summary that opens it.
class PluginsSettingsSection extends StatelessWidget {
  const PluginsSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final pluginProvider = Provider.of<PluginProvider?>(context);
    final plugins = pluginProvider?.plugins ?? const [];
    final installed = plugins.length;
    final enabled = plugins.where((p) => p.isEnabled).length;
    final updates = pluginProvider?.addonUpdateCount ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'ADD-ONS',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: tokens.textSecondary,
              letterSpacing: 1.0,
            ),
          ),
        ),
        TvFocusable(
          scaleFactor: 1.02,
          shape: tokens.shapeMd,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const AddonsManagerPage()),
          ),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: tokens.getShapeDecoration(
              color: tokens.surfaceCard,
              radius: tokens.cardRadius,
              side: BorderSide(
                color: tokens.borderSubtle,
                width: AppStroke.border,
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: tokens.getShapeDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.14),
                    radius: tokens.cardRadius * 0.5,
                    side: BorderSide(
                      color: theme.colorScheme.primary.withValues(alpha: 0.35),
                      width: AppStroke.border,
                    ),
                  ),
                  child: Icon(
                    Icons.extension_rounded,
                    color: theme.colorScheme.primary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              'Add-ons & Extensions',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (updates > 0) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: tokens.getShapeDecoration(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.18,
                                ),
                                radius: tokens.cardRadius * 0.3,
                              ),
                              child: Text(
                                '$updates update${updates == 1 ? '' : 's'}',
                                style: TextStyle(
                                  color: theme.colorScheme.primary,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        installed == 0
                            ? 'Browse and install video extensions'
                            : '$installed installed Â· $enabled enabled â€” browse, update and manage',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Icon(
                  Icons.chevron_right_rounded,
                  color: tokens.textSecondary,
                  size: 24,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
