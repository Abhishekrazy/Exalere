import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/app_provider.dart';
import '../../theme/app_themes.dart';
import '../app_button.dart';
import '../app_surface.dart';
import '../tv_focusable.dart';

class AppearanceSettingsSection extends StatelessWidget {
  const AppearanceSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final tokens = context.tokens;

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Theme Mode',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Choose between pure solid dark mode, light mode, or follow your device system theme',
            style: TextStyle(fontSize: 12, color: tokens.textSecondary),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _buildThemeModeChip(
                context,
                title: 'Follow System',
                icon: Icons.brightness_auto_rounded,
                isSelected: app.currentThemeIndex == 0,
                onTap: () => app.setThemeIndex(0),
              ),
              _buildThemeModeChip(
                context,
                title: 'Dark Mode',
                icon: Icons.dark_mode_rounded,
                isSelected: app.currentThemeIndex == 1,
                onTap: () => app.setThemeIndex(1),
              ),
              _buildThemeModeChip(
                context,
                title: 'Light Mode',
                icon: Icons.light_mode_rounded,
                isSelected: app.currentThemeIndex == 2,
                onTap: () => app.setThemeIndex(2),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'Accent Color',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Pick the highlight color used for buttons, focus rings, tabs and selections. '
            'Active: ${AppAccentPalette.nameAt(app.accentColorIndex)}',
            style: TextStyle(fontSize: 12, color: tokens.textSecondary),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: List.generate(AppAccentPalette.count, (i) {
              final isSelected = i == app.accentColorIndex;
              final color = AppAccentPalette.colorAt(
                i,
                Theme.of(context).brightness,
              );
              return Tooltip(
                message: AppAccentPalette.nameAt(i),
                child: TvFocusable(
                  shape: const CircleBorder(),
                  scaleFactor: 1.08,
                  onTap: () => app.setAccentColorIndex(i),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color,
                      border: Border.all(
                        color: isSelected
                            ? tokens.textPrimary
                            : tokens.borderSubtle,
                        width: isSelected ? AppStroke.focus : AppStroke.border,
                      ),
                    ),
                    child: isSelected
                        ? Icon(
                            Icons.check_rounded,
                            size: 20,
                            color: tokens.canvasBackground,
                          )
                        : null,
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 20),
          Divider(height: 1, color: tokens.borderSubtle),
          const SizedBox(height: 16),

          // Corner Geometry Section
          Text(
            'Corner Geometry Style',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Globally controls card, surface, and button corners across the application',
            style: TextStyle(fontSize: 12, color: tokens.textSecondary),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _buildCornerOption(
                context,
                label: 'Rounded',
                icon: Icons.rounded_corner_rounded,
                style: CornerStyle.rounded,
                isSelected: app.cornerStyle == CornerStyle.rounded,
                onTap: () => app.setCornerStyle(CornerStyle.rounded),
              ),
              const SizedBox(width: 8),
              _buildCornerOption(
                context,
                label: 'Sharp (90°)',
                icon: Icons.square_outlined,
                style: CornerStyle.sharp,
                isSelected: app.cornerStyle == CornerStyle.sharp,
                onTap: () => app.setCornerStyle(CornerStyle.sharp),
              ),
              const SizedBox(width: 8),
              _buildCornerOption(
                context,
                label: 'Cut (Bevel)',
                icon: Icons.hexagon_outlined,
                style: CornerStyle.cut,
                isSelected: app.cornerStyle == CornerStyle.cut,
                onTap: () => app.setCornerStyle(CornerStyle.cut),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Divider(height: 1, color: tokens.borderSubtle),
          const SizedBox(height: 16),

          // Surface Morphism Effect Section
          Text(
            'Card Surface Morphism Effect',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Dynamic aesthetic effect applied to cards, modals, and interactive surfaces',
            style: TextStyle(fontSize: 12, color: tokens.textSecondary),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildMorphismOption(
                context,
                label: 'Classic Flat',
                icon: Icons.layers_outlined,
                morphism: SurfaceMorphism.standard,
                isSelected: app.surfaceMorphism == SurfaceMorphism.standard,
                onTap: () => app.setSurfaceMorphism(SurfaceMorphism.standard),
              ),
              _buildMorphismOption(
                context,
                label: 'Apple Glass',
                icon: Icons.blur_on_rounded,
                morphism: SurfaceMorphism.glass,
                isSelected: app.surfaceMorphism == SurfaceMorphism.glass,
                onTap: () => app.setSurfaceMorphism(SurfaceMorphism.glass),
              ),
              _buildMorphismOption(
                context,
                label: 'Neomorphic',
                icon: Icons.contrast_rounded,
                morphism: SurfaceMorphism.neomorphic,
                isSelected: app.surfaceMorphism == SurfaceMorphism.neomorphic,
                onTap: () => app.setSurfaceMorphism(SurfaceMorphism.neomorphic),
              ),
              _buildMorphismOption(
                context,
                label: '3D Clay',
                icon: Icons.bubble_chart_rounded,
                morphism: SurfaceMorphism.clay,
                isSelected: app.surfaceMorphism == SurfaceMorphism.clay,
                onTap: () => app.setSurfaceMorphism(SurfaceMorphism.clay),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Live Interactive Component Preview
          AppSurface(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  color: tokens.primaryAccent,
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Live Component Preview',
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${app.surfaceMorphism.name.toUpperCase()} Surface • ${app.cornerStyle.name.toUpperCase()} Corners',
                        style: TextStyle(
                          color: tokens.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                AppButton.primary(
                  label: 'Action',
                  size: AppButtonSize.sm,
                  onTap: () {},
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCornerOption(
    BuildContext context, {
    required String label,
    required IconData icon,
    required CornerStyle style,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final tokens = context.tokens;
    final previewTokens = tokens.copyWith(cornerStyle: style);
    final borderSide = BorderSide(
      color: isSelected ? tokens.primaryAccent : tokens.borderSubtle,
      width: isSelected ? AppStroke.focus : AppStroke.border,
    );

    return Expanded(
      child: TvFocusable(
        onTap: onTap,
        shape: previewTokens.shapeSm,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: ShapeDecoration(
            color: isSelected
                ? tokens.primaryAccent.withValues(alpha: 0.2)
                : tokens.surfaceElevated,
            shape: previewTokens.shapeSm.copyWith(side: borderSide),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 20,
                color: isSelected ? tokens.textPrimary : tokens.textSecondary,
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: tokens.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMorphismOption(
    BuildContext context, {
    required String label,
    required IconData icon,
    required SurfaceMorphism morphism,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final tokens = context.tokens;
    final borderSide = BorderSide(
      color: isSelected ? tokens.primaryAccent : tokens.borderSubtle,
      width: isSelected ? AppStroke.focus : AppStroke.border,
    );
    return TvFocusable(
      onTap: onTap,
      shape: tokens.shapeSm,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: tokens.getShapeDecoration(
          color: isSelected
              ? tokens.primaryAccent.withValues(alpha: 0.2)
              : tokens.surfaceElevated,
          side: borderSide,
          radius: tokens.borderRadiusSm.topLeft.x,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? tokens.textPrimary : tokens.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: tokens.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildThemeModeChip(
    BuildContext context, {
    required String title,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final tokens = context.tokens;
    return TvFocusable(
      onTap: onTap,
      shape: tokens.shapeSm,
      scaleFactor: 1.05,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: tokens.getShapeDecoration(
          color: tokens.surfaceElevated,
          radius: tokens.borderRadiusSm.topLeft.x,
          side: BorderSide(
            color: isSelected ? tokens.primaryAccent : tokens.borderSubtle,
            width: isSelected ? AppStroke.focus : AppStroke.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 18,
              color: isSelected ? tokens.textPrimary : tokens.textSecondary,
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: tokens.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
