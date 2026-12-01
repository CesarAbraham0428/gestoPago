package com.proyecto.servicios.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.proyecto.servicios.models.response.CodigoPostalResponse;
import com.proyecto.servicios.service.exception.NegocioException;
import jakarta.persistence.EntityManager;
import jakarta.persistence.Query;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;

class CodigoPostalServiceTest {

    private final EntityManager em = mock(EntityManager.class);
    private final Query query = mock(Query.class);
    private final CodigoPostalService service = new CodigoPostalService(em);

    private void tabla(List<Object[]> filas) {
        when(em.createNativeQuery(anyString())).thenReturn(query);
        when(query.setParameter("cp", "09810")).thenReturn(query);
        when(query.getResultList()).thenReturn((List) filas);
    }

    @Test
    void agrupaLasColoniasDelCodigoOrdenadasEnEspanol() {
        tabla(List.of(
                new Object[] {"Ciudad de México", "Iztapalapa", "Minerva"},
                new Object[] {"Ciudad de México", "Iztapalapa", "Álamos"},
                new Object[] {"Ciudad de México", "Iztapalapa", "Granjas Esmeralda"}));

        CodigoPostalResponse r = service.consultar("09810");

        assertEquals("Ciudad de México", r.estado());
        assertEquals("Iztapalapa", r.municipio());
        assertEquals(List.of("Álamos", "Granjas Esmeralda", "Minerva"), r.colonias());
    }

    @Test
    void codigoInexistenteEs404() {
        tabla(List.of());

        NegocioException e = assertThrows(NegocioException.class, () -> service.consultar("09810"));

        assertEquals(HttpStatus.NOT_FOUND, e.getStatus());
    }

    @Test
    void rechazaLoQueNoSeanCincoDigitosSinTocarLaBase() {
        for (String malo : new String[] {"9810", "098100", "abcde", "../../x", null}) {
            assertEquals(HttpStatus.BAD_REQUEST,
                    assertThrows(NegocioException.class, () -> service.consultar(malo)).getStatus());
        }
        verify(em, never()).createNativeQuery(anyString());
    }
}
