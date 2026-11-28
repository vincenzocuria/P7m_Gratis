import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

/// Tema scelto dall'utente nelle Impostazioni.
enum AppThemeChoice {
  sistema('Sistema', 'Segue il telefono', Icons.brightness_auto_outlined),
  chiaro('Chiaro', 'Sfondo bianco, massimo contrasto', Icons.light_mode_outlined),
  scuro('Scuro', 'Riposante di sera', Icons.dark_mode_outlined),
  tenue('Tenue', 'Toni caldi e morbidi', Icons.local_cafe_outlined);

  const AppThemeChoice(this.label, this.description, this.icon);
  final String label;
  final String description;
  final IconData icon;
}

/// Colori di stato (esito positivo) che il ColorScheme non prevede.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  const StatusColors({required this.success, required this.successContainer, required this.onSuccessContainer});
  final Color success;
  final Color successContainer;
  final Color onSuccessContainer;

  @override
  StatusColors copyWith({Color? success, Color? successContainer, Color? onSuccessContainer}) => StatusColors(
    success: success ?? this.success,
    successContainer: successContainer ?? this.successContainer,
    onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
  );

  @override
  StatusColors lerp(StatusColors? other, double t) => other == null
      ? this
      : StatusColors(
          success: Color.lerp(success, other.success, t)!,
          successContainer: Color.lerp(successContainer, other.successContainer, t)!,
          onSuccessContainer: Color.lerp(onSuccessContainer, other.onSuccessContainer, t)!,
        );
}

extension StatusColorsOf on ThemeData {
  StatusColors get status => extension<StatusColors>() ?? AppThemes.lightStatus;
}

class AppThemes {
  static const seed = Color(0xff14635c);
  static const tenueSeed = Color(0xff8c6b4f);

  static const lightStatus = StatusColors(
    success: Color(0xff1b6b36),
    successContainer: Color(0xffc8eccf),
    onSuccessContainer: Color(0xff07210f),
  );
  static const darkStatus = StatusColors(
    success: Color(0xff8bd7a0),
    successContainer: Color(0xff165a2c),
    onSuccessContainer: Color(0xffc8eccf),
  );
  static const tenueStatus = StatusColors(
    success: Color(0xff3c6a3a),
    successContainer: Color(0xffd6e8c9),
    onSuccessContainer: Color(0xff14260f),
  );

  static final ColorScheme lightScheme = ColorScheme.fromSeed(seedColor: seed);
  static final ColorScheme darkScheme = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: Brightness.dark,
  );
  // Tenue: tavolozza calda e poco satura, sempre con testo scuro su fondo chiaro.
  static final ColorScheme tenueScheme = ColorScheme.fromSeed(
    seedColor: tenueSeed,
    dynamicSchemeVariant: DynamicSchemeVariant.neutral,
  );

  static ThemeData build(ColorScheme scheme, StatusColors status) {
    final base = ThemeData(colorScheme: scheme, extensions: [status]);
    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: scheme.surfaceTint,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(backgroundColor: scheme.surfaceContainerHigh),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        modalBackgroundColor: scheme.surfaceContainerLow,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(color: scheme.onInverseSurface),
        actionTextColor: scheme.inversePrimary,
      ),
      listTileTheme: ListTileThemeData(iconColor: scheme.onSurfaceVariant),
    );
  }

  static final ThemeData light = build(lightScheme, lightStatus);
  static final ThemeData dark = build(darkScheme, darkStatus);
  static final ThemeData tenue = build(tenueScheme, tenueStatus);

  static ThemeData themeFor(AppThemeChoice c) => switch (c) {
    AppThemeChoice.tenue => tenue,
    AppThemeChoice.scuro => dark,
    _ => light,
  };

  static ThemeMode modeFor(AppThemeChoice c) => switch (c) {
    AppThemeChoice.sistema => ThemeMode.system,
    AppThemeChoice.scuro => ThemeMode.dark,
    _ => ThemeMode.light,
  };
}

/// Preferenze salvate sul dispositivo (solo il tema, in un file privato dell'app).
class AppSettings extends ValueNotifier<AppThemeChoice> {
  AppSettings._() : super(AppThemeChoice.sistema);
  static final AppSettings instance = AppSettings._();

  static Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/impostazioni.json');

  Future<void> load() async {
    try {
      final file = await _file();
      if (!file.existsSync()) return;
      final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final name = data['tema'];
      value = AppThemeChoice.values.firstWhere(
        (c) => c.name == name,
        orElse: () => AppThemeChoice.sistema,
      );
    } catch (_) {
      // Nessuna preferenza leggibile (primo avvio o test): resta Sistema.
    }
  }

  Future<void> setTheme(AppThemeChoice choice) async {
    value = choice;
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode({'tema': choice.name}));
    } catch (_) {
      // Il tema resta applicato per questa sessione anche se non si salva.
    }
  }
}