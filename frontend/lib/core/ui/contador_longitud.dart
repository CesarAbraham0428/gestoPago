import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Contador "7/10" para el `suffix` de un campo de texto: dentro del propio
/// campo, así que no ocupa alto extra ni empuja a los demás campos. Aparece en
/// cuanto hay texto: gris mientras faltan caracteres y verde al alcanzar el
/// mínimo. Se actualiza solo al teclear.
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
        // Vacío no ocupa lugar: no recorta la etiqueta que aún está dentro del campo.
        if (valor.text.isEmpty) return const SizedBox.shrink();
        final largo = valor.text.length;
        final tono = valor.text.trim().length >= min ? Tono.exito : Tono.neutro;
        return Semantics(
          label: '$largo de $max caracteres',
          excludeSemantics: true,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: tono.fondo,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$largo/$max',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                height: 1.2,
                fontWeight: FontWeight.w600,
                fontFeatures: cifrasTabulares,
                color: tono == Tono.neutro ? AppColors.tintaSuave : tono.texto,
              ),
            ),
          ),
        );
      },
    );
  }
}
