import 'package:flutter/material.dart';

import '../components/setting_toggle_row.dart';
import '../components/settings_blocks.dart';
import '../components/theme_picker.dart';
import '../components/tip_box.dart';
import '../tokens/app_colors.dart';
import '../tokens/app_palettes.dart';
import '../tokens/app_spacing.dart';
import '../tokens/app_typography.dart';
import 'app_theme_name.dart';
import 'surface_capabilities.dart';
import '../l10n/capy_ui_localizations.dart';
import '../l10n/capy_ui_localizations_en.dart';

/// Shared, platform-agnostic body for the Settings theme + toggles slices.
///
/// Takes view state ([themeId], [reduceMotion]), intent callbacks
/// ([onThemeChanged], [onReduceMotionChanged]), and surface [capabilities].
/// It never calls [Navigator] and never reads a store directly. The same
/// instance mounts in both the car scaffold and the phone shell via thin
/// adapters.
///
/// `allowKeyboard == false` renders read-only rows plus an explanatory
/// [TipBox]; `true` renders the editable controls. `widthClass` selects
/// compact vs expanded layout spacing.
///
/// The automatic-theme parameters are optional: a surface that passes none of
/// them (the phone) shows the plain picker exactly as before.
class SettingsBody extends StatelessWidget {
  const SettingsBody({
    required this.themeId,
    required this.onThemeChanged,
    required this.reduceMotion,
    required this.onReduceMotionChanged,
    required this.capabilities,
    this.autoThemeEnabled = false,
    this.onAutoThemeChanged,
    this.dayThemeId,
    this.onDayThemeChanged,
    this.nightThemeId,
    this.onNightThemeChanged,
    this.systemIsDark,
    super.key,
  });

  final AppThemeId themeId;
  final ValueChanged<AppThemeId> onThemeChanged;
  final bool reduceMotion;
  final ValueChanged<bool> onReduceMotionChanged;
  final SurfaceCapabilities capabilities;

  /// Whether the theme follows the system's day/night setting.
  final bool autoThemeEnabled;
  final ValueChanged<bool>? onAutoThemeChanged;
  final AppThemeId? dayThemeId;
  final ValueChanged<AppThemeId>? onDayThemeChanged;
  final AppThemeId? nightThemeId;
  final ValueChanged<AppThemeId>? onNightThemeChanged;

  /// What the system reports right now, shown so the reader can see whether
  /// the head unit really announces its day/night change. Null hides the line.
  final bool? systemIsDark;

  @override
  Widget build(BuildContext context) {
    final l10n =
        Localizations.of<CapyUiL10n>(context, CapyUiL10n) ?? CapyUiL10nEn();
    final allowEdit = capabilities.allowKeyboard;

    final themePicker = ThemePicker(
      selected: themeId,
      onSelected: allowEdit ? onThemeChanged : (_) {},
      nameOf: (id) => appThemeName(id, l10n),
    );

    // When keyboard/input is blocked, ThemePicker is read-only and the
    // body explains why rather than delegating the block to the adapter.
    final pickerSection = allowEdit
        ? themePicker
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Read-only visual: wrap ThemePicker with IgnorePointer so it
              // renders but does not respond. The check mark still shows the
              // current selection.
              IgnorePointer(child: themePicker),
              const SizedBox(height: AppSpacing.x4),
              TipBox(
                label: l10n.settingsThemeReadOnlyLabel,
                message: l10n.settingsThemeReadOnlyMessage,
              ),
            ],
          );

    final togglesRow = SettingToggleRow(
      label: l10n.settingsReduceMotionLabel,
      description: l10n.settingsReduceMotionDesc,
      value: reduceMotion,
      onChanged: allowEdit ? onReduceMotionChanged : null,
    );

    final togglesSection = allowEdit
        ? togglesRow
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              togglesRow,
              const SizedBox(height: AppSpacing.x3),
              TipBox(
                label: l10n.settingsTogglesReadOnlyLabel,
                message: l10n.settingsTogglesReadOnlyMessage,
              ),
            ],
          );

    final colors = AppThemeColors.of(context);

    // The automatic mode needs all five pieces. A surface that did not pass
    // them gets no toggle at all.
    final autoAvailable =
        allowEdit &&
        onAutoThemeChanged != null &&
        dayThemeId != null &&
        onDayThemeChanged != null &&
        nightThemeId != null &&
        onNightThemeChanged != null;
    final showAuto = autoAvailable && autoThemeEnabled;

    final autoToggle = autoAvailable
        ? Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.x3),
            child: SettingToggleRow(
              label: 'Автоматическая смена темы',
              description:
                  'Тема сама переключается вместе с дневной и ночной темой '
                  'головного устройства.',
              value: autoThemeEnabled,
              onChanged: onAutoThemeChanged,
            ),
          )
        : null;

    final autoSlots = showAuto
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ThemeSlot(
                title: 'Дневная',
                selected: dayThemeId!,
                onSelected: onDayThemeChanged!,
                nameOf: (id) => appThemeName(id, l10n),
              ),
              const SizedBox(height: AppSpacing.x3),
              _ThemeSlot(
                title: 'Ночная',
                selected: nightThemeId!,
                onSelected: onNightThemeChanged!,
                nameOf: (id) => appThemeName(id, l10n),
              ),
              if (systemIsDark != null) ...[
                const SizedBox(height: AppSpacing.x3),
                Text(
                  'Тема головного устройства сейчас: '
                  '${systemIsDark! ? 'тёмная' : 'светлая'}',
                  style: AppText.caption.copyWith(color: colors.inkMuted),
                ),
              ],
            ],
          )
        : null;

    final appearanceSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.settingsAppTheme, style: AppText.bodyStrong),
        const SizedBox(height: AppSpacing.x2),
        Text(
          l10n.settingsThemeDesc,
          style: AppText.caption.copyWith(color: colors.inkMuted),
        ),
        SizedBox(
          height: capabilities.widthClass == SurfaceWidthClass.compact
              ? AppSpacing.x3
              : AppSpacing.x4,
        ),
        if (autoToggle != null) autoToggle,
        // With the automatic mode on, the two slots replace the plain picker.
        autoSlots ?? pickerSection,
      ],
    );

    final togglesSectionCard = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.settingsTogglesTitle, style: AppText.bodyStrong),
        const SizedBox(height: AppSpacing.x2),
        Text(
          l10n.settingsTogglesDesc,
          style: AppText.caption.copyWith(color: colors.inkMuted),
        ),
        SizedBox(
          height: capabilities.widthClass == SurfaceWidthClass.compact
              ? AppSpacing.x3
              : AppSpacing.x4,
        ),
        togglesSection,
      ],
    );

    // Viewport-reactive: compact is a single column, medium/expanded is a
    // two-column section grid branching only on widthClass, never on isCar.
    return SettingsAdaptiveGrid(
      capabilities: capabilities,
      children: [appearanceSection, togglesSectionCard],
    );
  }
}

/// One of the two automatic-theme choices: a button that shows the chosen
/// theme's name under its title and opens the full picker underneath.
/// Choosing a theme closes it again.
class _ThemeSlot extends StatefulWidget {
  const _ThemeSlot({
    required this.title,
    required this.selected,
    required this.onSelected,
    required this.nameOf,
  });

  final String title;
  final AppThemeId selected;
  final ValueChanged<AppThemeId> onSelected;
  final String Function(AppThemeId id) nameOf;

  @override
  State<_ThemeSlot> createState() => _ThemeSlotState();
}

class _ThemeSlotState extends State<_ThemeSlot> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final colors = AppThemeColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: colors.control,
          borderRadius: AppRadii.mdRadius,
          child: InkWell(
            borderRadius: AppRadii.mdRadius,
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.x4,
                vertical: AppSpacing.x3,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: AppText.bodyStrong.copyWith(color: colors.ink),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.nameOf(widget.selected),
                          style: AppText.caption.copyWith(
                            color: colors.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _open ? Icons.expand_less : Icons.expand_more,
                    color: colors.inkMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_open) ...[
          const SizedBox(height: AppSpacing.x3),
          ThemePicker(
            selected: widget.selected,
            onSelected: (id) {
              widget.onSelected(id);
              setState(() => _open = false);
            },
            nameOf: widget.nameOf,
          ),
        ],
      ],
    );
  }
}
