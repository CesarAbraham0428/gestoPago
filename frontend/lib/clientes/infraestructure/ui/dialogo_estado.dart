import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Confirmación para activar o desactivar algo (un cliente, una cuenta bancaria).
/// Es compacta: una ilustración con el icono principal y una insignia que indica la
/// acción, el título, un detalle opcional y los botones apilados. Devuelve `true` si se confirma.
Future<bool?> confirmarCambioEstado(
  BuildContext context, {
  required bool activar,
  required IconData icono,
  required String titulo,
  required String mensaje,
  required String textoConfirmar,
  Widget? detalle,
}) => showDialog<bool>(
  context: context,
  builder: (dialogo) {
    final color = activar ? AppColors.exito : AppColors.rechazo;
    final fondo = activar ? AppColors.exitoFondo : AppColors.rechazoFondo;
    final tema = Theme.of(dialogo).textTheme;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Ilustracion(
                icono: icono,
                marca: activar ? Icons.check : Icons.close,
                color: color,
                fondo: fondo,
              ),
              const SizedBox(height: 20),
              Text(
                titulo,
                textAlign: TextAlign.center,
                style: tema.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (detalle != null) ...[const SizedBox(height: 12), detalle],
              const SizedBox(height: 12),
              Text(
                mensaje,
                textAlign: TextAlign.center,
                style: tema.bodyMedium?.copyWith(color: AppColors.tintaSuave),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: color,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () => Navigator.of(dialogo).pop(true),
                  icon: Icon(activar ? Icons.check : Icons.block, size: 18),
                  label: Text(textoConfirmar),
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.of(dialogo).pop(false),
                  child: const Text('Cancelar'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  },
);

/// Halo de color con una "tarjeta" inclinada que lleva el icono y una insignia
/// (cruz o visto) en la esquina que anuncia lo que va a pasar.
class _Ilustracion extends StatelessWidget {
  const _Ilustracion({
    required this.icono,
    required this.marca,
    required this.color,
    required this.fondo,
  });
  final IconData icono;
  final IconData marca;
  final Color color;
  final Color fondo;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 112,
      height: 104,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: fondo.withValues(alpha: 0.55),
            ),
          ),
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(shape: BoxShape.circle, color: fondo),
          ),
          Transform.rotate(
            angle: -0.12,
            child: Container(
              width: 62,
              height: 46,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.25),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(icono, size: 30, color: color),
            ),
          ),
          Positioned(
            right: 4,
            bottom: 8,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                border: Border.all(color: Colors.white, width: 3),
              ),
              child: Icon(marca, size: 16, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}
