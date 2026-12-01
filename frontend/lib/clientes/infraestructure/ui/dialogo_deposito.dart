import 'package:flutter/material.dart';

import '../../../core/format/formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/aviso_tecleo.dart';
import '../../../core/validation/texto_seguro.dart';

/// Monto máximo (en pesos) que un administrador puede ingresar a una cuenta de una vez.
const montoMaximoDeposito = 100000;

/// Modal para ingresar dinero a una cuenta: un campo que solo admite dígitos
/// (sin letras, espacios ni símbolos; lo descartado se explica bajo el campo). Devuelve los pesos a
/// ingresar o `null` si se cancela.
Future<int?> pedirMontoDeposito(
  BuildContext context, {
  required String cuentaEnmascarada,
}) => showDialog<int>(
  context: context,
  builder: (_) => _DialogoDeposito(cuenta: cuentaEnmascarada),
);

class _DialogoDeposito extends StatefulWidget {
  const _DialogoDeposito({required this.cuenta});
  final String cuenta;

  @override
  State<_DialogoDeposito> createState() => _DialogoDepositoState();
}

class _DialogoDepositoState extends State<_DialogoDeposito> {
  final _texto = TextEditingController();

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  int get _monto => int.tryParse(_texto.text) ?? 0;
  bool get _excede => _monto > montoMaximoDeposito;
  bool get _valido => _monto > 0 && !_excede;

  /// Error en vivo; vacío mientras no se ha tecleado nada.
  String? get _error {
    if (_excede) {
      return 'No puedes ingresar más de ${formatoMoneda(montoMaximoDeposito)}.';
    }
    if (_texto.text.isNotEmpty && _monto == 0) {
      return 'El monto debe ser mayor a \$0.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _Cabecera(),
              const SizedBox(height: 20),
              Text(
                'Ingresar dinero',
                textAlign: TextAlign.center,
                style: tema.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.papel,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.linea),
                ),
                child: Text(
                  widget.cuenta,
                  style: tema.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: cifrasTabulares,
                  ),
                ),
              ),
              const SizedBox(height: 22),
              AvisoTecleo(
                builder: (avisar) => TextField(
                  key: const ValueKey('monto-deposito'),
                  controller: _texto,
                  autofocus: true,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  // Solo dígitos (también al pegar); 100000 tiene 6.
                  inputFormatters: [
                    TextoSeguro.soloNumeros(max: 6, alRechazar: avisar),
                  ],
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) {
                    if (_valido) Navigator.of(context).pop(_monto);
                  },
                  style: tema.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: _error != null ? AppColors.rechazo : AppColors.marca,
                    fontFeatures: cifrasTabulares,
                  ),
                  decoration: InputDecoration(
                    hintText: '0',
                    prefixText: r'$ ',
                    prefixStyle: tema.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.tintaSuave,
                    ),
                    errorText: _error,
                    errorMaxLines: 2,
                    filled: true,
                    fillColor: AppColors.papel,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _NotaMaximo(excedido: _excede),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const ValueKey('confirmar-deposito'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.marca,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: _valido
                      ? () => Navigator.of(context).pop(_monto)
                      : null,
                  icon: const Icon(Icons.add_card_outlined, size: 18),
                  label: Text(
                    _valido
                        ? 'Ingresar ${formatoMoneda(_monto).replaceAll('.00', '')}'
                        : 'Ingresar dinero',
                  ),
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancelar'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Halo verde con una cartera y una insignia "+" que anuncia el abono.
class _Cabecera extends StatelessWidget {
  const _Cabecera();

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
              color: AppColors.exitoFondo.withValues(alpha: 0.55),
            ),
          ),
          Container(
            width: 80,
            height: 80,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.exitoFondo,
            ),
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
                    color: AppColors.exito.withValues(alpha: 0.25),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(
                Icons.account_balance_wallet_outlined,
                size: 30,
                color: AppColors.exito,
              ),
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
                color: AppColors.exito,
                border: Border.all(color: Colors.white, width: 3),
              ),
              child: const Icon(Icons.add, size: 18, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

/// Nota resaltada con el tope por ingreso; se vuelve roja si el monto lo rebasa.
class _NotaMaximo extends StatelessWidget {
  const _NotaMaximo({required this.excedido});
  final bool excedido;

  @override
  Widget build(BuildContext context) {
    final tono = excedido ? Tono.rechazo : Tono.pendiente;
    final tema = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: tono.fondo,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tono.texto.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(Icons.sticky_note_2_outlined, size: 20, color: tono.texto),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                text: 'Máximo por ingreso: ',
                children: [
                  TextSpan(
                    text: formatoMoneda(montoMaximoDeposito),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              style: tema.bodyMedium?.copyWith(color: tono.texto),
            ),
          ),
        ],
      ),
    );
  }
}
