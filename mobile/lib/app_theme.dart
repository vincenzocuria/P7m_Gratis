import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

/// Tema scelto dall'utente nelle Impostazioni.
enum AppThemeChoice {
  sistema('Sistema', 'Segue il telefono', Icons.brightness_auto_outlined),
  chiaro('Chiaro', 'Massimo contrasto', Icons.light_mode_outlined),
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

  /// Colori d'accento: il primo è quello di sempre, gli altri si aprono con Pro.
  static const accents = <({String name, Color seed})>[
    (name: 'Verde', seed: seed),
    (name: 'Blu', seed: Color(0xff1f5fbf)),
    (name: 'Viola', seed: Color(0xff6b4bb8)),
    (name: 'Mattone', seed: Color(0xffb0412f)),
    (name: 'Ambra', seed: Color(0xff9a6200)),
    (name: 'Grafite', seed: Color(0xff4a5a68)),
  ];

  static ThemeData lightFor(int accent) => accent <= 0 || accent >= accents.length
      ? light
      : build(ColorScheme.fromSeed(seedColor: accents[accent].seed), lightStatus);

  static ThemeData darkFor(int accent) => accent <= 0 || accent >= accents.length
      ? dark
      : build(
          ColorScheme.fromSeed(seedColor: accents[accent].seed, brightness: Brightness.dark),
          darkStatus,
        );
  static ThemeData themeFor(AppThemeChoice c, {int accent = 0}) => switch (c) {
    AppThemeChoice.tenue => tenue,
    AppThemeChoice.scuro => darkFor(accent),
    _ => lightFor(accent),
  };

  static ThemeMode modeFor(AppThemeChoice c) => switch (c) {
    AppThemeChoice.sistema => ThemeMode.system,
    AppThemeChoice.scuro => ThemeMode.dark,
    _ => ThemeMode.light,
  };
}

/// Preferenze salvate sul dispositivo (tema, colore e Pro, in un file privato dell'app).
class AppSettings extends ValueNotifier<AppThemeChoice> {
  AppSettings._() : super(AppThemeChoice.sistema);
  static final AppSettings instance = AppSettings._();

  /// Pro attivo (acquisto unico su Google Play).
  final ValueNotifier<bool> pro = ValueNotifier<bool>(false);

  /// Colore d'accento in uso: 0 (quello di sempre) finché Pro non è attivo.
  final ValueNotifier<int> accentIndex = ValueNotifier<int>(0);
  int _chosenAccent = 0;

  /// Colore scelto dall'utente (vale solo con Pro).
  int get chosenAccent => _chosenAccent;

  static Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/impostazioni.json');

  void _applyAccent() => accentIndex.value = pro.value ? _chosenAccent : 0;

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
      final accent = data['accento'];
      if (accent is int && accent >= 0 && accent < AppThemes.accents.length) {
        _chosenAccent = accent;
      }
      pro.value = data['pro'] == true;
      _applyAccent();
    } catch (_) {
      // Nessuna preferenza leggibile (primo avvio o test): resta Sistema.
    }
  }

  Future<void> _save() async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({'tema': value.name, 'accento': _chosenAccent, 'pro': pro.value}),
      );
    } catch (_) {
      // La scelta resta applicata per questa sessione anche se non si salva.
    }
  }

  Future<void> setTheme(AppThemeChoice choice) async {
    value = choice;
    await _save();
  }

  Future<void> setAccent(int index) async {
    if (index < 0 || index >= AppThemes.accents.length) return;
    _chosenAccent = index;
    _applyAccent();
    await _save();
  }

  Future<void> setPro(bool active) async {
    pro.value = active;
    _applyAccent();
    await _save();
  }
}