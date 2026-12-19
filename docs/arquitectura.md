# Arquitectura de Certifica local

La aplicación organiza las funciones en módulos. Los flujos con estado usan MVVM con ChangeNotifier y ListenableBuilder de Flutter. El estado temporal de presentación, como ocultar una contraseña o plegar el menú, permanece en el widget. El dominio se puede ejecutar con Dart sin inicializar Flutter.

## Mapa de lib

| Ruta | Responsabilidad |
| --- | --- |
| main.dart | Iniciar la aplicación y registrar la licencia de Inter |
| app/app.dart y theme.dart | Tema del sistema, alternancia claro/oscuro y reglas de diseño |
| app/shell.dart y navigation.dart | Registro de destinos y navegación adaptable |
| app/history_bar.dart | Controles de historial, navegador y tema compartidos con la barra de Windows |
| app/window.dart, window_native.dart y window_stub.dart | Integración de la ventana de Windows y selección de la implementación compatible con web |
| core/crypto y core/validators | Codificación de archivos, firmas y reglas sin widgets |
| features/certifica/domain | Job, tipos de trámite y datos de sucursales |
| features/certifica/application | Validar identidad, generar archivos y armar el respaldo ZIP |
| features/certifica/data | Acceso a archivos, ejecución con compute y apertura explícita de portales |
| features/certifica/presentation | Catálogo, RequestModel, pantalla y componentes de cada etapa |
| features/home | Inicio, buscador, tarjetas y dibujo vectorial |
| features/cfdi | Lectura local, consulta SOAP y reproducción sin conexión |
| features/public_data | Listados, lotes, certificados públicos y simulación de paquetes |
| features/verify | Vista y modelo de comprobación local |
| features/help | Preguntas y enlaces oficiales |
| shared | Componentes de presentación y ciclo de tareas en segundo plano |

## Historial y atajos

AppShell conserva la navegación y el tema al cambiar de módulo. Cada pantalla se muestra dentro del panel central. Para un trámite se usa onOpen y para un destino del menú se usa select. Reserva el Navigator raíz para diálogos que deben cubrir la aplicación. NavigationHistory guarda hasta 100 destinos, sin contraseñas, llaves ni resultados. Al visitar un destino nuevo se descartan los destinos posteriores.

Los controles de la barra superior y Alt + ← o Alt + → llaman a las mismas acciones. El botón Atrás del sistema comparte la lógica. Dentro de un formulario, volver desde el segundo paso conserva los campos. Avanzar vuelve a validarlos. El historial no vuelve a generar archivos. Al confirmar la salida se descarta el modelo y una visita posterior abre un formulario vacío.

Solo en Windows nativo, WindowsBrowserButton llama a certifica/windows_browser con openBlank sin argumentos. El runner crea InternetExplorer.Application, lo hace visible y navega a about:blank. La disponibilidad depende del equipo. Ningún enlace del SAT se abre automáticamente con este mecanismo.

## Cómo añadir una función independiente

1. Crea una carpeta en features con una vista y, si necesita estado, un modelo que extienda TaskModel. La vista crea y libera su modelo. Los servicios entran por el constructor y se pueden sustituir en pruebas.
2. Registra un Destination en app/shell.dart. El título, los dos iconos y la función que crea la pantalla alimentan el menú de escritorio y el móvil. Si el menú crece más allá de cinco accesos, agrupa funciones en el catálogo o crea un destino «Más» para móvil.
3. Reutiliza PageBody, Panel, Hint e IconTile. Las reglas de ancho están en app/theme.dart. Por debajo de 840 píxeles se usa navegación inferior. Desde 840 aparece la barra compacta. A partir de 1130 se puede expandir a 236 píxeles.
4. Añade una prueba de navegación y otra de estado. Las páginas informativas sin lógica de negocio no necesitan un modelo vacío.

## Cómo ampliar Certifica

Cada Procedure lleva un FlowType explícito. Cambiar el orden del catálogo no cambia el trámite que se abre. Para añadir uno, revisa el tipo en domain/request.dart y su tarjeta en presentation/catalog.dart. Reutiliza las etapas de identificación, protección y descarga si corresponden. Para un proceso distinto añade una vista propia.

RequestModel convierte las entradas en Job. LocalServices.validate comprueba la identidad antes de pasar al segundo paso. LocalServices.generate ejecuta la generación y vuelve a validar los datos para proteger también las llamadas externas a la pantalla. Las operaciones de cómputo reciben datos, nunca BuildContext ni controladores de texto.

El modelo descarta sus referencias a los datos de entrada al completar la generación o cerrar la pantalla. Esto no implica borrado seguro de la memoria. Evita guardar datos reales en pruebas, registros o capturas.

## Ventana de Windows

La barra se monta en AppShell por encima del menú y del contenido. El logo y la zona libre permiten arrastrar la ventana y maximizarla con doble clic. La X y el cierre del sistema consultan la misma autorización de salida que la navegación. Si hay una operación en curso se bloquea la salida. Si hay datos o archivos pendientes se pide confirmación.

El adaptador usa la API de compatibilidad de una sola ventana de window_manager 0.7.2. Al actualizar esa dependencia, revisar la disponibilidad de legacy.dart y comprobar el cierre por Alt + F4, el ajuste de ventanas y la restauración desde la barra de tareas. El paquete de Windows debe incluir cnativeapi.dll y native_assets.json.

## Pruebas

- `flutter test --no-pub` comprueba navegación, formularios, estado y criptografía.
- `flutter test --no-pub tool/preview_test.dart` escribe vistas de ejemplo en build. Usa datos vacíos y las fuentes locales.
- `dart analyze lib test tool` analiza los módulos y herramientas.
- `pwsh -File tool/pruebas.ps1` contrasta los archivos de prueba con las clases de la exportación y OpenSSL. Solo se necesita Java para esta prueba de interoperabilidad.

Las vistas de ejemplo cubren escritorio, tableta y móvil simulados. Una compilación correcta no equivale a una prueba física en cada plataforma.

## Auditoría y datos fiscales

- features/audit/domain interpreta las reglas portables de cadena original y de esquema. El módulo de borradores crea XML y, en la ruta de prueba, genera una llave efímera. AuditModel y DraftModel coordinan los recursos y tareas fuera de los widgets.
- features/public_data/domain contiene el lector acotado de paquetes, la conciliación, los resúmenes por periodo, las bases de DIOT y los formatos SUA. Los adaptadores de red usan destinos fijos en data. Los modelos de presentación reciben los archivos seleccionados y gestionan tareas cancelables.
- features/cfdi mantiene el seguimiento en memoria de la consulta actual. El cambio de documento o ambiente invalida las respuestas pendientes. Los temporizadores se cancelan al cerrar su modelo.
- Para actualizar las reglas se usan los scripts de desarrollo de tool. Consultar las comprobaciones de integraciones-sat.md antes de distribuir nuevos recursos. La aplicación no necesita Python, Java ni OpenSSL instalados.
