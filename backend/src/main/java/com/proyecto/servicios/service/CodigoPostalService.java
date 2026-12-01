package com.proyecto.servicios.service;

import com.proyecto.servicios.models.response.CodigoPostalResponse;
import com.proyecto.servicios.service.exception.NegocioException;
import jakarta.persistence.EntityManager;
import java.text.Collator;
import java.util.List;
import java.util.Locale;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Estado, municipio y colonias de un código postal, leídos de la tabla {@code codigos_postales} (catálogo de SEPOMEX). */
@Service
@Transactional(readOnly = true)
public class CodigoPostalService {

    private static final String POR_CODIGO =
            "select estado, municipio, colonia from codigos_postales where codigo_postal = :cp";

    private final EntityManager em;

    public CodigoPostalService(EntityManager em) {
        this.em = em;
    }

    @SuppressWarnings("unchecked")
    public CodigoPostalResponse consultar(String codigoPostal) {
        if (codigoPostal == null || !codigoPostal.matches("[0-9]{5}")) {
            throw new NegocioException(HttpStatus.BAD_REQUEST, "El código postal debe tener 5 dígitos");
        }
        List<Object[]> filas = em.createNativeQuery(POR_CODIGO).setParameter("cp", codigoPostal).getResultList();
        if (filas.isEmpty()) {
            throw new NegocioException(HttpStatus.NOT_FOUND, "No encontramos ese código postal");
        }
        Collator orden = Collator.getInstance(Locale.forLanguageTag("es-MX"));
        // Cada código pertenece a un solo estado y municipio en el catálogo; solo cambia la colonia.
        List<String> colonias = filas.stream().map(f -> (String) f[2]).sorted(orden).toList();
        return new CodigoPostalResponse(codigoPostal, (String) filas.get(0)[0], (String) filas.get(0)[1], colonias);
    }
}
