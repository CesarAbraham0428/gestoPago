import 'package:flutter/material.dart';

import '../../../core/format/formatters.dart';
import '../../../pagos/domain/entities/cuenta.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/ilustracion.dart';
import '../../../core/ui/monograma.dart';
import '../../../core/ui/notificaciones.dart';
import '../../../core/ui/tarjeta_debito.dart';
import '../../../core/ui/widgets_estado.dart';
import '../../application/clientes_controller.dart';
import '../../domain/entities/cliente_admin.dart';
import '../../domain/entities/filtros_cliente.dart';
import 'dialogo_deposito.dart';
import 'dialogo_filtros_cliente.dart';
import 'dialogo_estado.dart';

/// Panel de clientes (solo administradores): buscador y filtros arriba y una
/// cuadrícula de cards con nombre, correo y estado. Al elegir una card se abre
/// el detalle completo, desde donde se activa o desactiva la cuenta.
class ClientesPage extends StatefulWidget {
  const ClientesPage({
    super.key,
    required this.controller,
    required this.idSeleccionado,
    required this.alSeleccionar,
    required this.alVolver,
  });

  final ClientesController controller;
  final int? idSeleccionado;
  final ValueChanged<int> alSeleccionar;
  final VoidCallback alVolver;

  @override
  State<ClientesPage> createState() => _ClientesPageState();
}

class _ClientesPageState extends State<ClientesPage> {
  final _busqueda = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Cargar notifica a quien escucha al controlador (el menú); no puede ocurrir durante el build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.controller.esAdministrador != false)
        widget.controller.cargar();
    });
  }

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        if (widget.controller.esAdministrador == false) {
          return const VistaMensaje(
            icono: Icons.lock_outline,
            color: AppColors.coral,
            fondo: AppColors.coralTenue,
            titulo: 'Solo para administradores',
            detalle: 'Tu cuenta no tiene permiso para administrar clientes.',
          );
        }
        final id = widget.idSeleccionado;
        if (id != null) {
          return _Detalle(
            controller: widget.controller,
            cliente: widget.controller.porId(id),
            alVolver: widget.alVolver,
          );
        }
        return _PanelLista(
          controller: widget.controller,
          busqueda: _busqueda,
          alSeleccionar: widget.alSeleccionar,
        );
      },
    );
  }
}

// ---------------------------------------------------------------- lista

class _PanelLista extends StatelessWidget {
  const _PanelLista({
    required this.controller,
    required this.busqueda,
    required this.alSeleccionar,
  });

  final ClientesController controller;
  final TextEditingController busqueda;
  final ValueChanged<int> alSeleccionar;

  @override
  Widget build(BuildContext context) {
    final listo = controller.estado == EstadoClientes.listo;
    final buscador = TextField(
      controller: busqueda,
      onChanged: controller.buscar,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        isDense: true,
        hintText: 'Buscar por nombre, correo o RFC',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: busqueda.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Borrar búsqueda',
                icon: const Icon(Icons.close),
                onPressed: () {
                  busqueda.clear();
                  controller.buscar('');
                },
              ),
      ),
    );
    final inactivos = controller.total - controller.activos;
    final chips = SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _FiltroEstado(
            etiqueta: listo ? 'Todos (${controller.total})' : 'Todos',
            activo: controller.filtro == FiltroEstadoCliente.todos,
            alTocar: () => controller.filtrar(FiltroEstadoCliente.todos),
          ),
          _FiltroEstado(
            etiqueta: listo ? 'Activos (${controller.activos})' : 'Activos',
            activo: controller.filtro == FiltroEstadoCliente.activos,
            alTocar: () => controller.filtrar(FiltroEstadoCliente.activos),
          ),
          _FiltroEstado(
            etiqueta: listo ? 'Inactivos ($inactivos)' : 'Inactivos',
            activo: controller.filtro == FiltroEstadoCliente.inactivos,
            alTocar: () => controller.filtrar(FiltroEstadoCliente.inactivos),
          ),
        ],
      ),
    );

    return RefreshIndicator(
      onRefresh: () => controller.cargar(forzar: true),
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: buscador),
                      const SizedBox(width: 8),
                      _BotonFiltros(controller: controller),
                    ],
                  ),
                  _ResumenFiltros(controller: controller),
                  const SizedBox(height: 8),
                  chips,
                ],
              ),
            ),
          ),
          ..._contenido(context),
        ],
      ),
    );
  }

  List<Widget> _contenido(BuildContext context) {
    Widget relleno(Widget hijo) =>
        SliverFillRemaining(hasScrollBody: false, child: hijo);
    switch (controller.estado) {
      case EstadoClientes.inicial:
      case EstadoClientes.cargando:
        return [relleno(const VistaCargando(mensaje: 'Cargando clientes'))];
      case EstadoClientes.error:
        return [
          relleno(
            VistaMensaje(
              icono: Icons.cloud_off_outlined,
              color: AppColors.coral,
              fondo: AppColors.coralTenue,
              titulo: 'No pudimos cargar los clientes',
              detalle:
                  controller.error ??
                  'Revisa tu conexión e inténtalo de nuevo.',
              accion: () => controller.cargar(forzar: true),
            ),
          ),
        ];
      case EstadoClientes.listo:
        break;
    }
    final clientes = controller.visibles;
    if (clientes.isEmpty) {
      return [
        relleno(
          controller.total == 0 && controller.filtrosServidor.vacio
              ? const VistaMensaje(
                  icono: Icons.groups_outlined,
                  titulo: 'Aún no hay otros clientes',
                  detalle: 'Cuando alguien se registre, aparecerá aquí.',
                )
              : VistaMensaje(
                  icono: Icons.search_off,
                  titulo: 'Sin resultados',
                  detalle: 'Prueba con otro nombre o quita los filtros.',
                  etiquetaAccion: 'Quitar filtros',
                  accion: () {
                    busqueda.clear();
                    controller.buscar('');
                    controller.filtrar(FiltroEstadoCliente.todos);
                    if (!controller.filtrosServidor.vacio) {
                      controller.aplicarFiltros(const FiltrosCliente());
                    }
                  },
                ),
        ),
      ];
    }
    // Con la letra del sistema grande la card necesita más alto.
    final alto =
        200 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            // En teléfono, una columna: con dos las tarjetas quedan de ~150 px y el nombre no cabe.
            maxCrossAxisExtent: MediaQuery.sizeOf(context).width < 600
                ? 600
                : 280,
            mainAxisExtent: alto,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
          ),
          itemCount: clientes.length,
          itemBuilder: (context, i) => _TarjetaCliente(
            key: ValueKey(clientes[i].id),
            cliente: clientes[i],
            alTocar: () => alSeleccionar(clientes[i].id),
          ),
        ),
      ),
    ];
  }
}

/// Aplica [filtros] en el servidor; con [avisar] confirma el resultado con un aviso.
Future<void> _aplicarFiltros(
  ClientesController controller,
  FiltrosCliente filtros, {
  bool avisar = false,
}) async {
  await controller.aplicarFiltros(filtros);
  if (!avisar || filtros.vacio || controller.estado != EstadoClientes.listo)
    return;
  final n = controller.total;
  Notificaciones.info(
    'Filtros aplicados',
    detalle: n == 0
        ? 'Ningún cliente cumple los filtros.'
        : (n == 1 ? '1 cliente encontrado.' : '$n clientes encontrados.'),
    icono: Icons.filter_alt_outlined,
  );
}

/// Abre los filtros que aplica el servidor. En pantallas angostas es un icono con
/// insignia para dejar sitio al buscador; en anchas, un botón con texto.
class _BotonFiltros extends StatelessWidget {
  const _BotonFiltros({required this.controller});
  final ClientesController controller;

  @override
  Widget build(BuildContext context) {
    final n = controller.filtrosServidor.cantidad;
    final alTocar = controller.estado == EstadoClientes.cargando
        ? null
        : () async {
            final filtros = await pedirFiltrosCliente(
              context,
              controller.filtrosServidor,
            );
            if (filtros != null)
              await _aplicarFiltros(controller, filtros, avisar: true);
          };
    if (MediaQuery.sizeOf(context).width < 480) {
      return Badge(
        isLabelVisible: n > 0,
        label: Text('$n'),
        child: IconButton.filledTonal(
          tooltip: 'Filtros',
          onPressed: alTocar,
          icon: Icon(n == 0 ? Icons.tune : Icons.filter_alt),
        ),
      );
    }
    return n == 0
        ? OutlinedButton.icon(
            onPressed: alTocar,
            icon: const Icon(Icons.tune, size: 18),
            label: const Text('Filtros'),
          )
        : FilledButton.tonalIcon(
            onPressed: alTocar,
            icon: const Icon(Icons.filter_alt, size: 18),
            label: Text('Filtros ($n)'),
          );
  }
}

/// Franja con los filtros activos como chips que se quitan uno a uno y cuántos
/// clientes cumplen; no ocupa nada si no hay filtros.
class _ResumenFiltros extends StatelessWidget {
  const _ResumenFiltros({required this.controller});
  final ClientesController controller;

  static (IconData, String) _descripcion(CampoFiltro campo, Object valor) =>
      switch (campo) {
        CampoFiltro.numeroCuenta => (
          Icons.credit_card_outlined,
          'Cuenta ${cuentaEnmascarada(valor as String)}',
        ),
        CampoFiltro.correo => (Icons.mail_outline, valor as String),
        CampoFiltro.rfc => (Icons.receipt_long_outlined, 'RFC $valor'),
        CampoFiltro.curp => (Icons.fingerprint, 'CURP $valor'),
        CampoFiltro.desde => (
          Icons.event_outlined,
          'Desde ${formatoFecha(valor as DateTime)}',
        ),
        CampoFiltro.hasta => (
          Icons.event_outlined,
          'Hasta ${formatoFecha(valor as DateTime)}',
        ),
      };

  @override
  Widget build(BuildContext context) {
    final filtros = controller.filtrosServidor;
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      alignment: Alignment.topCenter,
      child: filtros.vacio
          ? const SizedBox(width: double.infinity)
          : _franja(context, filtros),
    );
  }

  Widget _franja(BuildContext context, FiltrosCliente filtros) {
    final tema = Theme.of(context).textTheme;
    final cargando = controller.estado == EstadoClientes.cargando;
    final total = controller.total;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 10),
      decoration: BoxDecoration(
        color: AppColors.marcaTenue.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.marca.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.filter_alt, size: 18, color: AppColors.marca),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  cargando
                      ? 'Buscando…'
                      : (total == 1 ? '1 cliente' : '$total clientes'),
                  style: tema.labelLarge?.copyWith(
                    color: AppColors.marca,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: cargando
                    ? null
                    : () => _aplicarFiltros(controller, const FiltrosCliente()),
                icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                label: const Text('Quitar todos'),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final e in filtros.puestos.entries)
                _chip(e.key, e.value, cargando, filtros),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(
    CampoFiltro campo,
    Object valor,
    bool cargando,
    FiltrosCliente filtros,
  ) {
    final (icono, texto) = _descripcion(campo, valor);
    return InputChip(
      avatar: Icon(icono, size: 16, color: AppColors.marca),
      label: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 220),
        child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      backgroundColor: AppColors.superficie,
      side: BorderSide(color: AppColors.marca.withValues(alpha: 0.3)),
      deleteIcon: const Icon(Icons.close, size: 16),
      deleteButtonTooltipMessage: 'Quitar filtro',
      onDeleted: cargando
          ? null
          : () => _aplicarFiltros(controller, filtros.sin(campo)),
    );
  }
}

class _FiltroEstado extends StatelessWidget {
  const _FiltroEstado({
    required this.etiqueta,
    required this.activo,
    required this.alTocar,
  });

  final String etiqueta;
  final bool activo;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(etiqueta),
        selected: activo,
        onSelected: (_) => alTocar(),
        side: BorderSide(color: activo ? AppColors.marca : AppColors.linea),
      ),
    );
  }
}

/// Color de la banda de una card: el del cliente si su cuenta está activa y un
/// gris si no, para que las cuentas inactivas se distingan de un vistazo.
Color _colorDe(ClienteAdmin c) =>
    c.activo ? Monograma.colorDe(c.nombre) : AppColors.tintaSuave;

class _TarjetaCliente extends StatefulWidget {
  const _TarjetaCliente({
    super.key,
    required this.cliente,
    required this.alTocar,
  });

  final ClienteAdmin cliente;
  final VoidCallback alTocar;

  @override
  State<_TarjetaCliente> createState() => _TarjetaClienteState();
}

class _TarjetaClienteState extends State<_TarjetaCliente> {
  var _encima = false;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final c = widget.cliente;
    final color = _colorDe(c);
    return Semantics(
      button: true,
      child: AnimatedSlide(
        offset: Offset(0, _encima ? -0.015 : 0),
        duration: const Duration(milliseconds: 160),
        child: Material(
          color: AppColors.superficie,
          elevation: _encima ? 8 : 1,
          shadowColor: color.withValues(alpha: 0.35),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: _encima
                  ? color.withValues(alpha: 0.4)
                  : AppColors.lineaSuave,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.alTocar,
            onHover: (v) => setState(() => _encima = v),
            hoverColor: color.withValues(alpha: 0.04),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 92,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.lerp(color, Colors.white, 0.86)!,
                        Color.lerp(color, Colors.white, 0.72)!,
                      ],
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        right: -24,
                        bottom: -36,
                        child: _Circulo(color: color, tamano: 110),
                      ),
                      Positioned(
                        left: -16,
                        top: -30,
                        child: _Circulo(color: color, tamano: 70),
                      ),
                      Center(child: _AvatarPersona(color: color, tamano: 60)),
                      Positioned(
                        right: 10,
                        top: 10,
                        child: _PildoraEstado(activo: c.activo),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.nombre,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: tema.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          c.correo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tema.bodySmall,
                        ),
                        const Spacer(),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Ver detalle',
                                style: tema.labelMedium?.copyWith(
                                  color: c.activo
                                      ? AppColors.marca
                                      : AppColors.tintaSuave,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.arrow_forward,
                              size: 18,
                              color: c.activo
                                  ? AppColors.marca
                                  : AppColors.tintaSuave,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Círculo blanco con el icono de una persona.
class _AvatarPersona extends StatelessWidget {
  const _AvatarPersona({required this.color, required this.tamano});
  final Color color;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: tamano,
        height: tamano,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Icon(Icons.person, color: color, size: tamano * 0.62),
      ),
    );
  }
}

class _PildoraEstado extends StatelessWidget {
  const _PildoraEstado({required this.activo});
  final bool activo;

  @override
  Widget build(BuildContext context) {
    final tono = activo ? AppColors.exito : AppColors.rechazo;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            activo ? Icons.check_circle : Icons.block,
            size: 13,
            color: tono,
          ),
          const SizedBox(width: 4),
          Text(
            activo ? 'Activa' : 'Inactiva',
            maxLines: 1,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: tono,
            ),
          ),
        ],
      ),
    );
  }
}

class _Circulo extends StatelessWidget {
  const _Circulo({required this.color, required this.tamano});
  final Color color;
  final double tamano;

  @override
  Widget build(BuildContext context) => Container(
    width: tamano,
    height: tamano,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color.withValues(alpha: 0.12),
    ),
  );
}

// -------------------------------------------------------------- detalle

class _Detalle extends StatefulWidget {
  const _Detalle({
    required this.controller,
    required this.cliente,
    required this.alVolver,
  });

  final ClientesController controller;
  final ClienteAdmin? cliente;
  final VoidCallback alVolver;

  @override
  State<_Detalle> createState() => _DetalleState();
}

class _DetalleState extends State<_Detalle> {
  int _pestana = 0; // 0 = información del usuario, 1 = cuentas bancarias

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final alVolver = widget.alVolver;
    final c = widget.cliente;
    if (c == null) {
      return controller.estado == EstadoClientes.cargando ||
              controller.estado == EstadoClientes.inicial
          ? const VistaCargando()
          : VistaMensaje(
              icono: Icons.search_off,
              titulo: 'No encontramos este cliente',
              detalle: 'Vuelve a la lista para elegir otro.',
              etiquetaAccion: 'Volver a clientes',
              accion: alVolver,
            );
    }
    final p = c.perfil;
    final d = p.domicilio;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: alVolver,
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: const Text('Volver a clientes'),
                ),
              ),
              const SizedBox(height: 8),
              _Banner(controller: controller, cliente: c),
              const SizedBox(height: 20),
              _Pestanas(
                seleccionada: _pestana,
                cuentas: p.cuentas.length,
                alCambiar: (i) => setState(() => _pestana = i),
              ),
              const SizedBox(height: 16),
              if (_pestana == 0) ...[
                _Seccion(
                  icono: Icons.manage_accounts_outlined,
                  titulo: 'Cuenta de usuario',
                  color: AppColors.indigo,
                  fondo: AppColors.indigoTenue,
                  filas: {
                    'Estado': c.activo ? 'Activa' : 'Inactiva',
                    'Rol': c.esAdministrador ? 'Administrador' : 'Cliente',
                    'Cliente desde': c.fechaAlta == null
                        ? null
                        : formatoFecha(c.fechaAlta!),
                  },
                ),
                _Seccion(
                  icono: Icons.badge_outlined,
                  titulo: 'Datos personales',
                  color: AppColors.marca,
                  fondo: AppColors.marcaTenue,
                  filas: {
                    'Primer nombre': p.primerNombre,
                    // Opcional: sin dato no se muestra la fila (igual que en Mi perfil).
                    if (p.segundoNombre?.trim().isNotEmpty ?? false)
                      'Segundo nombre': p.segundoNombre,
                    'Apellido paterno': p.apellidoPaterno,
                    'Apellido materno': p.apellidoMaterno,
                    'Fecha de nacimiento': formatoFecha(p.fechaNacimiento),
                    'Sexo': p.sexo,
                    'Estado civil': p.estadoCivil,
                    'Nacionalidad': p.nacionalidad,
                    'CURP': p.curp,
                    'RFC': p.rfc,
                  },
                ),
                _Seccion(
                  icono: Icons.contact_phone_outlined,
                  titulo: 'Contacto',
                  color: AppColors.turquesa,
                  fondo: AppColors.turquesaTenue,
                  filas: {
                    'Correo electrónico': p.correoElectronico,
                    'Teléfono móvil': formatoTelefono(p.telefonoMovil),
                    'Teléfono alternativo': p.telefonoAlternativo == null
                        ? null
                        : formatoTelefono(p.telefonoAlternativo!),
                  },
                ),
                _Seccion(
                  icono: Icons.work_outline,
                  titulo: 'Empleo',
                  color: AppColors.azul,
                  fondo: AppColors.azulTenue,
                  filas: {
                    'Ocupación': p.ocupacion,
                    'Empresa': p.empresa,
                    'Ingreso mensual': p.rangoIngreso,
                  },
                ),
                _Seccion(
                  icono: Icons.home_outlined,
                  titulo: 'Domicilio',
                  color: AppColors.ciruela,
                  fondo: AppColors.ciruelaTenue,
                  filas: {
                    'Calle y número': d?.lineaCalle,
                    'Colonia': d?.colonia,
                    'Código postal': d?.codigoPostal,
                    'Municipio': d?.municipio,
                    'Estado': d?.estado,
                    'País': d?.pais,
                  },
                ),
              ] else
                _PestanaCuentas(controller: controller, cliente: c),
            ],
          ),
        ),
      ),
    );
  }
}

/// Encabezado del detalle: persona, estado y el botón para activar o desactivar.
class _Banner extends StatelessWidget {
  const _Banner({required this.controller, required this.cliente});
  final ClientesController controller;
  final ClienteAdmin cliente;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final c = cliente;
    final cambiando = controller.cambiandoId == c.id;
    final avatar = _AvatarPersona(
      color: c.activo ? AppColors.marca : AppColors.tintaSuave,
      tamano: 72,
    );
    final textos = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          c.nombre,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: tema.titleLarge?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          c.correo,
          overflow: TextOverflow.ellipsis,
          style: tema.bodyMedium?.copyWith(color: Colors.white70),
        ),
        const SizedBox(height: 8),
        _PildoraEstado(activo: c.activo),
      ],
    );
    final boton = FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: c.activo ? AppColors.rechazo : AppColors.marca,
      ),
      onPressed: cambiando
          ? null
          : () => _alternarEstado(context, controller, c),
      icon: cambiando
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(c.activo ? Icons.block : Icons.check_circle_outline, size: 18),
      label: Text(c.activo ? 'Desactivar cuenta' : 'Reactivar cuenta'),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: c.activo
                ? const [AppColors.marca, AppColors.bosque]
                : const [Color(0xFF55625B), Color(0xFF2E3A33)],
          ),
        ),
        child: LayoutBuilder(
          builder: (context, restricciones) {
            if (restricciones.maxWidth < 520) {
              return Column(
                children: [
                  avatar,
                  const SizedBox(height: 12),
                  Align(alignment: Alignment.center, child: textos),
                  const SizedBox(height: 18),
                  SizedBox(width: double.infinity, child: boton),
                ],
              );
            }
            return Row(
              children: [
                avatar,
                const SizedBox(width: 18),
                Expanded(child: textos),
                const SizedBox(width: 12),
                boton,
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Pide confirmación y cambia el estado de la cuenta; el resultado sale como aviso.
Future<void> _alternarEstado(
  BuildContext context,
  ClientesController controller,
  ClienteAdmin c,
) async {
  final activar = !c.activo;
  final nombre = c.perfil.primerNombre;
  final confirmado = await confirmarCambioEstado(
    context,
    activar: activar,
    icono: Icons.login,
    titulo: activar
        ? '¿Reactivar la cuenta de $nombre?'
        : '¿Desactivar la cuenta de $nombre?',
    mensaje: activar
        ? 'Podrá iniciar sesión de nuevo y sus cuentas bancarias volverán a estar activas.'
        : 'No podrá iniciar sesión ni usar sus cuentas bancarias hasta que la reactives.',
    textoConfirmar: activar ? 'Reactivar' : 'Desactivar',
  );
  if (confirmado != true) return;
  final error = await controller.cambiarEstado(c, activo: activar);
  if (error == null) {
    Notificaciones.exito(
      activar ? 'Cuenta reactivada' : 'Cuenta desactivada',
      detalle: c.nombre,
    );
  } else {
    Notificaciones.error('No pudimos cambiar el estado', detalle: error);
  }
}

class _Tarjeta extends StatelessWidget {
  const _Tarjeta({required this.child});
  final Widget child;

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
      child: child,
    );
  }
}

class _TituloSeccion extends StatelessWidget {
  const _TituloSeccion({
    required this.icono,
    required this.titulo,
    required this.color,
    required this.fondo,
  });
  final IconData icono;
  final String titulo;
  final Color color;
  final Color fondo;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconoEnRecuadro(icono: icono, color: color, fondo: fondo, tamano: 36),
        const SizedBox(width: 12),
        Expanded(
          child: Text(titulo, style: Theme.of(context).textTheme.titleMedium),
        ),
      ],
    );
  }
}

/// Tarjeta con título y filas etiqueta/valor; un dato vacío se muestra como "—".
class _Seccion extends StatelessWidget {
  const _Seccion({
    required this.icono,
    required this.titulo,
    required this.filas,
    required this.color,
    required this.fondo,
  });
  final IconData icono;
  final String titulo;
  final Color color;
  final Color fondo;
  final Map<String, String?> filas;

  @override
  Widget build(BuildContext context) {
    return _Tarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _TituloSeccion(
            icono: icono,
            titulo: titulo,
            color: color,
            fondo: fondo,
          ),
          const SizedBox(height: 12),
          for (final e in filas.entries)
            FilaDato(
              etiqueta: e.key,
              valor: (e.value?.trim().isNotEmpty ?? false) ? e.value! : '—',
            ),
        ],
      ),
    );
  }
}

/// Separadores del detalle: la información del usuario y su parte bancaria.
class _Pestanas extends StatelessWidget {
  const _Pestanas({
    required this.seleccionada,
    required this.cuentas,
    required this.alCambiar,
  });
  final int seleccionada;
  final int cuentas;
  final ValueChanged<int> alCambiar;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.papel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.linea),
      ),
      child: Row(
        children: [
          Expanded(
            child: _Pestana(
              llave: const ValueKey('pestana-info'),
              icono: Icons.person_outline,
              texto: 'Información',
              activa: seleccionada == 0,
              alTocar: () => alCambiar(0),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _Pestana(
              llave: const ValueKey('pestana-cuentas'),
              icono: Icons.account_balance_outlined,
              texto: 'Cuentas bancarias',
              contador: cuentas,
              activa: seleccionada == 1,
              alTocar: () => alCambiar(1),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pestana extends StatelessWidget {
  const _Pestana({
    required this.llave,
    required this.icono,
    required this.texto,
    required this.activa,
    required this.alTocar,
    this.contador,
  });
  final Key llave;
  final IconData icono;
  final String texto;
  final bool activa;
  final VoidCallback alTocar;
  final int? contador;

  @override
  Widget build(BuildContext context) {
    final color = activa ? AppColors.marca : AppColors.tintaSuave;
    return Semantics(
      button: true,
      selected: activa,
      child: InkWell(
        key: llave,
        borderRadius: BorderRadius.circular(12),
        onTap: alTocar,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: activa ? AppColors.superficie : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            boxShadow: activa
                ? [
                    BoxShadow(
                      color: AppColors.bosque.withValues(alpha: 0.12),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icono, size: 18, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  texto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: color,
                    fontWeight: activa ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              if (contador != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: activa ? AppColors.marcaTenue : AppColors.lineaSuave,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$contador',
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: color, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Parte bancaria del cliente: un resumen y cada cuenta como tarjeta de débito
/// (con el saldo oculto), su estado y la acción para activarla o desactivarla.
class _PestanaCuentas extends StatelessWidget {
  const _PestanaCuentas({required this.controller, required this.cliente});
  final ClientesController controller;
  final ClienteAdmin cliente;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final cuentas = cliente.perfil.cuentas;
    final activas = cuentas.where((c) => c.activa).length;
    final inactivas = cuentas.length - activas;
    if (cuentas.isEmpty) {
      return _Tarjeta(
        child: Row(
          children: [
            const IconoEnRecuadro(
              icono: Icons.credit_card_off_outlined,
              color: AppColors.coral,
              fondo: AppColors.coralTenue,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Sin cuentas bancarias registradas.',
                style: tema.bodyMedium?.copyWith(color: AppColors.tintaSuave),
              ),
            ),
          ],
        ),
      );
    }
    // Todo en una sola tarjeta: el encabezado y, debajo, una sección por cuenta.
    return _Tarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconoEnRecuadro(
                icono: Icons.account_balance_outlined,
                color: AppColors.coral,
                fondo: AppColors.coralTenue,
                tamano: 44,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cuentas.length == 1
                          ? '1 cuenta bancaria'
                          : '${cuentas.length} cuentas bancarias',
                      style: tema.titleMedium,
                    ),
                    Text(
                      '$activas ${activas == 1 ? 'activa' : 'activas'} · '
                      '$inactivas ${inactivas == 1 ? 'inactiva' : 'inactivas'}',
                      style: tema.bodySmall?.copyWith(
                        color: AppColors.tintaSuave,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!cliente.activo) ...[
            const SizedBox(height: 14),
            const AvisoEstado(
              tono: Tono.aviso,
              icono: Icons.info_outline,
              texto:
                  'Reactiva al cliente para administrar sus cuentas bancarias.',
            ),
          ],
          for (var i = 0; i < cuentas.length; i++) ...[
            const SizedBox(height: 16),
            _CuentaBancaria(
              numero: i + 1,
              controller: controller,
              cliente: cliente,
              cuenta: cuentas[i],
            ),
          ],
        ],
      ),
    );
  }
}

/// Sección de una cuenta: el estado arriba a la derecha, la tarjeta de débito en
/// medio y la acción abajo a la derecha.
class _CuentaBancaria extends StatelessWidget {
  const _CuentaBancaria({
    required this.numero,
    required this.controller,
    required this.cliente,
    required this.cuenta,
  });
  final int numero;
  final ClientesController controller;
  final ClienteAdmin cliente;
  final Cuenta cuenta;

  @override
  Widget build(BuildContext context) {
    final activa = cuenta.activa;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.papel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.lineaSuave),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.credit_card_outlined,
                size: 18,
                color: AppColors.tintaSuave,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Cuenta $numero',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: AppColors.tintaSuave),
                ),
              ),
              _PildoraCuenta(activa: activa),
            ],
          ),
          const SizedBox(height: 16),
          // La tarjeta no cabe por debajo de ~340 px: en pantallas angostas se reduce entera.
          LayoutBuilder(
            builder: (context, caja) {
              final tarjeta = TarjetaDebito(
                numeroCuenta: cuenta.numeroCuenta,
                saldo: cuenta.saldo,
                activa: activa,
              );
              return caja.maxWidth >= 340
                  ? tarjeta
                  : FittedBox(child: SizedBox(width: 340, child: tarjeta));
            },
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              _BotonDeposito(
                controller: controller,
                cliente: cliente,
                cuenta: cuenta,
              ),
              _BotonCuenta(
                controller: controller,
                cliente: cliente,
                cuenta: cuenta,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Estado de la cuenta: un punto de color y el texto.
class _PildoraCuenta extends StatelessWidget {
  const _PildoraCuenta({required this.activa});
  final bool activa;

  @override
  Widget build(BuildContext context) {
    final tono = activa ? Tono.exito : Tono.neutro;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: tono.fondo,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: tono.texto,
              boxShadow: activa
                  ? [
                      BoxShadow(
                        color: tono.texto.withValues(alpha: 0.45),
                        blurRadius: 6,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            activa ? 'Activa' : 'Inactiva',
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: tono.texto, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Abre el modal para ingresar dinero a la cuenta. Igual que la activación, no
/// se ofrece con el cliente inactivo.
class _BotonDeposito extends StatelessWidget {
  const _BotonDeposito({
    required this.controller,
    required this.cliente,
    required this.cuenta,
  });
  final ClientesController controller;
  final ClienteAdmin cliente;
  final Cuenta cuenta;

  @override
  Widget build(BuildContext context) {
    final ocupado =
        controller.cambiandoId != null || controller.cambiandoCuenta != null;
    return FilledButton.icon(
      key: ValueKey('deposito-${cuenta.numeroCuenta}'),
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.marca,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      ),
      onPressed: !cliente.activo || ocupado
          ? null
          : () => _ingresarDinero(context, controller, cuenta),
      icon: const Icon(Icons.add_card_outlined, size: 18),
      label: const Text('Ingresar dinero'),
    );
  }
}

/// Pide el monto en el modal y lo abona; el resultado sale como aviso.
Future<void> _ingresarDinero(
  BuildContext context,
  ClientesController controller,
  Cuenta cuenta,
) async {
  final enmascarada = cuentaEnmascarada(cuenta.numeroCuenta);
  final monto = await pedirMontoDeposito(
    context,
    cuentaEnmascarada: enmascarada,
  );
  if (monto == null) return;
  final error = await controller.depositar(cuenta.numeroCuenta, monto: monto);
  if (error == null) {
    Notificaciones.exito(
      'Dinero ingresado',
      detalle: '${formatoMoneda(monto)} a la cuenta $enmascarada',
      icono: Icons.account_balance_wallet_outlined,
    );
  } else {
    Notificaciones.error('No pudimos ingresar el dinero', detalle: error);
  }
}

/// Activa o desactiva una cuenta bancaria. Con el cliente inactivo no se ofrece:
/// el servidor no permite activarla.
class _BotonCuenta extends StatelessWidget {
  const _BotonCuenta({
    required this.controller,
    required this.cliente,
    required this.cuenta,
  });
  final ClientesController controller;
  final ClienteAdmin cliente;
  final Cuenta cuenta;

  @override
  Widget build(BuildContext context) {
    if (controller.cambiandoCuenta == cuenta.numeroCuenta) {
      return const SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    final ocupado =
        controller.cambiandoId != null || controller.cambiandoCuenta != null;
    final color = cuenta.activa ? AppColors.rechazo : AppColors.exito;
    return OutlinedButton.icon(
      key: ValueKey('cuenta-${cuenta.numeroCuenta}'),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        backgroundColor: cuenta.activa
            ? AppColors.rechazoFondo
            : AppColors.exitoFondo,
        shape: const StadiumBorder(),
        side: BorderSide.none,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      ),
      onPressed: !cliente.activo || ocupado
          ? null
          : () => _alternarEstadoCuenta(context, controller, cuenta),
      icon: Icon(
        cuenta.activa
            ? Icons.credit_card_off_outlined
            : Icons.credit_score_outlined,
        size: 18,
      ),
      label: Text(cuenta.activa ? 'Desactivar' : 'Activar'),
    );
  }
}

/// Pide confirmación y cambia el estado de la cuenta bancaria; el resultado sale como aviso.
Future<void> _alternarEstadoCuenta(
  BuildContext context,
  ClientesController controller,
  Cuenta cuenta,
) async {
  final activar = !cuenta.activa;
  final enmascarada = cuentaEnmascarada(cuenta.numeroCuenta);
  final confirmado = await confirmarCambioEstado(
    context,
    activar: activar,
    icono: Icons.credit_card,
    titulo: activar
        ? '¿Activar la cuenta bancaria?'
        : '¿Desactivar la cuenta bancaria?',
    detalle: Align(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.papel,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.linea),
        ),
        child: Text(
          enmascarada,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: cifrasTabulares,
          ),
        ),
      ),
    ),
    mensaje: activar
        ? 'Su dueño podrá volver a realizar pagos con esta cuenta.'
        : 'Esta cuenta bancaria será desactivada y su dueño no podrá realizar pagos con ella. '
              'Podrá seguir iniciando sesión. ¿Deseas continuar?',
    textoConfirmar: activar ? 'Activar' : 'Desactivar',
  );
  if (confirmado != true) return;
  final error = await controller.cambiarEstadoCuenta(
    cuenta.numeroCuenta,
    activa: activar,
  );
  if (error == null) {
    Notificaciones.exito(
      activar ? 'Cuenta bancaria activada' : 'Cuenta bancaria desactivada',
      detalle: enmascarada,
      icono: activar ? Icons.lock_open_outlined : Icons.lock_outline,
    );
  } else {
    Notificaciones.error('No pudimos cambiar el estado', detalle: error);
  }
}
