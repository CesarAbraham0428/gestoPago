import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../authentication/domain/validadores_registro.dart';
import '../../../core/format/formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/aviso_tecleo.dart';
import '../../../core/ui/ilustracion.dart';
import '../../../core/validation/texto_seguro.dart';
import '../../domain/entities/filtros_cliente.dart';

/// Pide los filtros que aplica el servidor. Devuelve los nuevos filtros (vacíos si
/// se pulsó "Limpiar") o `null` si se cerró sin aplicar.
Future<FiltrosCliente?> pedirFiltrosCliente(
  BuildContext context,
  FiltrosCliente actuales,
) => showDialog<FiltrosCliente>(
  context: context,
  builder: (_) => _DialogoFiltros(actuales: actuales),
);

class _DialogoFiltros extends StatefulWidget {
  const _DialogoFiltros({required this.actuales});
  final FiltrosCliente actuales;

  @override
  State<_DialogoFiltros> createState() => _DialogoFiltrosState();
}

class _DialogoFiltrosState extends State<_DialogoFiltros> {
  final _clave = GlobalKey<FormState>();
  late final _rfc = TextEditingController(text: widget.actuales.rfc);
  late final _curp = TextEditingController(text: widget.actuales.curp);
  late final _correo = TextEditingController(text: widget.actuales.correo);
  late final _cuenta = TextEditingController(
    text: widget.actuales.numeroCuenta,
  );
  late DateTime? _desde = widget.actuales.desde;
  late DateTime? _hasta = widget.actuales.hasta;

  @override
  void dispose() {
    _rfc.dispose();
    _curp.dispose();
    _correo.dispose();
    _cuenta.dispose();
    super.dispose();
  }

  /// Un campo vacío no filtra; uno con texto debe cumplir la regla del servidor.
  String? Function(String?) _opcional(String? Function(String?) regla) =>
      (v) => (v?.trim().isEmpty ?? true) ? null : regla(v);

  /// RFC o CURP: igual que en el registro, solo letras y números sin espacios,
  /// en mayúsculas, con tope de [max] caracteres y error en vivo si no es válido.
  Widget _campoClave({
    required TextEditingController controlador,
    required String etiqueta,
    required IconData icono,
    required String? Function(String?) validador,
    required int max,
  }) => AvisoTecleo(
    builder: (avisar) => TextFormField(
      controller: controlador,
      textCapitalization: TextCapitalization.characters,
      inputFormatters: [
        TextoSeguro.formato(max: max, alRechazar: avisar),
        TextInputFormatter.withFunction(
          (_, n) => n.copyWith(text: n.text.toUpperCase()),
        ),
      ],
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: InputDecoration(
        labelText: etiqueta,
        prefixIcon: Icon(icono),
      ),
      validator: _opcional(validador),
    ),
  );

  String? _texto(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  String? _validarCuenta(String? v) =>
      RegExp(r'^\d{18}$').hasMatch(v!.trim()) ? null : 'Son 18 dígitos.';

  String? get _errorFechas =>
      _desde != null && _hasta != null && _desde!.isAfter(_hasta!)
      ? '"Desde" no puede ser posterior a "Hasta".'
      : null;

  void _aplicar() {
    if (!_clave.currentState!.validate() || _errorFechas != null) {
      setState(() {});
      return;
    }
    Navigator.of(context).pop(
      FiltrosCliente(
        rfc: _texto(_rfc)?.toUpperCase(),
        curp: _texto(_curp)?.toUpperCase(),
        correo: _texto(_correo)?.toLowerCase(),
        numeroCuenta: _texto(_cuenta),
        desde: _desde,
        hasta: _hasta,
      ),
    );
  }

  Future<void> _elegirFecha(
    DateTime? actual,
    ValueChanged<DateTime> alElegir,
  ) async {
    final hoy = DateTime.now();
    final elegida = await showDatePicker(
      context: context,
      initialDate: actual ?? hoy,
      firstDate: DateTime(2000),
      lastDate: hoy,
    );
    if (elegida != null) setState(() => alElegir(elegida));
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final error = _errorFechas;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Row(
        children: [
          const IconoEnRecuadro(
            icono: Icons.filter_alt_outlined,
            color: AppColors.marca,
            fondo: AppColors.marcaTenue,
            tamano: 44,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Filtrar clientes'),
                Text(
                  'Se combinan: el cliente debe cumplir todos.',
                  style: tema.bodySmall?.copyWith(color: AppColors.tintaSuave),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _clave,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _TituloGrupo(
                  icono: Icons.account_balance_outlined,
                  texto: 'Cuenta y contacto',
                ),
                TextFormField(
                  controller: _cuenta,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: 18,
                  decoration: const InputDecoration(
                    labelText: 'Número de cuenta',
                    prefixIcon: Icon(Icons.credit_card_outlined),
                  ),
                  validator: _opcional(_validarCuenta),
                ),
                TextFormField(
                  controller: _correo,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Correo exacto',
                    prefixIcon: Icon(Icons.mail_outline),
                  ),
                  validator: _opcional(ValidadoresRegistro.correo),
                ),
                const SizedBox(height: 20),
                const _TituloGrupo(
                  icono: Icons.badge_outlined,
                  texto: 'Identidad',
                ),
                _campoClave(
                  controlador: _rfc,
                  etiqueta: 'RFC',
                  icono: Icons.receipt_long_outlined,
                  validador: ValidadoresRegistro.rfc,
                  max: 13,
                ),
                const SizedBox(height: 12),
                _campoClave(
                  controlador: _curp,
                  etiqueta: 'CURP',
                  icono: Icons.fingerprint,
                  validador: ValidadoresRegistro.curp,
                  max: 18,
                ),
                const SizedBox(height: 20),
                const _TituloGrupo(
                  icono: Icons.event_outlined,
                  texto: 'Fecha de alta',
                ),
                // En pantallas angostas las dos fechas no caben lado a lado.
                LayoutBuilder(
                  builder: (context, caja) {
                    final desde = _CampoFecha(
                      etiqueta: 'Alta desde',
                      fecha: _desde,
                      alTocar: () => _elegirFecha(_desde, (f) => _desde = f),
                      alBorrar: () => setState(() => _desde = null),
                    );
                    final hasta = _CampoFecha(
                      etiqueta: 'Alta hasta',
                      fecha: _hasta,
                      alTocar: () => _elegirFecha(_hasta, (f) => _hasta = f),
                      alBorrar: () => setState(() => _hasta = null),
                    );
                    return caja.maxWidth < 340
                        ? Column(
                            children: [
                              desde,
                              const SizedBox(height: 12),
                              hasta,
                            ],
                          )
                        : Row(
                            children: [
                              Expanded(child: desde),
                              const SizedBox(width: 12),
                              Expanded(child: hasta),
                            ],
                          );
                  },
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          size: 18,
                          color: AppColors.rechazo,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            error,
                            style: tema.bodySmall?.copyWith(
                              color: AppColors.rechazo,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actionsOverflowButtonSpacing: 8,
      actions: [
        TextButton.icon(
          onPressed: () => Navigator.of(context).pop(const FiltrosCliente()),
          icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
          label: const Text('Limpiar'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _aplicar,
          icon: const Icon(Icons.check, size: 18),
          label: const Text('Aplicar'),
        ),
      ],
    );
  }
}

/// Encabezado de un grupo de campos: icono pequeño y título en mayúsculas suaves.
class _TituloGrupo extends StatelessWidget {
  const _TituloGrupo({required this.icono, required this.texto});
  final IconData icono;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icono, size: 16, color: AppColors.marca),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              texto,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: AppColors.marca,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(child: Divider(height: 1)),
        ],
      ),
    );
  }
}

class _CampoFecha extends StatelessWidget {
  const _CampoFecha({
    required this.etiqueta,
    required this.fecha,
    required this.alTocar,
    required this.alBorrar,
  });

  final String etiqueta;
  final DateTime? fecha;
  final VoidCallback alTocar;
  final VoidCallback alBorrar;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: alTocar,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: etiqueta,
          suffixIcon: fecha == null
              ? const Icon(Icons.calendar_today_outlined, size: 18)
              : IconButton(
                  tooltip: 'Quitar $etiqueta',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: alBorrar,
                ),
        ),
        child: Text(fecha == null ? '' : formatoFecha(fecha!)),
      ),
    );
  }
}
