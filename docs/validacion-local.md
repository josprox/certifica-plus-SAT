# Informe de validación de Certifica

## Resultados de esta compilación

| Prueba | Resultado | Qué permite concluir |
| --- | --- | --- |
| Chrome con Playwright | Versión web compilada aprobada en el recorrido de tool/browser_smoke.py | Inicio sin solicitudes externas, descarga del control de dos entregas pendientes y conciliación de dos ZIP ficticios asignados desde el selector, conciliación de retenciones en ambos órdenes de importación y revisión de los TXT descargados con el periodo completo y con un millonésimo de diferencia, descarga de resúmenes de pedimento y partida con fecha de referencia, registro de manifestación con número de operación de 19 dígitos intacto, actualización de manifestación, lectura de un COVE con adenda y descarga de totales separados sin el domicilio de prueba, lectura de un acuse sintético de VUCEM y descarga de su informe sin el contenido de acuseDocumento ni atribución de operación, cruce de retención extranjera desde XML y QR con enlace al portal separado, cruce QR → XML de CFDI y bloqueo por diferencia de importe en XML → QR, lectura local de un PNG con formato SIAT y rechazo de otro dominio, acceso de recuperación visible, advertencia de certificado de prueba y cotejo del RFC en producción, cambio de un XML dentro del periodo a otro fuera de él, acceso público 32-D visible, lectura de rechazo y conciliación de un XML desde el selector de archivos, vaciado de registros, selección de Canadá desde el buscador DIOT y cotejo byte a byte del TXT descargado con dos filas sintéticas de 54 campos, importación de acuse 201 y verificación del TXT descargado, selección conjunta de dos CFDI sintéticos en orden inverso, confirmación y comprobación del emisor, UUID, motivo 01 y folio sustituto en el borrador descargado sin firma, exportación y lectura del XML sin firma del receptor con ambos RFC comprobados, captura guiada de 1.25 unidades a 100.123456 MXN con descuento de 5.15 MXN y lectura del XML descargado (base 120.00432, IVA 19.200691, total 139.20, sin sello ni certificado), invalidación de la primera descarga al cambiar retenciones y revisión del segundo XML (ISR 12.00, IVA retenido 12.80, total 114.40), conservar y descartar un RFC, activar Sandbox y regresar a producción al recargar |
| XMLDSig de Sandbox | Tres documentos generados por Dart nativo y tres descargados desde Chrome. Los seis coinciden con los perfiles de firma de python-satcfdi y se verificaron con SignedXml de .NET. Se rechazaron los seis cambios de UUID | Cancelación de CFDI, cancelación de retenciones y respuesta del receptor. Certificados de demostración distintos. Chrome también descargó el borrador sellado de Sandbox y verificó los dos sellos del ejemplo de timbrado. Producción sigue generando los borradores sin firma. No demuestra confianza de certificados ni aceptación remota. |
| Sustitución de CFDI | Pruebas con CFDI sintéticos 3.3 y 4.0 y comparación de los borradores mediante dart tool/check_cancellation.dart | Se comprueban ambos órdenes, rechazo de vínculos en adendas o namespaces ajenos, ciclos, emisores distintos, filas repetidas y separación de los formularios de CFDI y retenciones. No se envían cancelaciones. |
| Foco en Cancelación → Receptor | Clic directo verificado en Chrome a 1280 × 900 y pulsación en Flutter a 360, 768 y 1440 px | Después de descartar una captura extensa de Crear XML, el origen vertical del primer campo se reportaba a 453 px frente a 404 px visibles. Con el desplazamiento independiente por herramienta, ambos coinciden en 404 px. Se pulsaron los tres campos por separado y se comprobaron RfcReceptor, RfcPacEnviaSolicitud, UUID y Respuesta en el XML. |
| Paquetes de retenciones | 29 XML de python-satcfdi, 25 de versión 1.0 y 4 de versión 2.0 | 21 conciliados con sus TXT sintéticos, 6 sin RFC comparable, 2 con sellos discordantes rechazados. En los 27 admitidos se detectó la alteración del importe retenido en un millonésimo. No se usaron metadatos descargados de una cuenta del SAT. |
| DIOT v2 | Coincidencia en 54 campos para un proveedor nacional ficticio con python -B tool/check_diot.py | Se contrasta la posición de cada campo con el árbol sintáctico de python-satcfdi, sin ejecutar el paquete. El control de importes, los empates de redondeo, las 249 claves del catálogo DIOT, los datos extranjeros y la edición a 360, 768 y 1440 px se prueban aparte. Falta importar en el portal. |
| Flutter | 163 pruebas aprobadas | Flujos, lógica local, manejo de errores, navegación, ambientes y pantallas simuladas |
| Dart | Sin hallazgos en lib, test y tool | Análisis estático del código |
| XSLT local frente a Dart | Coincidieron 239 originales y 35 cadenas de timbre | Igualdad de hashes SHA-256 del texto UTF-8 en las muestras incluidas |
| Firma de certificados X.509 | 120 archivos con certificado legible frente a OpenSSL, sin discrepancias. 114 controles con la firma alterada rechazados | 102 coincidencias con AC_4096_2018, 10 con AC_UAT_2022, una con AC4_SAT, una con AC5_SAT y seis sin coincidencia. Son muestras por archivo, no certificados únicos. Se verificaron las firmas hasta las cuatro raíces locales, sin determinar confianza oficial ni revocación |
| Fechas de emisión | 228 comparaciones con OpenSSL sin discrepancias en 114 archivos | 112 dentro de la vigencia temporal en ambos extremos y 2 fuera. Se usaron UTC−5 y UTC−8 si el XML no especificaba el huso. Se probaron aparte horas ambiguas y límites exactos |
| Proveedor de certificación | Casos sintéticos PAC y MEGAPAC | Distingue RFC coincidente, diferente y ausente. No acredita autorización del proveedor |
| Identidad del emisor | RFC coincidente y RFC sustituido detectados en test_finkok_issue.xml | El certificado de prueba se identifica por separado |
| OpenSSL frente a Dart | 119 firmas verificadas y 13 rechazadas, sin discrepancias | Verificación de las firmas del emisor disponibles en los ejemplos. No acredita confianza en la autoridad emisora |
| XSD de referencia frente a las reglas locales | 417 comparaciones, 393 aceptadas y 24 rechazadas, sin discrepancias | Los documentos y complementos conocidos se contrastan por separado. La muestra no cubre todas las combinaciones |
| Java y OpenSSL | 6 solicitudes con sus llaves y 4 sobres CMS verificados | Coincidencia en los elementos comparados, rechazo de alteraciones y de una llave ajena. Material sintético |
| Archivos en python-satcfdi | 6 REQ, 2 REN, 2 SDG, 5 CSV y una lista 69-B | El lector Dart interpreta los formatos comprobados |
| E-Document de VUCEM | 398 casos sintéticos comparados con el XSD, con 380 rechazos coincidentes | 16 resultados sin errores y 2 con indicador de error. Incluye pruebas de orden, cardinalidad, fechas, booleanos y decimales. |
| Pedimentos y manifestación | 1,232 variantes sintéticas con 1,172 rechazos coincidentes | 963 de pedimento, 244 de partida, 15 de registro y 10 de actualización. De las 60 con estructura válida, 9 se marcaron para revisión y 51 se leyeron sin alertas. |
| Acuses de VUCEM | 288 casos sintéticos comparados con el XSD, 228 rechazados por ambos lectores | De los 60 válidos para el XSD, la app señaló 36 con errores y 24 sin errores según sus campos. No se utilizaron credenciales ni acuses privados. |
| VUCEM | Cinco WSDL incluidos, tres recuperados de los servicios y dos históricos recuperados del paquete oficial | E-Document, Manifestación de Valor y consulta de acuses disponibles. Pedimento completo y partida devolvieron HTTP 503 al reintentar. Sin operaciones autenticadas |
| Preparación de cancelaciones | Dos ejemplos de CFDI y retenciones, cuatro folios cotejados | Estructura antes de la firma. Sin solicitudes reales |
| Prueba local de ambos sellos | Firma de emisor y de timbre verificadas por separado con certificados efímeros | Al cambiar la leyenda del timbre falla su firma. Se detecta una referencia al sello equivocado |
| Flujo de producción | Captura guiada a 360, 768 y 1440 píxeles, confirmación de envío, bloqueo de UUID de muestra y aviso al descartar | Pruebas automatizadas con datos ficticios |
| Página SIAT guardada | 15 campos coincidentes, conteo de regímenes y rechazo de la página sin datos | Importación del HTML conocido. No se envió un idCIF |
| SW Sapien en línea | Vigente, Cancelado y rechazo 601 por importe alterado | Solo ejemplos públicos del proveedor |
| Consulta SAT en línea | 602 para un comprobante ficticio | El cliente alcanzó el servicio. No prueba estados positivos reales |
| Solicitud de respuesta del receptor | Coincidió el XML sin firma con test_accept_reject.json | Decisiones explícitas, validación de duplicados, captura independiente del emisor y del receptor |
| Acuses de cancelación de CFDI | Coincidieron los cuatro acuses de prueba de python-satcfdi con python -B tool/check_receipts.py | RFC, fecha, UUID, código, método de firma declarado y respuesta. La muestra de retenciones comparte el formato Acuse. El cruce en ese modo conserva los códigos sin interpretarlos. Pruebas adicionales de cruce, rechazo de duplicados y emisor incorrecto. Sin verificar la firma, enviar solicitudes ni consultar la vigencia |
| Control local de entregas | Pruebas con ZIP directo y XML SOAP, duplicados, identificadores cruzados, estados no terminados, mezcla de CFDI y retenciones y recuentos incompletos | Solo agrega el lote completo al cruce después de la confirmación. No acredita que cada paquete corresponda al identificador elegido. |
| Captura de ingresos MXN | 7 totales y estructuras de impuestos de XML de python-satcfdi con importes de concepto normalizados a centavos y 100 facturas sintéticas. En conjunto se contrastaron 308 conceptos con Decimal | Cantidades fraccionarias, descuentos, bases, IVA trasladado e ISR e IVA retenidos por concepto y grupo. Se comprueba la ausencia de tasa e importe en exentos y de traslado en no objeto. Verificación aritmética local sin timbrado |
| Respuestas guardadas de descarga masiva | 4 archivos XML de Skills_MX con dart tool/check_download.dart | Solicitud, rechazo 5004 pese al mensaje de aceptación, verificación de dos paquetes y lectura del ZIP con un comprobante. Sin conexión al servicio autenticado |
| Retenciones 1.0 y 2.0 | 29 XML con timbre, 23 nacionales y 6 extranjeros. Se generaron 25 QR en memoria. En 2 de esos XML el sello del timbre difería del sello de origen. Otros 4 XML no tenían sello de origen | Comparación local de los datos, sin autenticar documentos. El formulario del SAT respondió HTTP 200. No se enviaron RFC ni folios. Verificación oficial manual |
| QR CFDI | 31 coincidencias de XML → QR → datos, con PNG y JPEG generados a partir del lote de referencia | 4 retenciones excluidas por corresponder a otro servicio. Se comparan cinco campos, no se acredita autenticidad. Las muestras de SW se leyeron como QR antes de consultar su sandbox |
| QR CIF y CSF | PNG y JPEG, giro de 90 grados, reducción de 1900 píxeles, límites de bytes y dimensiones, rechazo de ligas ajenas y parámetros duplicados | Pruebas con QR sintéticos. Se usa image y zxing2 en Dart. La decodificación previa mediante dart:ui falló en Chrome y fue sustituida. El recorrido final de Chrome aprobó el caso de SIAT y el de dominio externo sin transmitir datos |
| Recuperación de certificados | HTTP 200 al abrir la página sin RFC ni serie y prueba del bloqueo en Sandbox | Solo se verificó el acceso al formulario. La recuperación, el captcha y el estado de revocación no se automatizan |
| Consulta pública 32-D | La página de inicio del SAT respondió HTTP 200 sin enviar RFC ni CURP | El aviso positivo está oculto en el HTML inicial. No se infiere un resultado ni se analiza el estatus del contribuyente |
| Recursos públicos | 16 CSV, 3 esquemas, una hoja XSLT y un certificado de prueba | Descarga sin autenticación |
| Archivos de distribución | Windows y web compilados en release, CRC de ambos ZIP verificado | Se revisaron los catálogos y reglas empacados contra los originales. No se distribuyeron llaves, trámites ni programas Java o Python |

La muestra de cadenas incluye los XML de pruebas de python-satcfdi y ejemplos/CfdiUtils. Los 107 XML sin sello se excluyeron de la comparación de firmas. Las incidencias en los XML de prueba son esperables y no equivalen a errores de la aplicación. Los pasos para repetir las comprobaciones figuran en [Integraciones del SAT](integraciones-sat.md).

## Calidad de los datos públicos

Segundo recuento independiente con un lector CSV y la misma condición de formato del RFC. Las cantidades corresponden al momento de la descarga y pueden variar.

| Listado | Filas omitidas | Observación |
| --- | ---: | --- |
| 69-B | 91 | Campo de doce letras sin fecha numérica |
| Firmes | 2 | Cuatro letras y ocho cifras, longitud incompleta para esa estructura |
| Condonados 2007–2015 | 5 | Longitud incorrecta, datos incompletos o carácter fuera del patrón |
| Cancelados 2007–2015 | 1,147 | Claves parciales y una vacía |
| Otros doce listados | 0 | Sin omisiones de formato observadas |

Se conservó el rechazo de identificadores incompletos. No se reconstruyeron homoclaves ni se asignaron coincidencias aproximadas. Una búsqueda sin coincidencias no acredita cumplimiento.

## Límites pendientes

Los servicios de descarga masiva y VUCEM no se autenticaron. No se ejecutaron operaciones de PAC, trámites de renovación real, importaciones en SUA, declaraciones o pagos. Las pruebas de widgets usan tamaños de pantalla simulados. Las ejecuciones de Flutter Test en Chrome y Wasm agotaron el tiempo de inicialización. La prueba independiente con Playwright se ejecutó directamente sobre la compilación web. El usuario probará los dispositivos móviles físicos. La incorporación de ejemplos/csf-scraper se difirió por indicación del usuario.

## Integridad de la entrega

| ZIP | SHA-256 |
| --- | --- |
| Certifica-Windows.zip | `5EE771254B6DFD2E32D5617DF21D2427A72E3645D747688CF168CABC4712E01E` |
| Certifica-Web.zip | `F53ABC62EE000A992E94DBF1105FE83D12A299DB31994FB2083B846DF279309F` |
