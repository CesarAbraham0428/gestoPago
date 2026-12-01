package com.proyecto.servicios.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.lowagie.text.pdf.PdfReader;
import com.lowagie.text.pdf.parser.PdfTextExtractor;
import com.proyecto.servicios.service.ComprobantePdf.DatosComprobante;
import java.io.IOException;
import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import org.junit.jupiter.api.Test;

class ComprobantePdfTest {

    private final ComprobantePdf pdf = new ComprobantePdf();

    static DatosComprobante datos(String estado, String autorizacion, String leyenda) {
        return new DatosComprobante(estado, "Recarga 50", "Telcel", 1,
                ZonedDateTime.of(2026, 3, 5, 14, 30, 0, 0, ZoneId.of("America/Mexico_City")),
                new BigDecimal("50.00"), new BigDecimal("3.00"), "Celular", "55 1234 5678", "•••• 4821",
                new BigDecimal("947.00"), "ABCDE12345FGHIJ", 77L, autorizacion, leyenda);
    }

    private String texto(byte[] bytes) throws IOException {
        PdfReader lector = new PdfReader(bytes);
        try {
            return new PdfTextExtractor(lector).getTextFromPage(1);
        } finally {
            lector.close();
        }
    }

    @Test
    void elComprobanteAprobadoTraeReferenciaAutorizacionYLeyenda() throws IOException {
        byte[] bytes = pdf.generar(datos("APROBADO", "AUT-998877", "Vigencia 30 días. Aplican restricciones."));

        assertEquals("%PDF", new String(bytes, 0, 4, StandardCharsets.US_ASCII));
        String t = texto(bytes);
        assertTrue(t.contains("Compra confirmada"), t);
        assertTrue(t.contains("$53.00"), t);
        assertTrue(t.contains("Referencia (UPC)"), t);
        assertTrue(t.contains("ABCDE12345FGHIJ"), t);
        assertTrue(t.contains("AUT-998877"), t);
        assertTrue(t.contains("Leyenda"), t);
        assertTrue(t.contains("Vigencia 30 días"), t);
        assertTrue(t.contains("•••• 4821"), t);
    }

    @Test
    void elComprobanteRechazadoExplicaElMotivoYMarcaLaAutorizacionVacia() throws IOException {
        String t = texto(pdf.generar(datos("RECHAZADO", null, null)));

        assertTrue(t.contains("Pago rechazado"), t);
        assertTrue(t.contains("ningún cargo"), t);
        assertTrue(t.contains("N° autorización"), t);
        assertTrue(t.contains("—"), t);
    }

    @Test
    void unaLeyendaLargaSeEnvuelveSinFallar() throws IOException {
        String larga = "Palabra ".repeat(80) + "X".repeat(120);

        assertTrue(texto(pdf.generar(datos("APROBADO", "A1", larga))).contains("Palabra"));
    }
}
