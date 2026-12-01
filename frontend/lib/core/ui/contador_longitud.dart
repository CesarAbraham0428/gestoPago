import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Contador "7/10" para el `counter` de un campo de texto: queda bajo el campo,
/// en su esquina inferior derecha, fuera de donde se escribe. Siempre visible (así
/// el formulario no "salta" al empezar a teclear): gris mientras faltan caracteres
/// y verde al alcanzar el mínimo. Se actualiza solo al teclear.
class ContadorLongitud extends StatelessWidget {
  const ContadorLongitud({
    super.key,
    required this.controlador,
    required this.max,
    this.min = 1,
  });

  final TextEditingController controlador;
  final int max;

  /// Caracteres (sin espacios exteriores) a partir de los cuales se marca cumplido.
  final int min;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controlador,
      builder: (context, valor, _) {
        final largo = valor.text.length;
        final tono = valor.text.trim().length >= min ? Tono.exito : Tono.neutro;
        return Semantics(
          label: '$largo de $max caracteres',
          excludeSemantics: true,
          child: Text(
            '$largo/$max',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: 10.5,
              height: 1.2,
              fontWeight: FontWeight.w600,
              fontFeatures: cifrasTabulares,
              color: tono == Tono.neutro ? AppColors.tintaSuave : tono.texto,
            ),
          ),
        );
      },
    );
  }
}
