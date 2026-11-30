import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Lista desplegable ligada a un [TextEditingController]: los formularios arman
/// sus datos desde los controladores, así que elegir una opción escribe en él.
///
/// Con el menú abierto, teclear una letra (o varias seguidas, p. ej. "es")
/// salta a la primera opción que empieza así, como en un `<select>` del
/// navegador; repetir la misma letra pasa a la siguiente. Enter la elige.
class SelectorCatalogo extends StatefulWidget {
  const SelectorCatalogo({
    super.key,
    required this.controlador,
    required this.etiqueta,
    required this.opciones,
    this.habilitado = true,
    this.opcional = false,
    this.validar,
  });

  final TextEditingController controlador;
  final String etiqueta;
  final List<String> opciones;
  final bool habilitado;

  /// Permite dejar el campo sin valor (se ofrece "Sin especificar").
  final bool opcional;

  /// Regla sobre la opción elegida (null si no hay); por omisión solo exige elegir una si no es [opcional].
  final String? Function(String?)? validar;

  @override
  State<SelectorCatalogo> createState() => _SelectorCatalogoState();
}

class _SelectorCatalogoState extends State<SelectorCatalogo> {
  final _tipeo = _Tipeo();

  @override
  void dispose() {
    _tipeo.cerrar();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controlador,
    builder: (context, _) {
      final actual = widget.controlador.text.isEmpty
          ? null
          : widget.controlador.text;
      // Un valor guardado antes del catálogo se muestra tal cual para no perderlo.
      final lista = actual == null || widget.opciones.contains(actual)
          ? widget.opciones
          : [actual, ...widget.opciones];
      return DropdownButtonFormField<String>(
        // La clave lleva el valor: si cambia desde fuera (p. ej. al omitir un paso) se repinta.
        key: ValueKey(actual),
        initialValue: actual,
        isExpanded: true,
        menuMaxHeight: 320,
        decoration: InputDecoration(labelText: widget.etiqueta),
        items: [
          if (widget.opcional)
            const DropdownMenuItem<String>(
              value: null,
              child: Text('Sin especificar'),
            ),
          for (var i = 0; i < lista.length; i++)
            DropdownMenuItem(
              value: lista[i],
              child: _ItemTipeable(
                tipeo: _tipeo,
                indice: i,
                etiqueta: lista[i],
                child: Text(lista[i], overflow: TextOverflow.ellipsis),
              ),
            ),
        ],
        onChanged: widget.habilitado
            ? (v) => widget.controlador.text = v ?? ''
            : null,
        validator:
            widget.validar ??
            (v) => v == null && !widget.opcional ? 'Selecciona una opción.' : null,
      );
    },
  );
}

/// Minúsculas y sin acentos, para comparar lo tecleado con las opciones.
String _plegar(String texto) {
  const con = 'áéíóúüñ';
  const sin = 'aeiouun';
  final b = StringBuffer();
  for (final c in texto.toLowerCase().split('')) {
    final i = con.indexOf(c);
    b.write(i >= 0 ? sin[i] : c);
  }
  return b.toString();
}

/// Búsqueda al teclear mientras el menú está abierto. Las opciones del menú se
/// registran al montarse; el manejador de teclado solo existe mientras haya alguna.
class _Tipeo {
  static const _pausa = Duration(milliseconds: 900);

  final _opciones = <int, (String, BuildContext)>{};
  String _buffer = '';
  DateTime? _ultimaTecla;
  int? _ultimo;

  void registrar(int indice, String etiqueta, BuildContext contexto) {
    if (_opciones.isEmpty) {
      _buffer = '';
      _ultimo = null;
      HardwareKeyboard.instance.addHandler(_alTeclear);
    }
    _opciones[indice] = (_plegar(etiqueta), contexto);
  }

  void quitar(int indice, BuildContext contexto) {
    if (_opciones[indice]?.$2 == contexto) _opciones.remove(indice);
    if (_opciones.isEmpty) cerrar();
  }

  void cerrar() => HardwareKeyboard.instance.removeHandler(_alTeclear);

  List<int> _coinciden(String prefijo) =>
      ([
        for (final e in _opciones.entries)
          if (e.value.$1.startsWith(prefijo)) e.key,
      ]..sort());

  bool _alTeclear(KeyEvent evento) {
    final tecla = evento.character;
    if (evento is! KeyDownEvent ||
        tecla == null ||
        tecla.trim().isEmpty ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return false;
    }
    final ahora = DateTime.now();
    if (_ultimaTecla == null || ahora.difference(_ultimaTecla!) > _pausa) {
      _buffer = '';
    }
    _ultimaTecla = ahora;
    final letra = _plegar(tecla);
    _buffer += letra;
    var coinciden = _coinciden(_buffer);
    if (coinciden.isEmpty) {
      // Letra repetida o fuera de lo escrito: se reinicia con esta letra.
      _buffer = letra;
      coinciden = _coinciden(_buffer);
    }
    if (coinciden.isEmpty) return false;
    final siguiente = _buffer.length == 1 && _ultimo != null
        ? coinciden.firstWhere((i) => i > _ultimo!, orElse: () => coinciden.first)
        : coinciden.first;
    _ultimo = siguiente;
    _ir(siguiente);
    return false;
  }

  void _ir(int indice) {
    final contexto = _opciones[indice]?.$2;
    if (contexto == null || !contexto.mounted) return;
    // La opción tiene el foco del menú: se resalta y Enter la elige.
    Focus.of(contexto).requestFocus();
    Scrollable.ensureVisible(contexto, alignment: 0.5);
  }
}

/// Opción del menú que se da de alta en [_Tipeo]. Las copias que el botón
/// mantiene ocultas no cuentan: solo las del menú (una ruta emergente).
class _ItemTipeable extends StatefulWidget {
  const _ItemTipeable({
    required this.tipeo,
    required this.indice,
    required this.etiqueta,
    required this.child,
  });

  final _Tipeo tipeo;
  final int indice;
  final String etiqueta;
  final Widget child;

  @override
  State<_ItemTipeable> createState() => _ItemTipeableState();
}

class _ItemTipeableState extends State<_ItemTipeable> {
  bool _registrado = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_registrado && ModalRoute.of(context) is PopupRoute) {
      _registrado = true;
      widget.tipeo.registrar(widget.indice, widget.etiqueta, context);
    }
  }

  @override
  void dispose() {
    if (_registrado) widget.tipeo.quitar(widget.indice, context);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
