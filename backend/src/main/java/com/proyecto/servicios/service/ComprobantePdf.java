package com.proyecto.servicios.service;

import com.lowagie.text.Document;
import com.lowagie.text.DocumentException;
import com.lowagie.text.PageSize;
import com.lowagie.text.pdf.BaseFont;
import com.lowagie.text.pdf.PdfContentByte;
import com.lowagie.text.pdf.PdfGState;
import com.lowagie.text.pdf.PdfShading;
import com.lowagie.text.pdf.PdfWriter;
import java.awt.Color;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.math.BigDecimal;
import java.time.ZonedDateTime;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import org.springframework.stereotype.Component;

/**
 * Dibuja el comprobante como un ticket (mismo diseño y datos que el recibo de la app): banda de marca con el
 * resultado y el total, datos del pago, línea de corte con muescas y la referencia (UPC), transacción,
 * autorización y leyenda del producto.
 *
 * shortcut: el servicio se identifica con sus iniciales (el recibo de la app usa el logo si carga); añadir el
 * logo cuando haya dónde guardarlo en el servidor.
 */
@Component
public class ComprobantePdf {

    /** Lo que muestra el comprobante; los nulos se omiten, salvo la autorización que se muestra como "—". */
    public record DatosComprobante(String estado, String titulo, String servicio, Integer idServicio,
            ZonedDateTime fecha, BigDecimal monto, BigDecimal comision, String destinoEtiqueta, String destino,
            String cuenta, BigDecimal saldoDisponible, String upc, Long idTx, String numAutorizacion,
            String leyenda) {

        BigDecimal total() {
            return monto.add(comision);
        }
    }

    private static final Color PAPEL = new Color(0xF3F5F2);
    private static final Color TINTA = new Color(0x15201B);
    private static final Color TINTA_SUAVE = new Color(0x55625B);
    private static final Color LINEA = new Color(0xD8DFD9);
    private static final Color MARCA = new Color(0x0F5C47);
    private static final Color MARCA_OSCURA = new Color(0x0A4435);
    private static final Color LEYENDA_FONDO = new Color(0xEEF5F1);
    private static final Color MARCA_TENUE = new Color(0xDDEBE5);
    private static final Color PENDIENTE = new Color(0x8A5A00);
    private static final Color RECHAZO = new Color(0xA6261C);
    private static final Color[] FONDOS_MONOGRAMA = {new Color(0x1F4E5F), new Color(0x5B3A29), new Color(0x3D4A7A),
        new Color(0x6B2D4A), new Color(0x2F5D3A), new Color(0x7A4E12), new Color(0x4A3A6B), new Color(0x214E6B)};
    private static final String[] MESES = {"ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct",
        "nov", "dic"};

    private static final float PAGINA_ANCHO = PageSize.A4.getWidth();
    private static final float PAGINA_ALTO = PageSize.A4.getHeight();
    private static final float ANCHO = 470;
    // La tarjeta se dibuja en su propio espacio (x de 0 a ANCHO, y de 0 a su alto) y luego se amplía y centra.
    private static final float X = 0;
    private static final float ESCALA_MAXIMA = 1.3f;
    private static final float MARGEN_VERTICAL = 40;
    private static final float RELLENO = 28;
    private static final float CABECERA = 156;
    private static final float RADIO = 14;
    private static final float ANCHO_VALOR = 270;

    /** Estado visible: colores de la banda, encabezado y, si no fue aprobado, el motivo. */
    private record Visual(Color desde, Color hasta, String titulo, String motivo, Color tono, Color fondoTono) {

        static Visual de(String estado) {
            return switch (estado) {
                case "APROBADO" -> new Visual(MARCA, MARCA_OSCURA, "Compra confirmada", null, MARCA, MARCA_TENUE);
                case "RECHAZADO" -> new Visual(RECHAZO, new Color(0x7A1B13), "Pago rechazado",
                        "El proveedor del servicio no pudo procesar el pago, por lo que no se realizó ningún cargo. "
                                + "El importe ya está de vuelta en tu saldo.", RECHAZO, new Color(0xFBE3E0));
                default -> new Visual(PENDIENTE, new Color(0x5C3A00), "Pago pendiente",
                        "Estamos esperando la confirmación del proveedor del servicio. Si no se completa, te "
                                + "devolvemos el importe a tu saldo.", PENDIENTE, new Color(0xFBEBC8));
            };
        }
    }

    private record Fila(String etiqueta, List<String> lineas, boolean destacada) { }

    private final BaseFont normal;
    private final BaseFont negrita;
    private final com.lowagie.text.Image logo;

    public ComprobantePdf() {
        try (InputStream imagen = ComprobantePdf.class.getResourceAsStream("/comprobante/logo.png")) {
            logo = com.lowagie.text.Image.getInstance(imagen.readAllBytes());
            normal = BaseFont.createFont(BaseFont.HELVETICA, BaseFont.WINANSI, false);
            negrita = BaseFont.createFont(BaseFont.HELVETICA_BOLD, BaseFont.WINANSI, false);
        } catch (DocumentException | IOException e) {
            throw new IllegalStateException("No se pudieron cargar las fuentes del comprobante", e);
        }
    }

    public byte[] generar(DatosComprobante d) {
        ByteArrayOutputStream salida = new ByteArrayOutputStream();
        Document documento = new Document(PageSize.A4, 0, 0, 0, 0);
        try {
            PdfWriter escritor = PdfWriter.getInstance(documento, salida);
            documento.addTitle("Comprobante de pago " + d.upc());
            documento.addAuthor("GestoPago");
            documento.open();
            dibujar(escritor, escritor.getDirectContent(), d);
            escritor.setPageEmpty(false);
            documento.close();
        } catch (DocumentException e) {
            throw new IllegalStateException("No se pudo generar el PDF del comprobante", e);
        }
        return salida.toByteArray();
    }

    private void dibujar(PdfWriter escritor, PdfContentByte cb, DatosComprobante d) {
        Visual visual = Visual.de(d.estado());
        List<Fila> datos = filasDatos(d);
        List<Fila> referencias = filasReferencia(d);
        List<String> motivo = visual.motivo() == null ? List.of()
                : envolver(visual.motivo(), normal, 9, ANCHO - 2 * RELLENO - 44);

        float cuerpo = 24 + 40 + 18 + (motivo.isEmpty() ? 0 : 14 + 20 + motivo.size() * 12) + 16 + 12
                + altura(datos);
        List<String> leyenda = d.leyenda() == null || d.leyenda().isBlank() ? List.of()
                : envolver(d.leyenda(), normal, 9.5f, ANCHO - 2 * RELLENO - 32);
        float cajaLeyenda = leyenda.isEmpty() ? 0 : 14 + 22 + 8 + leyenda.size() * 13 + 12;
        float pie = 12 + altura(referencias) + (leyenda.isEmpty() ? 0 : 8 + cajaLeyenda) + 22;
        float alto = CABECERA + cuerpo + pie;
        float arriba = alto; // borde superior de la tarjeta; el inferior queda en y = 0
        float abajo = 0;

        cb.setColorFill(PAPEL);
        cb.rectangle(0, 0, PAGINA_ANCHO, PAGINA_ALTO);
        cb.fill();
        // Se amplía para aprovechar la hoja (sin pasar de lo que cabe) y se centra con el pie incluido.
        float escala = Math.min(ESCALA_MAXIMA, (PAGINA_ALTO - 2 * MARGEN_VERTICAL) / alto);
        cb.concatCTM(escala, 0, 0, escala, (PAGINA_ANCHO - ANCHO * escala) / 2,
                (PAGINA_ALTO - alto * escala) / 2);

        // Sombra y tarjeta blanca con borde fino.
        opacidad(cb, 0.07f);
        cb.setColorFill(Color.BLACK);
        cb.roundRectangle(X + 1, abajo - 3, ANCHO, alto, RADIO);
        cb.fill();
        opacidad(cb, 1f);
        cb.setColorFill(Color.WHITE);
        cb.setColorStroke(LINEA);
        cb.setLineWidth(0.8f);
        cb.roundRectangle(X, abajo, ANCHO, alto, RADIO);
        cb.fillStroke();

        cabecera(escritor, cb, d, visual, arriba);

        float y = arriba - CABECERA - 24; // borde superior del contenido
        monograma(cb, d, y);
        texto(cb, negrita, 13, TINTA, recortar(d.titulo(), negrita, 13, ANCHO - 2 * RELLENO - 52),
                X + RELLENO + 52, y - 17, PdfContentByte.ALIGN_LEFT);
        if (d.servicio() != null) {
            texto(cb, normal, 10, TINTA_SUAVE, recortar(d.servicio(), normal, 10, ANCHO - 2 * RELLENO - 52),
                    X + RELLENO + 52, y - 32, PdfContentByte.ALIGN_LEFT);
        }
        y -= 40 + 18;

        if (!motivo.isEmpty()) {
            float cajaAlto = 20 + motivo.size() * 12;
            cb.setColorFill(visual.fondoTono());
            cb.roundRectangle(X + RELLENO, y - cajaAlto, ANCHO - 2 * RELLENO, cajaAlto, 8);
            cb.fill();
            texto(cb, negrita, 11, visual.tono(), "i", X + RELLENO + 14, y - 22, PdfContentByte.ALIGN_CENTER);
            for (int i = 0; i < motivo.size(); i++) {
                texto(cb, normal, 9, visual.tono(), motivo.get(i), X + RELLENO + 30, y - 18 - i * 12,
                        PdfContentByte.ALIGN_LEFT);
            }
            y -= cajaAlto + 14;
        }

        y -= 16;
        y = filas(cb, datos, y);

        // Línea de corte con muescas en los bordes, como el ticket de la app.
        float corte = y - 12;
        cb.setColorFill(PAPEL);
        cb.setColorStroke(LINEA);
        cb.setLineWidth(0.8f);
        cb.circle(X, corte, 10);
        cb.fillStroke();
        cb.circle(X + ANCHO, corte, 10);
        cb.fillStroke();
        punteada(cb, X + 18, X + ANCHO - 18, corte);
        // Las muescas se dibujaron sobre el borde: se pinta encima la mitad que queda fuera de la tarjeta.
        cb.setColorFill(PAPEL);
        cb.rectangle(X - 12, corte - 12, 12, 24);
        cb.rectangle(X + ANCHO, corte - 12, 12, 24);
        cb.fill();

        float fin = filas(cb, referencias, corte - 12);
        if (!leyenda.isEmpty()) {
            leyenda(cb, leyenda, fin - 8, cajaLeyenda);
        }

        texto(cb, normal, 8.5f, TINTA_SUAVE, "Conserva este comprobante como respaldo de tu operación.",
                ANCHO / 2, abajo - 26, PdfContentByte.ALIGN_CENTER);
    }

    /** Párrafo en un recuadro verde apenas perceptible, con la forma del aviso de motivo. */
    private void leyenda(PdfContentByte cb, List<String> lineas, float arriba, float alto) {
        float x = X + RELLENO;
        cb.setColorFill(LEYENDA_FONDO);
        cb.roundRectangle(x, arriba - alto, ANCHO - 2 * RELLENO, alto, 8);
        cb.fill();
        cb.setColorStroke(MARCA);
        cb.setLineWidth(1f);
        cb.circle(x + 22, arriba - 19, 6.5f);
        cb.stroke();
        texto(cb, negrita, 10, MARCA, "i", x + 22, arriba - 22, PdfContentByte.ALIGN_CENTER);
        texto(cb, negrita, 10, MARCA, "Leyenda", x + 34, arriba - 22.5f, PdfContentByte.ALIGN_LEFT);
        for (int i = 0; i < lineas.size(); i++) {
            texto(cb, normal, 9.5f, TINTA, lineas.get(i), x + 16, arriba - 44 - i * 13, PdfContentByte.ALIGN_LEFT);
        }
    }

    private void cabecera(PdfWriter escritor, PdfContentByte cb, DatosComprobante d, Visual visual, float arriba) {
        float abajoCabecera = arriba - CABECERA;
        cb.saveState();
        cb.roundRectangle(X, arriba - 600, ANCHO, 600, RADIO); // recorta con las esquinas redondeadas de la tarjeta
        cb.clip();
        cb.newPath();
        cb.rectangle(X, abajoCabecera, ANCHO, CABECERA);
        cb.clip();
        cb.newPath();
        cb.paintShading(PdfShading.simpleAxial(escritor, X, arriba, X + ANCHO, abajoCabecera, visual.desde(),
                visual.hasta()));
        opacidad(cb, 0.08f);
        cb.setColorFill(Color.WHITE);
        cb.circle(X + ANCHO - 30, arriba - 30, 70);
        cb.fill();
        opacidad(cb, 1f);
        cb.restoreState();

        // Marca arriba a la derecha: el logo sobre un recuadro blanco, como en la app.
        float lado = 38;
        float lx = X + ANCHO - RELLENO - lado;
        float ly = arriba - 20 - lado;
        cb.setColorFill(Color.WHITE);
        cb.roundRectangle(lx, ly, lado, lado, 10);
        cb.fill();
        logo.scaleAbsolute(lado - 8, lado - 8);
        logo.setAbsolutePosition(lx + 4, ly + 4);
        try {
            cb.addImage(logo);
        } catch (DocumentException e) {
            throw new IllegalStateException("No se pudo dibujar el logo del comprobante", e);
        }
        texto(cb, negrita, 12, Color.WHITE, "GestoPago", lx - 9, ly + lado / 2 - 4, PdfContentByte.ALIGN_RIGHT);

        float cx = X + RELLENO + 14;
        float cy = arriba - 34;
        opacidad(cb, 0.2f);
        cb.setColorFill(Color.WHITE);
        cb.circle(cx, cy, 14);
        cb.fill();
        opacidad(cb, 1f);
        icono(cb, d.estado(), cx, cy);
        texto(cb, negrita, 13, Color.WHITE, visual.titulo(), cx + 24, cy - 4.5f, PdfContentByte.ALIGN_LEFT);
        texto(cb, negrita, 34, Color.WHITE, dinero(d.total()), X + RELLENO, arriba - 98, PdfContentByte.ALIGN_LEFT);
        opacidad(cb, 0.8f);
        texto(cb, normal, 10, Color.WHITE, fecha(d.fecha()), X + RELLENO, arriba - 122, PdfContentByte.ALIGN_LEFT);
        opacidad(cb, 1f);
    }

    private void icono(PdfContentByte cb, String estado, float cx, float cy) {
        cb.setColorStroke(Color.WHITE);
        cb.setLineWidth(2f);
        cb.setLineCap(PdfContentByte.LINE_CAP_ROUND);
        cb.setLineJoin(PdfContentByte.LINE_JOIN_ROUND);
        switch (estado) {
            case "APROBADO" -> {
                cb.moveTo(cx - 5.5f, cy);
                cb.lineTo(cx - 1.5f, cy - 4);
                cb.lineTo(cx + 6, cy + 4.5f);
            }
            case "RECHAZADO" -> {
                cb.moveTo(cx - 4.5f, cy - 4.5f);
                cb.lineTo(cx + 4.5f, cy + 4.5f);
                cb.moveTo(cx - 4.5f, cy + 4.5f);
                cb.lineTo(cx + 4.5f, cy - 4.5f);
            }
            default -> {
                cb.circle(cx, cy, 7);
                cb.moveTo(cx, cy + 4);
                cb.lineTo(cx, cy);
                cb.lineTo(cx + 3, cy - 2);
            }
        }
        cb.stroke();
    }

    private void monograma(PdfContentByte cb, DatosComprobante d, float arriba) {
        String nombre = d.servicio() != null ? d.servicio() : d.titulo();
        cb.setColorFill(colorDe(nombre));
        cb.roundRectangle(X + RELLENO, arriba - 40, 40, 40, 8);
        cb.fill();
        texto(cb, negrita, 14.5f, Color.WHITE, iniciales(nombre), X + RELLENO + 20, arriba - 25,
                PdfContentByte.ALIGN_CENTER);
    }

    private List<Fila> filasDatos(DatosComprobante d) {
        List<Fila> filas = new ArrayList<>();
        if (d.destino() != null && d.destinoEtiqueta() != null) {
            filas.add(fila(d.destinoEtiqueta(), d.destino(), false));
        }
        filas.add(fila("Importe", dinero(d.monto()), false));
        if (d.comision().signum() > 0) {
            filas.add(fila("Comisión", dinero(d.comision()), false));
            filas.add(fila("Total", dinero(d.total()), true));
        }
        if (d.cuenta() != null) {
            filas.add(fila("Cuenta", d.cuenta(), false));
        }
        if (d.saldoDisponible() != null) {
            filas.add(fila("Saldo disponible", dinero(d.saldoDisponible()), false));
        }
        return filas;
    }

    private List<Fila> filasReferencia(DatosComprobante d) {
        List<Fila> filas = new ArrayList<>();
        filas.add(fila("Referencia (UPC)", d.upc(), false));
        if (d.idTx() != null) {
            filas.add(fila("Transacción", String.valueOf(d.idTx()), false));
        }
        // Solo un pago aprobado tiene autorización.
        filas.add(fila("N° autorización", d.numAutorizacion() != null ? d.numAutorizacion() : "—", false));
        return filas;
    }

    private Fila fila(String etiqueta, String valor, boolean destacada) {
        return new Fila(etiqueta, envolver(valor, destacada ? negrita : normal, destacada ? 12 : 10.5f, ANCHO_VALOR),
                destacada);
    }

    private float altura(List<Fila> filas) {
        return (float) filas.stream().mapToDouble(f -> 12 + f.lineas().size() * 14).sum();
    }

    /** Dibuja las filas desde {@code y} hacia abajo y devuelve la y donde terminan. */
    private float filas(PdfContentByte cb, List<Fila> filas, float y) {
        float derecha = X + ANCHO - RELLENO;
        for (Fila f : filas) {
            texto(cb, normal, 10.5f, TINTA_SUAVE, f.etiqueta(), X + RELLENO, y - 14, PdfContentByte.ALIGN_LEFT);
            for (int i = 0; i < f.lineas().size(); i++) {
                texto(cb, negrita, f.destacada() ? 12 : 10.5f, TINTA, f.lineas().get(i), derecha, y - 14 - i * 14,
                        PdfContentByte.ALIGN_RIGHT);
            }
            y -= 12 + f.lineas().size() * 14;
        }
        return y;
    }

    private static void punteada(PdfContentByte cb, float desde, float hasta, float y) {
        cb.setColorStroke(LINEA);
        cb.setLineWidth(1.4f);
        cb.setLineDash(4, 4);
        cb.moveTo(desde, y);
        cb.lineTo(hasta, y);
        cb.stroke();
        cb.setLineDash(0);
    }

    private void texto(PdfContentByte cb, BaseFont fuente, float tamano, Color color, String texto, float x, float y,
            int alineacion) {
        cb.beginText();
        cb.setFontAndSize(fuente, tamano);
        cb.setColorFill(color);
        cb.showTextAligned(alineacion, texto, x, y, 0);
        cb.endText();
    }

    private static void opacidad(PdfContentByte cb, float valor) {
        PdfGState estado = new PdfGState();
        estado.setFillOpacity(valor);
        estado.setStrokeOpacity(valor);
        cb.setGState(estado);
    }

    /** Parte el texto en líneas de hasta {@code ancho} puntos; una palabra más larga se corta por caracteres. */
    private static List<String> envolver(String texto, BaseFont fuente, float tamano, float ancho) {
        List<String> lineas = new ArrayList<>();
        StringBuilder linea = new StringBuilder();
        for (String palabra : texto.strip().split("\\s+")) {
            String resto = palabra;
            while (fuente.getWidthPoint(resto, tamano) > ancho) {
                int corte = resto.length() - 1;
                while (corte > 1 && fuente.getWidthPoint(resto.substring(0, corte), tamano) > ancho) {
                    corte--;
                }
                if (linea.length() > 0) {
                    lineas.add(linea.toString());
                    linea.setLength(0);
                }
                lineas.add(resto.substring(0, corte));
                resto = resto.substring(corte);
            }
            String candidata = linea.length() == 0 ? resto : linea + " " + resto;
            if (linea.length() > 0 && fuente.getWidthPoint(candidata, tamano) > ancho) {
                lineas.add(linea.toString());
                linea.setLength(0);
                candidata = resto;
            }
            linea.setLength(0);
            linea.append(candidata);
        }
        if (linea.length() > 0) {
            lineas.add(linea.toString());
        }
        return lineas;
    }

    private static String recortar(String texto, BaseFont fuente, float tamano, float ancho) {
        String t = texto;
        while (t.length() > 1 && fuente.getWidthPoint(t, tamano) > ancho) {
            t = t.substring(0, t.length() - 1);
        }
        return t.equals(texto) ? t : t.stripTrailing() + "…";
    }

    static String dinero(BigDecimal valor) {
        return "$" + String.format(Locale.US, "%,.2f", valor);
    }

    static String fecha(ZonedDateTime f) {
        return "%d de %s %d, %02d:%02d".formatted(f.getDayOfMonth(), MESES[f.getMonthValue() - 1], f.getYear(),
                f.getHour(), f.getMinute());
    }

    /** Mismas iniciales y color que el monograma de la app, para que un servicio se vea igual en todas partes. */
    static String iniciales(String nombre) {
        List<String> partes = new ArrayList<>();
        for (String p : nombre.strip().split("\\s+")) {
            if (!p.isEmpty() && Character.isLetterOrDigit(p.charAt(0))) {
                partes.add(p);
            }
        }
        if (partes.isEmpty()) {
            return "?";
        }
        if (partes.size() == 1) {
            String p = partes.get(0);
            return p.substring(0, Math.min(2, p.length())).toUpperCase(Locale.ROOT);
        }
        return ("" + partes.get(0).charAt(0) + partes.get(1).charAt(0)).toUpperCase(Locale.ROOT);
    }

    static Color colorDe(String nombre) {
        int hash = 0;
        for (char c : nombre.toLowerCase(Locale.ROOT).toCharArray()) {
            hash = (hash * 31 + c) & 0x7fffffff;
        }
        return FONDOS_MONOGRAMA[hash % FONDOS_MONOGRAMA.length];
    }
}
