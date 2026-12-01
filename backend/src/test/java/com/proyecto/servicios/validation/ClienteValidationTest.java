package com.proyecto.servicios.validation;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.proyecto.servicios.models.request.ClienteRequest;
import jakarta.validation.Validation;
import jakarta.validation.Validator;
import jakarta.validation.ValidatorFactory;
import org.junit.jupiter.api.*;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;
import com.proyecto.servicios.models.request.ClienteActualizacionRequest;
import com.fasterxml.jackson.core.JsonProcessingException;
import static org.junit.jupiter.api.Assertions.*;

class ClienteValidationTest {
    private static ValidatorFactory factory;
    private static Validator validator;
    private final ObjectMapper mapper = new ObjectMapper().findAndRegisterModules();

    @BeforeAll static void preparar() {
        factory = Validation.buildDefaultValidatorFactory();
        validator = factory.getValidator();
    }
    @AfterAll static void cerrar() { factory.close(); }

    private ObjectNode registro() throws Exception {
        return (ObjectNode) mapper.readTree("""
            {"primerNombre":"Ana","apellidoPaterno":"Pérez","apellidoMaterno":"Ruiz",
             "fechaNacimiento":"1990-01-01","curp":"PERA900101MDFRZN01","rfc":"PERA900101AB1",
             "sexo":"Femenino","nacionalidad":"Argentina","estadoCivil":"Soltero",
             "correoElectronico":"ana@example.com","telefonoMovil":"5512345678",
             "ocupacion":"Ingeniería","empresa":"Empresa","rangoIngreso":"$10,000 a $19,999",
             "domicilio":{"calle":"Reforma","numeroExterior":"10","colonia":"Centro",
             "municipio":"Cuauhtemoc","estado":"Ciudad de Mexico","codigoPostal":"06000","pais":"México"},
             "password":"Segura123!"}
            """);
    }

    @Test void aceptaOpcionalesOmitidosNacionalidadLibreYCerosIniciales() throws Exception {
        ClienteRequest request = mapper.treeToValue(registro(), ClienteRequest.class);
        assertTrue(validator.validate(request).isEmpty());
        assertEquals("Argentina", request.nacionalidad());
        assertEquals("5512345678", request.telefonoMovil());
        assertEquals("06000", request.domicilio().codigoPostal());
    }

    @ParameterizedTest
    @CsvSource({"primerNombre,A1", "primerNombre,' A '", "apellidoPaterno,'  '",
        "apellidoMaterno,Ruiz2", "segundoNombre,'  '", "curp,ABC", "rfc,ABC",
        "correoElectronico,invalido", "telefonoMovil,123456789", "telefonoAlternativo,12345678901",
        "telefonoMovil,0123456789", "telefonoMovil,1234567890", "telefonoMovil,5555555555",
        "telefonoMovil,5151515151", "telefonoMovil,2345678901", "telefonoAlternativo,9876543210",
        "nacionalidad,' '",
        "fechaNacimiento,2999-01-01"})
    void rechazaCampoInvalido(String campo, String valor) throws Exception {
        ObjectNode body = registro().put(campo, valor);
        assertTrue(validator.validate(mapper.treeToValue(body, ClienteRequest.class)).stream()
            .anyMatch(v -> v.getPropertyPath().toString().equals(campo)));
    }

    @Test void validaDomicilioAnidadoYLimitesDeLongitud() throws Exception {
        ObjectNode body = registro().put("primerNombre", "A".repeat(51))
            .put("correoElectronico", "a".repeat(95) + "@example.com");
        ((ObjectNode) body.get("domicilio")).put("codigoPostal", "6000");
        var errores = validator.validate(mapper.treeToValue(body, ClienteRequest.class));
        assertTrue(errores.stream().anyMatch(v -> v.getPropertyPath().toString().equals("primerNombre")));
        assertTrue(errores.stream().anyMatch(v -> v.getPropertyPath().toString().equals("correoElectronico")));
        assertTrue(errores.stream().anyMatch(v -> v.getPropertyPath().toString().equals("domicilio.codigoPostal")));
    }
    @ParameterizedTest
    @ValueSource(strings={"curp", "rfc", "numeroCuenta"})
    void actualizacionRechazaIdentificadoresInmutables(String campo) throws Exception {
        ObjectNode body = registro();
        body.remove("curp"); body.remove("rfc"); body.remove("password");
        body.put(campo, "no-permitido");
        assertThrows(JsonProcessingException.class, () -> mapper.treeToValue(body, ClienteActualizacionRequest.class));
    }

    @ParameterizedTest
    @ValueSource(strings={"ABC900101AB1", "PERA900101AB1"})
    void aceptaAmbasLongitudesDeRfcConFormatoValido(String rfc) throws Exception {
        var request = mapper.treeToValue(registro().put("rfc", rfc), ClienteRequest.class);
        assertTrue(validator.validate(request).isEmpty());
    }

    @Test void rechazaUnRangoDeIngresoQueNoExiste() throws Exception {
        ObjectNode body = registro().put("rangoIngreso", "Mucho dinero");
        assertThrows(JsonProcessingException.class, () -> mapper.treeToValue(body, ClienteRequest.class));
    }
    @ParameterizedTest
    @ValueSource(ints={2, 50})
    void aceptaLosLimitesInclusivosDeLongitudDelNombre(int longitud) throws Exception {
        var request = mapper.treeToValue(registro().put("primerNombre", "A".repeat(longitud)), ClienteRequest.class);
        assertTrue(validator.validate(request).isEmpty());
    }

    @ParameterizedTest
    @CsvSource({"primerNombre,A", "segundoNombre,J", "apellidoPaterno,L", "apellidoMaterno,L", "password,Segura#Clave2026", "password,Seg#1ab"})
    void rechazaNombresYApellidosDe1CaracterYPasswordsFueraDe8A12(String campo, String valor) throws Exception {
        ObjectNode body = registro().put(campo, valor);
        assertTrue(validator.validate(mapper.treeToValue(body, ClienteRequest.class)).stream()
            .anyMatch(v -> v.getPropertyPath().toString().equals(campo)));
    }

    @ParameterizedTest
    @CsvSource({"calle,Ab", "colonia,Ab", "municipio,Ab", "estado,Ab"})
    void textosDeDomicilioPidenDe3a80Caracteres(String campo, String valor) throws Exception {
        ObjectNode body = registro();
        ((ObjectNode) body.get("domicilio")).put(campo, valor);
        assertTrue(validator.validate(mapper.treeToValue(body, ClienteRequest.class)).stream()
            .anyMatch(v -> v.getPropertyPath().toString().equals("domicilio." + campo)));
        ((ObjectNode) body.get("domicilio")).put(campo, "A".repeat(81));
        assertFalse(validator.validate(mapper.treeToValue(body, ClienteRequest.class)).isEmpty());
        ((ObjectNode) body.get("domicilio")).put(campo, "A".repeat(80));
        assertTrue(validator.validate(mapper.treeToValue(body, ClienteRequest.class)).isEmpty());
    }

    @ParameterizedTest
    @ValueSource(strings = {"numeroExterior", "numeroInterior"})
    void numerosDeDomicilioPidenDe1a10Caracteres(String campo) throws Exception {
        ObjectNode body = registro();
        ((ObjectNode) body.get("domicilio")).put(campo, "12345678901");
        assertTrue(validator.validate(mapper.treeToValue(body, ClienteRequest.class)).stream()
            .anyMatch(v -> v.getPropertyPath().toString().equals("domicilio." + campo)));
        ((ObjectNode) body.get("domicilio")).put(campo, "1234567890");
        assertTrue(validator.validate(mapper.treeToValue(body, ClienteRequest.class)).isEmpty());
    }

    @Test void ocupacionIngresoYDomicilioSonOpcionales() throws Exception {
        ObjectNode body = registro();
        body.remove("estadoCivil"); body.remove("ocupacion"); body.remove("rangoIngreso"); body.remove("domicilio");
        assertTrue(validator.validate(mapper.treeToValue(body, ClienteRequest.class)).isEmpty());
    }

    @ParameterizedTest
    @ValueSource(strings = {"", "   "})
    void laEmpresaEsObligatoria(String valor) throws Exception {
        ObjectNode sin = registro();
        sin.remove("empresa");
        ObjectNode vacia = registro().put("empresa", valor);
        for (ObjectNode body : new ObjectNode[] {sin, vacia}) {
            assertTrue(validator.validate(mapper.treeToValue(body, ClienteRequest.class)).stream()
                .anyMatch(v -> v.getPropertyPath().toString().equals("empresa")));
        }
    }

    @Test void siSeCapturaElDomicilioDebeVenirCompleto() throws Exception {
        ObjectNode body = registro();
        ((ObjectNode) body.get("domicilio")).remove("municipio");
        assertTrue(validator.validate(mapper.treeToValue(body, ClienteRequest.class)).stream()
            .anyMatch(v -> v.getPropertyPath().toString().equals("domicilio.municipio")));
    }
}
