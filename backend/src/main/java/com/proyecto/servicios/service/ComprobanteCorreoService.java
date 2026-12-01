package com.proyecto.servicios.service;

import com.proyecto.servicios.entity.gestopago.Producto;
import com.proyecto.servicios.entity.sf.Cuenta;
import com.proyecto.servicios.entity.sf.Pago;
import com.proyecto.servicios.entity.sf.TipoNotificacion;
import com.proyecto.servicios.repositorys.gestopago.ProductoRepository;
import com.proyecto.servicios.repositorys.sf.PagoRepository;
import com.proyecto.servicios.repositorys.sf.UsuarioRepository;
import com.proyecto.servicios.service.ComprobantePdf.DatosComprobante;
import com.proyecto.servicios.service.NotificacionService.NotificacionCreada;
import java.time.ZoneId;
import java.util.Optional;
import java.util.concurrent.Executor;
import java.util.concurrent.Executors;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.event.TransactionalEventListener;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Envía por correo el comprobante en PDF cuando un pago queda APROBADO o RECHAZADO (los pagos en proceso no
 * generan comprobante). Se dispara con la misma notificación que ve el usuario, ya confirmada la transacción, y se
 * envía en otro hilo: la llamada HTTP al proveedor de correo no debe retrasar la respuesta del pago. Un fallo aquí
 * solo se registra: el pago ya quedó resuelto y el comprobante sigue disponible en la app.
 *
 * shortcut: sin reintentos ni cola; si Brevo falla, el correo se pierde. Añadir una tabla de envíos pendientes si
 * hace falta garantizarlo.
 */
@Service
@Slf4j
public class ComprobanteCorreoService {

    private final PagoRepository pagos;
    private final UsuarioRepository usuarios;
    private final ProductoRepository productos;
    private final EnviadorCorreo enviador;
    private final ComprobantePdf pdf;
    private final TransactionTemplate transaccion;
    private final Executor ejecutor;
    private final ZoneId zona;

    @Autowired
    public ComprobanteCorreoService(PagoRepository pagos, UsuarioRepository usuarios, ProductoRepository productos,
            EnviadorCorreo enviador, ComprobantePdf pdf,
            @Qualifier("sfTransactionManager") PlatformTransactionManager gestor,
            @Value("${gestopago.pagos.zona:America/Mexico_City}") String zona) {
        this(pagos, usuarios, productos, enviador, pdf, gestor, Executors.newFixedThreadPool(2, tarea -> {
            Thread hilo = new Thread(tarea, "comprobante-correo");
            hilo.setDaemon(true);
            return hilo;
        }), ZoneId.of(zona));
    }

    ComprobanteCorreoService(PagoRepository pagos, UsuarioRepository usuarios, ProductoRepository productos,
            EnviadorCorreo enviador, ComprobantePdf pdf, PlatformTransactionManager gestor, Executor ejecutor,
            ZoneId zona) {
        this.pagos = pagos;
        this.usuarios = usuarios;
        this.productos = productos;
        this.enviador = enviador;
        this.pdf = pdf;
        this.transaccion = new TransactionTemplate(gestor);
        this.transaccion.setReadOnly(true);
        this.ejecutor = ejecutor;
        this.zona = zona;
    }

    @TransactionalEventListener(fallbackExecution = true)
    public void alCrearNotificacion(NotificacionCreada evento) {
        String tipo = evento.notificacion().tipo();
        if (evento.notificacion().upc() != null && (tipo.equals(TipoNotificacion.PAGO_APROBADO.name())
                || tipo.equals(TipoNotificacion.PAGO_RECHAZADO.name()))) {
            ejecutor.execute(() -> enviar(evento.usuarioId(), evento.notificacion().upc()));
        }
    }

    void enviar(Integer usuarioId, String upc) {
        try {
            Correo correo = transaccion.execute(estado -> armar(usuarioId, upc));
            if (correo == null) {
                return;
            }
            enviador.enviar(correo.para(), correo.asunto(), correo.html(), correo.texto(),
                    "comprobante-" + upc + ".pdf", pdf.generar(correo.datos()));
            log.info("Comprobante enviado por correo: upc={}", upc);
        } catch (RuntimeException e) {
            log.warn("No se pudo enviar el comprobante por correo: upc={}, causa={}", upc, e.toString());
        }
    }

    private record Correo(String para, String asunto, String html, String texto, DatosComprobante datos) { }

    private Correo armar(Integer usuarioId, String upc) {
        Optional<Pago> encontrado = pagos.findByUpcAndUsuarioId(upc, usuarioId);
        Optional<String> destinatario = usuarios.findById(usuarioId).map(u -> u.getCorreo());
        if (encontrado.isEmpty() || destinatario.isEmpty()) {
            return null;
        }
        Pago pago = encontrado.get();
        Producto producto = productos.findFirstByIdProductoAndIdServicio(pago.getIdProducto(), pago.getIdServicio())
                .orElse(null);
        Cuenta cuenta = pago.getCuenta();
        boolean recarga = pago.getTelefono() != null;
        String telefono = pago.getTelefono();
        DatosComprobante datos = new DatosComprobante(pago.getEstado().name(),
                producto != null ? producto.getProducto() : "Pago de servicio",
                producto != null ? producto.getServicio() : null, pago.getIdServicio(),
                pago.getFechaCreacion().atZone(zona), pago.getMonto(),
                pago.getComisionCliente(), recarga ? "Celular" : (pago.getReferencia() != null ? "Referencia de pago"
                        : null),
                recarga ? formatoTelefono(telefono) : pago.getReferencia(), enmascarar(cuenta.getNumeroCuenta()),
                cuenta.getSaldo(), pago.getUpc(), pago.getIdTx(), pago.getNumAutorizacion(),
                producto != null ? producto.getLegend() : null);
        boolean aprobado = datos.estado().equals("APROBADO");
        String asunto = (aprobado ? "Pago confirmado" : "Pago rechazado") + " · " + datos.titulo() + " · GestoPago";
        String texto = PlantillaComprobanteCorreo.resumen(datos) + " Servicio: " + datos.titulo() + ". Costo: "
                + ComprobantePdf.dinero(datos.total()) + ". Referencia (UPC): " + upc
                + ". Adjuntamos tu comprobante en PDF.";
        String html = PlantillaComprobanteCorreo.html(datos);
        return new Correo(destinatario.get(), asunto, html, texto, datos);
    }

    private static String formatoTelefono(String telefono) {
        return telefono.length() == 10
                ? telefono.substring(0, 2) + " " + telefono.substring(2, 6) + " " + telefono.substring(6)
                : telefono;
    }

    private static String enmascarar(String numero) {
        return numero.length() < 4 ? numero : "•••• " + numero.substring(numero.length() - 4);
    }
}
