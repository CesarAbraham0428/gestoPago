import 'package:flutter/material.dart';
import 'package:toastification/toastification.dart';

/// Servicio global de notificaciones (toasts) arriba a la derecha.
/// Requiere que la app esté envuelta en [ToastificationWrapper] (ver `app.dart`).
abstract final class Notificaciones {
  /// [icono] reemplaza al icono por omisión del tipo cuando la acción tiene uno propio.
  static void exito(String titulo, {String? detalle, IconData? icono}) =>
      _mostrar(ToastificationType.success, titulo, detalle, icono);

  static void error(String titulo, {String? detalle, IconData? icono}) =>
      _mostrar(ToastificationType.error, titulo, detalle, icono);

  static void info(String titulo, {String? detalle, IconData? icono}) =>
      _mostrar(ToastificationType.info, titulo, detalle, icono);

  static void _mostrar(
    ToastificationType tipo,
    String titulo,
    String? detalle,
    IconData? icono,
  ) {
    toastification.show(
      type: tipo,
      icon: icono == null ? null : Icon(icono),
      style: ToastificationStyle.minimal,
      alignment: Alignment.topRight,
      autoCloseDuration: const Duration(seconds: 4),
      title: Text(titulo),
      description: detalle == null ? null : Text(detalle),
      showProgressBar: false,
      dragToClose: true,
    );
  }
}
