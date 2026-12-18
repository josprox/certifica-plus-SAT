# Arquitectura de Certifica local

La aplicación organiza las funciones en módulos. Los flujos con estado usan MVVM con ChangeNotifier y ListenableBuilder de Flutter. El estado temporal de presentación, como ocultar una contraseña o plegar el menú, permanece en el widget. El dominio se puede ejecutar con Dart sin inicializar Flutter.

## Mapa de lib

| Ruta | Responsabilidad |
| --- | --- |
| main.dart | Iniciar la aplicación y registrar la licencia de Inter |
| app/app.dart y theme.dart | Tema del sistema, alternancia claro/oscuro y reglas de diseño |
| app/shell.dart y navigation.dart | Registro de destinos y navegación adaptable |
| core/crypto y core/validators | Codificación de archivos, firmas y reglas sin widgets |
| features/certifica/domain | Job, tipos de trámite y datos de sucursales |
| features/certifica/application | Validar identidad, generar archivos y armar el respaldo ZIP |
| features/certifica/data | Acceso a archivos, ejecución con compute y apertura explícita de portales |
| features/certifica/presentation | Catálogo, RequestModel, pantalla y componentes de cada etapa |
| features/home | Inicio, buscador, tarjetas y dibujo vectorial |
| features/verify | Vista y modelo de comprobación local |
| features/help | Preguntas y enlaces oficiales |
| shared | Componentes de presentación y ciclo de tareas en segundo plano |

## Cómo añadir una función independiente

1. Crea una carpeta en features con una vista y, si necesita estado, un modelo que extienda TaskModel. La vista crea y libera su modelo. Los servicios entran por el constructor y se pueden sustituir en pruebas.
2. Registra un Destination en app/shell.dart. El título, los dos iconos y la función que crea la pantalla alimentan el menú de escritorio y el móvil. Si el menú crece más allá de cinco accesos, agrupa funciones en el catálogo o crea un destino «Más» para móvil.
3. Reutiliza PageBody, Panel, Hint e IconTile. Las reglas de ancho están en app/theme.dart. Por debajo de 840 píxeles se usa navegación inferior. Desde 840 aparece la barra compacta. A partir de 1130 se puede expandir a 236 píxeles.
4. Añade una prueba de navegación y otra de estado. Las páginas informativas sin lógica de negocio no necesitan un modelo vacío.

## Cómo ampliar Certifica

Cada Procedure lleva un FlowType explícito. Cambiar el orden del catálogo no cambia el trámite que se abre. Para añadir uno, revisa el tipo en domain/request.dart y su tarjeta en presentation/catalog.dart. Reutiliza las etapas de identificación, protección y descarga si corresponden. Para un proceso distinto añade una vista propia.

RequestModel convierte las entradas en Job. LocalServices.validate comprueba la identidad antes de pasar al segundo paso. LocalServices.generate ejecuta la generación y vuelve a validar los datos para proteger también las llamadas externas a la pantalla. Las operaciones de cómputo reciben datos, nunca BuildContext ni controladores de texto.

El modelo descarta sus referencias a los datos de entrada al completar la generación o cerrar la pantalla. Esto no implica borrado seguro de la memoria. Evita guardar datos reales en pruebas, registros o capturas.

## Pruebas

- `flutter test --no-pub` comprueba navegación, formularios, estado y criptografía.
- `flutter test --no-pub tool/preview_test.dart` escribe vistas de ejemplo en build. Usa datos vacíos y las fuentes locales.
- `dart analyze lib test tool` analiza los módulos y herramientas.
- `pwsh -File tool/pruebas.ps1` contrasta los archivos de prueba con las clases de la exportación y OpenSSL. Solo se necesita Java para esta prueba de interoperabilidad.

Las vistas de ejemplo cubren escritorio, tableta y móvil simulados. Una compilación correcta no equivale a una prueba física en cada plataforma.
