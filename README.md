# Certifica local

Aplicación independiente en Flutter para preparar archivos de Certifica 4.10, consultar CFDI y trabajar con datos fiscales. Inicia en producción. Sandbox es opcional para CFDI y Datos. La consulta de estado necesita confirmación. Los formularios y las llaves permanecen en el dispositivo.

Consulta la [matriz de integraciones](docs/integraciones-sat.md) y el [informe de validación](docs/validacion-local.md) antes de distribuir. Las pruebas locales no certifican la aceptación de trámites, el estado de revocación ni la cadena de confianza. No se incluyen credenciales o servicios de PAC.

## Menú y módulos

El [mapa de arquitectura](docs/arquitectura.md) describe la organización MVVM, las etapas del formulario, los servicios de plataforma y cómo registrar una nueva sección. La aplicación incluye inicio, buscador de trámites, verificación local y ayuda. La tipografía Inter se carga desde los recursos de la aplicación. El tema inicial sigue al sistema y se puede cambiar durante la sesión.

## Alcance de la verificación

No se ha localizado un entorno público de CertiSAT que simule la aceptación de solicitudes de e.firma y sellos. Los [CSD de prueba del Anexo 29](https://sat.gob.mx/minisitio/NormatividadRMFyRGCE/documentos2026/rmf/anexos/Anexo_29_RMF2026-09012026.pdf#page=13) pertenecen al proceso de certificación de CFDI. El [procedimiento de renovación](https://sat.gob.mx/minisitio/NormatividadRMFyRGCE/documentos2026/rmf/anexos/Anexo-2-RMF-2026_DOF-28122025.pdf#page=50) dirige al contribuyente a CertiSAT. No presentes archivos sintéticos en ese portal.

En Verificar puedes seleccionar un certificado de e.firma (.cer), una solicitud de e.firma (.req), una renovación (.ren) o un sobre de sellos (.sdg). La comprobación de un .sdg externo valida la firma del sobre y reconoce la cabecera ZIP. No analiza sus solicitudes internas. Los archivos se leen localmente con un máximo de 64 KB por selección. Este proceso no requiere la llave privada.

## Ejecución

Desde sat_certifica ejecuta `flutter pub get` y `flutter run` con el dispositivo seleccionado. Para navegador usa `flutter run -d chrome`. Para distribución usa `flutter build web --release --no-web-resources-cdn` y conserva el directorio de CanvasKit. La comprobación opcional `python -X utf8 tool/browser_smoke.py` requiere Playwright y Chrome en la máquina de desarrollo y usa un servidor temporal de bucle local. Sirve la versión web en HTTPS o localhost para disponer de aleatoriedad segura. La app no requiere JVM, ejecutables externos ni servidor de firma.

La misma pantalla y el mismo código Dart funcionan como base para Android, iOS, Windows, macOS, Linux y web. El formulario usa compute para ejecutar la operación en un isolate en plataformas nativas. En web compute utiliza el hilo principal y generar varias llaves puede pausar la interfaz. Los selectores leen bytes y guardan cada archivo o un ZIP de descarga. Ese ZIP contiene las llaves cifradas y las pistas en claro si se escribieron. No lo presentes como solicitud.

| Acción | Entradas | Resultado |
| --- | --- | --- |
| Alta | RFC, CURP de persona física, representante si corresponde, correo, contraseña nueva | .key y .req |
| Renovación con SAT ID | Persona física con autorización positiva, RFC, CURP, correo y nueva contraseña | .req y .key |
| Renovación | .cer vigente y .key del titular, contraseña actual, correo, contraseña nueva | .key nueva y .ren |
| Persona moral con representante | .cer de empresa, .cer y .key del representante registrado, contraseña actual, correo, contraseña nueva | .key nueva y .ren firmado por el representante |
| Sellos | e.firma del titular y hasta 30 sucursales con sus contraseñas | una .key por sucursal y un .sdg |
| Envío o revocación | acceso externo a [CertiSAT](https://aplicacionesc.mat.sat.gob.mx/certisat/) | el usuario completa el trámite en el portal |

En Renovación con SAT ID la casilla confirma la declaración del usuario. La aplicación no consulta el estado de autorización. El [procedimiento del SAT](https://wwwmat.sat.gob.mx/tramites/90298/solicitud-de-autorizacion-para-renovar-el-certificado-de-e.firma-a-traves-de-la-aplicacion-sat-id) requiere generar el .req después de recibir respuesta positiva. Para la [renovación de una empresa con e.firma vencida](https://sat.gob.mx/minisitio/NormatividadRMFyRGCE/documentos2026/rmf/anexos/Primera-Modificacion-Anexo-2-DOF-17072026.pdf#page=37) se comprueban localmente el plazo de un año y los datos del representante que figuran en el certificado. Se usa la fecha local del dispositivo.

La app descifra cada nueva llave y comprueba que su clave pública corresponde al CSR. Antes de ofrecer el resultado, revisa la firma del CSR, la firma del CMS cuando aplica y la integridad de su contenido. En Enviar renovación puedes comprobar localmente un .ren de Certifica 4.10. Una firma correcta demuestra integridad respecto a la clave incluida. No acredita la identidad del firmante ni la confianza en el emisor.

La descarga de un .ren no renueva por sí sola el certificado. Guarda la nueva llave antes de salir de la pantalla. El proyecto no automatiza sesiones, envíos ni revocaciones. El menú original de SolcediV2 incluye reenvío y renovación con representante. La [revocación](https://wwwmatnp.sat.gob.mx/tramites/16659/revoca-tu-certificado-de-e.firma) corresponde al portal.

## Mapa de la exportación

Rutas relativas a App Java/app/src/main/java.

- mx/a/a/a/f.java construye PKCS#10 DER con RSA de 2048 bits, SHA1withRSA y challengePassword 1.2.840.113549.1.9.7. El orden es 2.5.4.45 (RFC), 2.5.4.5 (CURP), ambos PrintableString, y 1.2.840.113549.1.9.1 (correo IA5String). En CSD se sustituye el correo por CN u O y OU en UTF8String. El separador de representante es ` / `. La semilla del desafío de alta usa 21 bytes seguros.
- mx/a/a/a/c.java y d.java generan PKCS#8 PBES2 con PBKDF2-HMAC-SHA1, 2048 iteraciones, 3DES-CBC y relleno PKCS#7. El original toma sal e IV de los desplazamientos 30 y 0 del PKCS#8. Dart usa 8 bytes aleatorios independientes para cada uno. SolcediV2 fija ISO-8859-1. La lectura también intenta UTF-8 y admite PBES2 con AES-128/256 CBC y PRF SHA-1 o SHA-256. No se migraron las variantes antiguas MD2/MD5 con DES.
- mx/a/a/a/a/a/c.java firma CMS SignedData BER con certificado, contenido, hora y resumen SHA-1. La renovación contiene el CSR. mx/a/a/a/i.java empaqueta los CSR de sucursales en ZIP antes de firmar. El ZIP no contiene llaves. Su compresión, orden y metadatos pueden variar.
- mx/sat/gob/f/m.java, mx/sat/gob/a.java y solcedi_mensajes.properties sustentan las reglas de fecha, formato, contraseña de 8 a 256 caracteres, pistas y sucursales. Hay diferencias en normalización de nombres, correo y mensajes. Las pistas son opcionales. La validación local no consulta registros del SAT.

Los algoritmos heredados se conservan para interoperabilidad con esta versión. Este código no ha pasado auditoría criptográfica. No uses certificados reales en pruebas. No hay garantía de aceptación por el portal.

## Comparación con [Certifica oficial](https://portalsat.plataforma.sat.gob.mx/certifica/)

En la revisión del 18 de diciembre de 2026 la descarga de 64 bits indicaba V 4.10. El SHA-256 del JAR era `4EF53C3798778F51DB0B9C75C5E73A890857F3DBB79A7E496DBF76B1BFCB45A6`. Las 219 clases bajo mx/ coincidían con la exportación. No se incluye el JAR en las compilaciones.

Con entradas de prueba equivalentes se comprobó la igualdad byte a byte del CSR de sello, el CMS de renovación y el CMS de sellos reutilizando el mismo ZIP. Para el CSR de e.firma se compararon el sujeto, la clave pública y el OID del desafío. El desafío aleatorio y la firma asociada varían entre ejecuciones. Dos alteraciones deliberadas del .ren de prueba fueron rechazadas.

## Verificación reproducible

- `flutter test` ejecuta pruebas de interfaz, validación, generación RSA y firma. `flutter test --platform chrome` ejecuta la suite en navegador.
- `pwsh -File tool/pruebas.ps1` usa Java 21, OpenSSL, Dart y las clases de la exportación local exclusivamente como herramientas de prueba. Genera datos sintéticos en build/ref, compara el CSR de sello y el CMS con entradas idénticas, lee una llave Dart con Java y verifica los sobres y la correspondencia entre cada CSR y su llave. OpenSSL usa -noverify porque el certificado de prueba es autofirmado. La firma del contenido sí se verifica.
- Los archivos de tool no se importan desde lib. Nunca coloques llaves reales en build/ref. Los archivos de prueba tienen contraseña pública y se regeneran en cada ejecución.
