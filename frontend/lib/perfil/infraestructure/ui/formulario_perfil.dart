import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/catalogos/catalogos.dart';
import '../../../core/catalogos/codigo_postal.dart';
import '../../../core/format/formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/autocompletado_domicilio.dart';
import '../../../core/ui/aviso_tecleo.dart';
import '../../../core/ui/contador_longitud.dart';
import '../../../core/ui/selector_catalogo.dart';
import '../../../core/ui/widgets_estado.dart';
import '../../../core/validation/texto_seguro.dart';
import '../../../authentication/domain/validadores_registro.dart';
import '../../domain/entities/perfil.dart';

/// Formulario de edición del perfil. Nombre, fecha de nacimiento, sexo,
/// nacionalidad, CURP, RFC y correo se muestran en su lugar pero de solo
/// lectura (el correo es el usuario de acceso).
/// Entrega a [alGuardar] solo los campos editables; el caso de uso calcula
/// qué cambió. [alGuardar] devuelve el mensaje de error, o null si se guardó.
class FormularioPerfil extends StatefulWidget {
  const FormularioPerfil({
    super.key,
    required this.perfil,
    required this.catalogos,
    this.codigosPostales = const SinCodigosPostales(),
    required this.guardando,
    required this.alGuardar,
    required this.alCancelar,
  });

  final Perfil perfil;
  final Catalogos catalogos;

  /// Con el código postal completo se llenan estado y municipio y se ofrecen las colonias.
  final CodigoPostalRepository codigosPostales;
  final bool guardando;
  final Future<String?> Function(Map<String, Object?> editado) alGuardar;
  final VoidCallback alCancelar;

  @override
  State<FormularioPerfil> createState() => _FormularioPerfilState();
}

class _FormularioPerfilState extends State<FormularioPerfil> {
  final _form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _c;
  late final AutocompletadoDomicilio _auto;
  String? _estadoCivil;
  String? _rangoIngreso;
  String? _error;

  /// Rechazo del servidor que corresponde a un campo: se muestra bajo él (como
  /// los datos repetidos del registro) y desaparece en cuanto se cambia el valor.
  final _rechazos = <String, ({String valor, String mensaje})>{};
  final _llaveRechazo = GlobalKey();
  final _llaveError = GlobalKey();

  @override
  void initState() {
    super.initState();
    final p = widget.perfil;
    final d = p.domicilio;
    _c = {
      'telefonoAlternativo': p.telefonoAlternativo ?? '',
      'ocupacion': p.ocupacion ?? '',
      'empresa': p.empresa ?? '',
      'calle': d?.calle ?? '',
      'numeroExterior': d?.numeroExterior ?? '',
      'numeroInterior': d?.numeroInterior ?? '',
      'colonia': d?.colonia ?? '',
      'municipio': d?.municipio ?? '',
      'estado': d?.estado ?? '',
      'codigoPostal': d?.codigoPostal ?? '',
      'pais': d?.pais ?? '',
    }.map((k, v) => MapEntry(k, TextEditingController(text: v)));
    _estadoCivil = p.estadoCivil;
    _rangoIngreso = p.rangoIngreso;
    _auto =
        AutocompletadoDomicilio(
          repo: widget.codigosPostales,
          codigoPostal: _c['codigoPostal']!,
          estado: _c['estado']!,
          municipio: _c['municipio']!,
          colonia: _c['colonia']!,
        )..addListener(
          () => setState(() {}),
        ); // las colonias cambian el campo de colonia
  }

  @override
  void dispose() {
    _auto.dispose();
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _t(String k) => _c[k]!.text.trim();
  String? _opcional(String k) => _t(k).isEmpty ? null : _t(k);

  Map<String, Object?> _editado() => {
    'estadoCivil': _estadoCivil,
    // No es editable, pero la API recibe el perfil completo.
    'telefonoMovil': widget.perfil.telefonoMovil,
    'telefonoAlternativo': _opcional('telefonoAlternativo'),
    // Empleo y domicilio son opcionales: vacíos viajan como null.
    'ocupacion': _opcional('ocupacion'),
    'empresa': _opcional('empresa'),
    'rangoIngreso': _rangoIngreso,
    'domicilio': _domicilioOmitido
        ? null
        : {
            'calle': _t('calle'),
            'numeroExterior': _t('numeroExterior'),
            'numeroInterior': _opcional('numeroInterior'),
            'colonia': _t('colonia'),
            'municipio': _t('municipio'),
            'estado': _t('estado'),
            'codigoPostal': _t('codigoPostal'),
            'pais': _t('pais'),
          },
  };

  static const _domicilioCampos = [
    'calle',
    'numeroExterior',
    'numeroInterior',
    'colonia',
    'municipio',
    'estado',
    'codigoPostal',
  ];

  /// Sin domicilio previo y sin capturar nada (el país viene sugerido): se deja vacío.
  bool get _domicilioOmitido =>
      widget.perfil.domicilio == null &&
      _domicilioCampos.every((k) => _t(k).isEmpty);

  Future<void> _guardar() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    final error = await widget.alGuardar(_editado());
    if (!mounted || error == null) return;
    // El servidor solo rechaza un campo concreto por duplicado: el teléfono alternativo.
    final deCampo = error.toLowerCase().contains('teléfono alternativo');
    if (deCampo) {
      _rechazos['telefonoAlternativo'] = (
        valor: _t('telefonoAlternativo'),
        mensaje: error,
      );
    }
    setState(() => _error = deCampo ? null : error);
    if (deCampo) _form.currentState?.validate();
    // El botón está al final del formulario: se lleva a la vista lo que falló.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final contexto = (deCampo ? _llaveRechazo : _llaveError).currentContext;
      if (contexto != null && contexto.mounted) {
        Scrollable.ensureVisible(
          contexto,
          alignment: 0.1,
          duration: const Duration(milliseconds: 250),
        );
      }
    });
  }

  String? _rechazo(String clave, String? v) {
    final r = _rechazos[clave];
    return r != null && r.valor == (v ?? '').trim() ? r.mensaje : null;
  }

  /// Campo en su lugar pero inerte: sin foco ni edición. Fondo gris y texto
  /// legible (no el gris de "deshabilitado") con candado para distinguirlo.
  Widget _fijo(String etiqueta, String valor) => TextFormField(
    initialValue: valor,
    enabled: false,
    style: const TextStyle(color: AppColors.tinta),
    decoration: InputDecoration(
      labelText: etiqueta,
      labelStyle: const TextStyle(color: AppColors.tintaSuave),
      floatingLabelStyle: const TextStyle(color: AppColors.tintaSuave),
      fillColor: AppColors.lineaSuave,
      suffixIcon: const Icon(
        Icons.lock_outline,
        size: 18,
        color: AppColors.tintaSuave,
      ),
    ),
  );

  /// Las mismas reglas del registro ([ValidadoresRegistro]); vacío es válido
  /// en los campos opcionales de empleo y domicilio.
  static String? Function(String?) _siHay(String? Function(String?) regla) =>
      (v) => (v ?? '').trim().isEmpty ? null : regla(v);

  /// Campo de domicilio: obligatorio, salvo que el domicilio se esté omitiendo.
  String? Function(String?) _dom(String? Function(String?) regla) =>
      (v) => _domicilioOmitido ? null : regla(v);

  /// Regla de cada campo editable; la usan tanto los mensajes en vivo como
  /// [_valido], que decide si "Guardar cambios" se habilita.
  late final Map<String, String? Function(String?)> _reglas = {
    'telefonoAlternativo': (v) =>
        ValidadoresRegistro.telefonoAlternativo(
          v,
          widget.perfil.telefonoMovil,
        ) ??
        _rechazo('telefonoAlternativo', v),
    'empresa': _siHay(ValidadoresRegistro.empresa),
    'calle': _dom(ValidadoresRegistro.textoDomicilio),
    'numeroExterior': _dom(ValidadoresRegistro.numeroDomicilio),
    'numeroInterior': (v) =>
        ValidadoresRegistro.numeroDomicilio(v, opcional: true),
    // Con el código postal resuelto se elige de una lista: sus nombres pueden llevar números o puntos.
    'colonia': (v) => _auto.colonias.isNotEmpty
        ? _dom(
            (v) => (v ?? '').trim().isEmpty ? 'Selecciona una colonia.' : null,
          )(v)
        : _dom(ValidadoresRegistro.textoDomicilio)(v),
    'codigoPostal': _dom(ValidadoresRegistro.codigoPostal),
    'municipio': _dom(ValidadoresRegistro.textoDomicilio),
    'estado': _dom(ValidadoresRegistro.textoDomicilio),
    'pais': _dom((v) => (v ?? '').isEmpty ? 'Selecciona una opción.' : null),
  };

  bool get _valido =>
      _reglas.entries.every((r) => r.value(_c[r.key]!.text) == null);

  Widget _campo(
    String clave,
    String etiqueta, {
    TextInputType? teclado,
    int? digitos,
    int max = 250,
    bool seguro = true,
    bool espacios = false,
    bool letras = false,
    int min = 1,
    Key? llave,
  }) {
    final controlador = _c[clave]!;
    // Se vuelve a pintar al escribir: el sombreado desaparece en cuanto el campo tiene datos.
    return AvisoTecleo(
      builder: (avisar) => ListenableBuilder(
        listenable: controlador,
        builder: (context, _) => TextFormField(
          key: llave,
          controller: controlador,
          decoration: InputDecoration(
            labelText: etiqueta,
            fillColor: controlador.text.isEmpty ? _sinDatos : null,
            // Longitud en vivo dentro del campo (no resta alto al formulario).
            suffix: ContadorLongitud(
              controlador: controlador,
              max: digitos ?? max,
              min: min,
            ),
          ),
          validator: _reglas[clave],
          // Errores en vivo, igual que en el registro.
          autovalidateMode: AutovalidateMode.onUserInteraction,
          keyboardType: digitos != null ? TextInputType.number : teclado,
          // Lo que se descarta al teclear se explica bajo el campo (AvisoTecleo).
          inputFormatters: [
            if (digitos != null)
              TextoSeguro.soloNumeros(max: digitos, alRechazar: avisar)
            else if (seguro)
              TextoSeguro.formato(
                espacios: espacios,
                numeros: !letras,
                max: max,
                alRechazar: avisar,
              )
            else
              LengthLimitingTextInputFormatter(max),
          ],
          enabled: !widget.guardando,
        ),
      ),
    );
  }

  /// Sombreado suave de un campo editable que aún no tiene datos.
  static final _sinDatos = AppColors.pendienteFondo.withValues(alpha: 0.55);

  @override
  Widget build(BuildContext context) {
    final p = widget.perfil;
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Editar perfil',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 4),
          Text(
            'Solo puedes cambiar tu estado civil, teléfono alternativo, empleo y domicilio. '
            'Empleo y domicilio son opcionales: agrégalos cuando quieras.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.tintaSuave),
          ),
          // Arriba, como en el registro; el botón queda al final y sin aviso pegado.
          if (_error != null) ...[
            const SizedBox(height: 16),
            AvisoEstado(
              key: _llaveError,
              tono: Tono.rechazo,
              icono: Icons.error_outline,
              texto: _error!,
            ),
          ],
          const SizedBox(height: 20),
          _Grupo(
            titulo: 'Datos personales',
            campos: [
              _fijo('Primer nombre', p.primerNombre),
              _fijo('Segundo nombre', p.segundoNombre ?? ''),
              _fijo('Apellido paterno', p.apellidoPaterno),
              _fijo('Apellido materno', p.apellidoMaterno),
              _fijo('Fecha de nacimiento', formatoFecha(p.fechaNacimiento)),
              _fijo('Sexo', p.sexo),
              DropdownButtonFormField<String>(
                initialValue: _estadoCivil,
                decoration: InputDecoration(
                  labelText: 'Estado civil (opcional)',
                  fillColor: _estadoCivil == null ? _sinDatos : null,
                ),
                items: [
                  for (final e in estadosCiviles)
                    DropdownMenuItem(value: e, child: Text(e)),
                ],
                onChanged: widget.guardando
                    ? null
                    : (v) => setState(() => _estadoCivil = v),
              ),
              _fijo('Nacionalidad', p.nacionalidad),
              _fijo('CURP', p.curp),
              _fijo('RFC', p.rfc),
            ],
          ),
          _Grupo(
            titulo: 'Contacto',
            campos: [
              _fijo('Correo electrónico', p.correoElectronico),
              _fijo('Teléfono móvil', p.telefonoMovil),
              _campo(
                'telefonoAlternativo',
                'Teléfono alternativo (opcional)',
                digitos: 10,
                min: 10,
                llave: _llaveRechazo,
              ),
            ],
          ),
          _Grupo(
            titulo: 'Empleo',
            campos: [
              SelectorCatalogo(
                key: const ValueKey('perfil-ocupacion'),
                controlador: _c['ocupacion']!,
                etiqueta: 'Ocupación (opcional)',
                opciones: widget.catalogos.ocupaciones,
                habilitado: !widget.guardando,
                opcional: true,
              ),
              _campo('empresa', 'Empresa (opcional)', max: 50, espacios: true),
              DropdownButtonFormField<String>(
                key: const ValueKey('perfil-rango-ingreso'),
                initialValue: _rangoIngreso,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Ingreso mensual (opcional)',
                  fillColor: _rangoIngreso == null ? _sinDatos : null,
                ),
                items: [
                  for (final r in rangosIngreso)
                    DropdownMenuItem(value: r, child: Text(r)),
                ],
                onChanged: widget.guardando
                    ? null
                    : (v) => setState(() => _rangoIngreso = v),
              ),
            ],
          ),
          _Grupo(
            titulo: 'Domicilio',
            campos: [
              // El código postal va primero: al completarlo se llenan estado y municipio.
              _campo('codigoPostal', 'Código postal', digitos: 5, min: 5),
              _campo(
                'estado',
                'Estado',
                max: 100,
                min: 3,
                espacios: true,
                letras: true,
              ),
              _campo(
                'municipio',
                'Municipio o alcaldía',
                max: 100,
                min: 3,
                espacios: true,
                letras: true,
              ),
              if (_auto.colonias.isNotEmpty)
                SelectorCatalogo(
                  key: const ValueKey('perfil-colonia'),
                  controlador: _c['colonia']!,
                  etiqueta: 'Colonia',
                  opciones: _auto.colonias,
                  habilitado: !widget.guardando,
                  validar: _reglas['colonia'],
                )
              else
                _campo(
                  'colonia',
                  'Colonia',
                  max: 100,
                  min: 3,
                  espacios: true,
                  letras: true,
                ),
              _campo(
                'calle',
                'Calle',
                max: 100,
                min: 3,
                espacios: true,
                letras: true,
              ),
              _campo(
                'numeroExterior',
                'Número exterior',
                max: 10,
                espacios: true,
              ),
              _campo(
                'numeroInterior',
                'Número interior (opcional)',
                max: 10,
                espacios: true,
              ),
              SelectorCatalogo(
                key: const ValueKey('perfil-pais'),
                controlador: _c['pais']!,
                etiqueta: 'País',
                opciones: widget.catalogos.paises,
                habilitado: !widget.guardando,
                validar: _reglas['pais'],
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: widget.guardando ? null : widget.alCancelar,
                child: const Text('Cancelar'),
              ),
              const SizedBox(width: 12),
              // Se deshabilita mientras algún campo incumpla su regla.
              ListenableBuilder(
                listenable: Listenable.merge(_c.values.toList()),
                builder: (context, _) => FilledButton(
                  onPressed: widget.guardando || !_valido ? null : _guardar,
                  child: widget.guardando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Guardar cambios'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Grupo de campos con título, en dos columnas cuando hay espacio.
class _Grupo extends StatelessWidget {
  const _Grupo({required this.titulo, required this.campos});
  final String titulo;
  final List<Widget> campos;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.superficie,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.lineaSuave),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, r) {
              final columnas = r.maxWidth >= 560 ? 2 : 1;
              final ancho = (r.maxWidth - 16 * (columnas - 1)) / columnas;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  for (final c in campos) SizedBox(width: ancho, child: c),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
