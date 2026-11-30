package com.proyecto.servicios.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.proyecto.servicios.models.response.CatalogosResponse;
import jakarta.persistence.EntityManager;
import jakarta.persistence.Query;
import java.util.List;
import org.junit.jupiter.api.Test;

class CatalogoServiceTest {

    private final EntityManager em = mock(EntityManager.class);
    private final CatalogoService service = new CatalogoService(em);

    private Query consulta(String sql, List<?> resultado) {
        Query query = mock(Query.class);
        when(em.createNativeQuery(sql)).thenReturn(query);
        when(query.setParameter(anyString(), org.mockito.ArgumentMatchers.any())).thenReturn(query);
        when(query.setMaxResults(1)).thenReturn(query);
        when(query.getResultList()).thenReturn((List) resultado);
        return query;
    }

    @Test
    void obtenerDevuelveLasTresListasOrdenadasAlfabeticamenteEnEspanol() {
        consulta("select nombre from paises", List.of("Zambia", "Bélgica", "Belice"));
        consulta("select nombre from nacionalidades", List.of("Mexicana", "Argentina"));
        consulta("select nombre from ocupaciones", List.of());

        CatalogosResponse respuesta = service.obtener();

        assertEquals(List.of("Bélgica", "Belice", "Zambia"), respuesta.paises());
        assertEquals(List.of("Argentina", "Mexicana"), respuesta.nacionalidades());
        assertTrue(respuesta.ocupaciones().isEmpty());
    }

    @Test
    void existeConsultaCadaCatalogoPorNombreComoParametro() {
        Query pais = consulta("select 1 from paises where nombre = :nombre", List.of(1));
        consulta("select 1 from nacionalidades where nombre = :nombre", List.of(1));
        consulta("select 1 from ocupaciones where nombre = :nombre", List.of());

        assertTrue(service.existePais("México"));
        assertTrue(service.existeNacionalidad("Mexicana"));
        assertFalse(service.existeOcupacion("Inexistente"));
        verify(pais).setParameter("nombre", "México");
    }
}
