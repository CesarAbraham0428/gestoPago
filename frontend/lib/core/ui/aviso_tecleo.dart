import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Envuelve un campo de texto y muestra unos segundos, debajo de él, por qué se
/// descartó lo que el usuario tecleó (símbolos, espacios de más, límite de
/// largo), para que no parezca que el campo no responde. El [builder] recibe
/// la función que los formateadores de `TextoSeguro` llaman con el motivo.
class AvisoTecleo extends StatefulWidget {
  const AvisoTecleo({super.key, required this.builder});

  final Widget Function(void Function(String? aviso) avisar) builder;

  @override
  State<AvisoTecleo> createState() => _AvisoTecleoState();
}

class _AvisoTecleoState extends State<AvisoTecleo> {
  static const _duracion = Duration(seconds: 3);

  String? _aviso;
  Timer? _timer;

  void _avisar(String? aviso) {
    if (!mounted) return;
    _timer?.cancel();
    if (aviso != null) {
      _timer = Timer(_duracion, () {
        if (mounted) setState(() => _aviso = null);
      });
    }
    if (aviso != _aviso) setState(() => _aviso = aviso);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      widget.builder(_avisar),
      if (_aviso != null)
        Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.info_outline,
                  size: 14,
                  color: AppColors.pendiente,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    _aviso!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.pendiente,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}
