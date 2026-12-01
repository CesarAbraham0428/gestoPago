package com.proyecto.servicios.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.proyecto.servicios.entity.gestopago.Producto;
import com.proyecto.servicios.entity.sf.Cliente;
import com.proyecto.servicios.entity.sf.Cuenta;
import com.proyecto.servicios.entity.sf.EstadoPago;
import com.proyecto.servicios.entity.sf.Pago;
import com.proyecto.servicios.entity.sf.Usuario;
import com.proyecto.servicios.models.response.NotificacionResponse;
import com.proyecto.servicios.repositorys.gestopago.ProductoRepository;
import com.proyecto.servicios.repositorys.sf.PagoRepository;
import com.proyecto.servicios.repositorys.sf.UsuarioRepository;
import com.proyecto.servicios.service.NotificacionService.NotificacionCreada;
import java.math.BigDecimal;
import java.time.Instant;
import java.time.ZoneId;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.SimpleTransactionStatus;

class ComprobanteCorreoServiceTest {

    private static final String UPC = "ABCDE12345FGHIJ";

    private final PagoRepository pagos = mock(PagoRepository.class);
    private final UsuarioRepository usuarios = mock(UsuarioRepository.class);
    private final ProductoRepository productos = mock(ProductoRepository.class);
    private final EnviadorCorreo enviador = mock(EnviadorCorreo.class);
    private final PlatformTransactionManager gestor = mock(PlatformTransactionManager.class);
    private final ComprobanteCorreoService servicio = new ComprobanteCorreoService(pagos, usuarios, productos,
            enviador, new ComprobantePdf(), gestor, Runnable::run, ZoneId.of("America/Mexico_City"));

    @BeforeEach
    void preparar() {
        when(gestor.getTransaction(any())).thenReturn(new SimpleTransactionStatus());
        Cuenta cuenta = new Cuenta();
        cuenta.setNumeroCuenta("000000000000004821");
        cuenta.setSaldo(new BigDecimal("947.00"));
        cuenta.setCliente(new Cliente());
        Pago pago = new Pago();
        pago.setCuenta(cuenta);
        pago.setIdProducto(1);
        pago.setIdServicio(2);
        pago.setTelefono("5512345678");
        pago.setMonto(new BigDecimal("50.00"));
        pago.setUpc(UPC);
        pago.setEstado(EstadoPago.APROBADO);
        pago.setNumAutorizacion("AUT1");
        ReflectionTestUtils.setField(pago, "fechaCreacion", Instant.parse("2026-03-05T20:30:00Z"));
        when(pagos.findByUpcAndUsuarioId(UPC, 7)).thenReturn(Optional.of(pago));
        Usuario usuario = new Usuario();
        usuario.setCorreo("cliente@correo.mx");
        when(usuarios.findById(7)).thenReturn(Optional.of(usuario));
        Producto producto = new Producto();
        producto.setProducto("Recarga 50");
        producto.setServicio("Telcel");
        producto.setLegend("Vigencia 30 días");
        when(productos.findFirstByIdProductoAndIdServicio(1, 2)).thenReturn(Optional.of(producto));
    }

    private NotificacionCreada evento(String tipo, String upc) {
        return new NotificacionCreada(7, new NotificacionResponse(1, tipo, "t", "m", upc, false, Instant.now()));
    }

    @Test
    void unPagoAprobadoEnviaElPdfAlCorreoDelUsuario() {
        servicio.alCrearNotificacion(evento("PAGO_APROBADO", UPC));

        ArgumentCaptor<byte[]> pdf = ArgumentCaptor.forClass(byte[].class);
        verify(enviador).enviar(eq("cliente@correo.mx"), anyString(), anyString(), anyString(),
                eq("comprobante-" + UPC + ".pdf"), pdf.capture());
        assertEquals('%', (char) pdf.getValue()[0]);
    }

    @Test
    void unPagoRechazadoTambienEnviaElComprobante() {
        servicio.alCrearNotificacion(evento("PAGO_RECHAZADO", UPC));

        verify(enviador).enviar(eq("cliente@correo.mx"), anyString(), anyString(), anyString(), anyString(),
                any(byte[].class));
    }

    @Test
    void unPagoEnRevisionNoEnviaNada() {
        servicio.alCrearNotificacion(evento("PAGO_EN_REVISION", UPC));

        verify(enviador, never()).enviar(anyString(), anyString(), anyString(), anyString(), anyString(),
                any(byte[].class));
    }

    @Test
    void siFallaElEnvioNoSePropagaElError() {
        doThrow(new IllegalStateException("brevo")).when(enviador).enviar(anyString(), anyString(), anyString(),
                anyString(), anyString(), any(byte[].class));

        servicio.alCrearNotificacion(evento("PAGO_APROBADO", UPC));
    }

    @Test
    void sinElPagoDelUsuarioNoSeEnvia() {
        servicio.enviar(99, UPC);

        verify(enviador, never()).enviar(anyString(), anyString(), anyString(), anyString(), anyString(),
                any(byte[].class));
    }
}
