package com.proyecto.servicios.service;

import com.proyecto.servicios.models.response.CatalogosResponse;
import jakarta.persistence.EntityManager;
import java.text.Collator;
import java.util.List;
import java.util.Locale;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Catálogos de países, nacionalidades y ocupaciones (tablas {@code paises}, {@code nacionalidades}, {@code ocupaciones}). */
@Service
@Transactional(readOnly = true)
public class CatalogoService {

    // Consultas completas y constantes: nada del SQL se arma con texto variable (el nombre buscado va como parámetro).
    private static final String PAISES = "select nombre from paises";
    private static final String NACIONALIDADES = "select nombre from nacionalidades";
    private static final String OCUPACIONES = "select nombre from ocupaciones";
    private static final String EXISTE_PAIS = "select 1 from paises where nombre = :nombre";
    private static final String EXISTE_NACIONALIDAD = "select 1 from nacionalidades where nombre = :nombre";
    private static final String EXISTE_OCUPACION = "select 1 from ocupaciones where nombre = :nombre";

    private final EntityManager em;

    public CatalogoService(EntityManager em) {
        this.em = em;
    }

    public CatalogosResponse obtener() {
        return new CatalogosResponse(nombres(PAISES), nombres(NACIONALIDADES), nombres(OCUPACIONES));
    }

    public boolean existePais(String nombre) {
        return existe(EXISTE_PAIS, nombre);
    }

    public boolean existeNacionalidad(String nombre) {
        return existe(EXISTE_NACIONALIDAD, nombre);
    }

    public boolean existeOcupacion(String nombre) {
        return existe(EXISTE_OCUPACION, nombre);
    }

    @SuppressWarnings("unchecked")
    private List<String> nombres(String consulta) {
        List<String> nombres = em.createNativeQuery(consulta).getResultList();
        // En español, "Bélgica" va junto a "Belice" y no después de la Z como en un orden por bytes.
        Collator orden = Collator.getInstance(Locale.forLanguageTag("es-MX"));
        return nombres.stream().sorted(orden).toList();
    }

    private boolean existe(String consulta, String nombre) {
        return !em.createNativeQuery(consulta)
                .setParameter("nombre", nombre).setMaxResults(1).getResultList().isEmpty();
    }
}
