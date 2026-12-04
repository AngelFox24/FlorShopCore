# Plan de migración a un monolito modular

> Documento de continuidad para futuras conversaciones y trabajo de implementación.  
> Estado: implementación inicial integrada; `FlorShopCore` compila correctamente. No se escribieron ni ejecutaron pruebas.

## Objetivo

Simplificar el backend mientras el producto sigue en desarrollo y no tiene usuarios ni datos que deban conservarse. Auth, Core, Billing y Platform pasarán a ejecutarse como módulos de código de una sola aplicación Vapor llamada `FlorShopCore`.

El resultado buscado es:

- Un solo paquete Swift y un solo ejecutable/despliegue para Auth, Core, Billing y Platform.
- Una sola base PostgreSQL para esos módulos.
- Esquemas PostgreSQL separados para identificar la propiedad de las tablas por módulo.
- Una sola ejecución de migraciones que registra las migraciones de todos esos módulos.
- Sin replicar tablas entre servicios ni usar eventos/Valkey para sincronizar esas copias.
- Valkey se conserva como dependencia disponible para caché futura; no se usará para sincronizar datos.
- FlorShopImages y FlorShopWeb siguen siendo servicios separados y conservan sus despliegues y bases/almacenamientos independientes.

## Decisiones acordadas

Estas decisiones ya están tomadas y no deben volver a preguntarse sin una razón nueva:

1. **Forma de despliegue:** monolito modular. Auth, Core, Billing y Platform corren en un solo proceso y despliegue.
2. **Paquete principal:** se modifica el paquete existente `FlorShopCore`; no se crea un nuevo paquete monolítico. Su ejecutable será el punto de entrada y ensamblaje.
3. **Platform:** se incorpora al monolito.
4. **Images:** permanece como servicio independiente, con su propio despliegue y base de datos/almacenamiento.
5. **Web:** permanece como servicio independiente, con su propio despliegue y base de datos, como funciona actualmente.
6. **Base de datos del monolito:** Auth, Core, Billing y Platform usan la misma instancia/base PostgreSQL. Los esquemas `auth`, `core`, `billing` y `platform` identifican el módulo propietario de cada tabla.
7. **Datos existentes:** no hay datos de producción ni usuarios. Durante la migración se pueden borrar y recrear las bases; no se requiere migración de datos ni compatibilidad con servicios antiguos.
8. **Valkey:** se mantiene la dependencia en el paquete para caché futura. Se retiran los eventos cuyo único propósito es replicar/sincronizar tablas entre servicios.
9. **Autorización:** el sistema de roles y permisos por subsidiaria ya fue implementado. Este documento no propone volver a diseñarlo; la migración debe conservar su comportamiento e integrarlo dentro del mismo proceso.

## Situación y motivación

Hoy existen paquetes/servicios separados —`FlorShopAuth`, `FlorShopCore`, `FlorShopBilling`, `FlorShopPlatform`, `FlorShopImages` y `FlorShopWeb`— con configuración, migraciones y dependencias que se solapan. Parte de la separación llevó a duplicar información como planes y suscripciones, y a mantener copias mediante eventos en Valkey.

La causa a resolver es la duplicación de responsabilidades y datos entre Auth, Core, Billing y Platform. Al ejecutarlos juntos y compartir PostgreSQL, un módulo puede obtener información del módulo propietario sin mantener una tabla espejo ni una llamada de red entre servicios.

Este cambio no busca repartir el trabajo entre muchos servicios o paquetes. La prioridad es que un solo desarrollador pueda entender, ejecutar, migrar y desplegar el backend con menos coordinación.

## Estructura destino

Se conserva el paquete existente `FlorShopCore` como aplicación. Su código se organizará por módulos dentro del mismo paquete. La estructura exacta puede adaptarse a la existente, pero conceptualmente:

```
FlorShopCore/
  Package.swift
  Sources/
      App/
        configure.swift
        routes.swift
        entrypoint.swift/
          ...
      Modules/
        Auth/
          Models/
          Migrations/
          Services/
          Controllers/
        Core/
          Models/
          Migrations/
          Services/
          Controllers/
        Billing/
          Models/
          Migrations/
          Services/
          Controllers/
        Platform/
          Models/
          Migrations/
          Services/
          Controllers/
```

No es necesario crear un nuevo módulo de dominio ni un nuevo paquete. `FlorShopCore` es la aplicación anfitriona y los directorios agrupan el código por responsabilidad. Los componentes que tengan sentido se pueden separar en tipos/protocolos dentro del paquete, sin convertir cada módulo en un servicio desplegable.

Los paquetes `FlorShopAuth`, `FlorShopBilling` y `FlorShopPlatform` dejan de ser destinos independientes al completar la migración. Se conservarán temporalmente durante la transición y después se marcarán como obsoletos o se retirarán del workspace/repo según convenga. No deben seguir desplegándose en paralelo como fuente de verdad una vez activado el monolito.

`FlorShopImages` y `FlorShopWeb` no se incorporan a esta estructura y no comparten la base del monolito.

## Propiedad de datos y esquemas PostgreSQL

Cada módulo es propietario de las tablas que escribe y de sus migraciones:

| Esquema PostgreSQL | Módulo propietario |
| --- | --- |
| `auth` | Auth |
| `core` | Core |
| `billing` | Billing |
| `platform` | Platform |

Aunque Fluent/PostgreSQL permiten separar tablas por esquema, se decidió usar el esquema predeterminado para evitar confusión. La separación de Auth, Core, Billing y Platform será únicamente por carpetas y responsabilidades de código.

Convenciones para aplicar durante la migración:

- Todos los modelos y migraciones usan el esquema PostgreSQL predeterminado.
- Los módulos conservan sus carpetas propias, pero acceden a tablas compartidas mediante modelos y servicios internos.
- La aplicación registra y ejecuta la lista completa de migraciones una sola vez.
- Cada tabla tiene un propietario claro. Otros módulos consumen ese módulo mediante sus servicios/repositorios internos y no mantienen una copia de sus tablas.
- Cuando una operación necesita datos de otro módulo, se consulta su modelo o interfaz interna utilizando la misma conexión/contexto de base. No se introduce una llamada HTTP entre módulos.
- Las claves foráneas entre esquemas PostgreSQL pueden ser útiles si el acoplamiento y las migraciones resultan manejables; deben decidirse caso por caso. No es requisito introducirlas todas como parte inicial de la migración.
- Los esquemas organizan y clarifican la propiedad, pero no sustituyen límites de código: un módulo debe evitar escribir directamente las tablas que pertenecen a otro.

El objetivo es tener una sola base física y una única operación de migración, no una única tabla compartida por varios módulos.

## Migraciones y arranque

La configuración de base de datos se centraliza en `FlorShopCore`. Se elimina la configuración repetida de conexión de Auth, Billing y Platform al integrarlos.

El arranque del monolito debe:

1. Configurar una conexión PostgreSQL.
2. Asegurar que existan los esquemas de los módulos, mediante migración/bootstrap ordenado.
3. Registrar una vez las migraciones de Auth, Core, Billing y Platform.
4. Ejecutar esas migraciones desde la aplicación `FlorShopCore`.
5. Registrar rutas y servicios de cada módulo en la misma aplicación Vapor.
6. Configurar Valkey como servicio opcional/disponible para caché, sin exigirlo para sincronización de módulos.

Debe existir un único comando/proceso documentado para migrar el entorno del monolito. No iniciar migraciones independientes desde los antiguos ejecutables después de consolidar.

## Comunicación entre módulos

Dentro del monolito, Auth, Core, Billing y Platform se comunican mediante llamadas directas a servicios Swift y acceso coordinado a la misma base, según la responsabilidad de cada operación. Los límites de módulo deben mantenerse en el código, aunque no haya una frontera de red.

Ejemplos:

- Billing consulta los planes y suscripciones a su fuente de verdad, sin replicar tablas para Auth.
- Auth puede consultar el estado de suscripción mediante una interfaz interna de Billing, sin duplicar sus modelos o tablas.
- Core puede usar servicios de autorización de Auth dentro del mismo proceso, sin cliente HTTP ni endpoint interno.
- Las operaciones que necesiten consistencia entre cambios de módulos pueden usar una transacción PostgreSQL común cuando sea apropiado.

No se agregan eventos de Valkey para mantener copias de tablas del monolito sincronizadas. Los eventos que tengan una función distinta y necesaria deben evaluarse individualmente antes de retirarlos; la decisión acordada se refiere a los eventos de sincronización de datos replicados.

## Valkey y caché

Valkey permanece en `Package.swift` como dependencia utilizable para caché. No se debe asumir que reemplaza a PostgreSQL ni usarlo como fuente de verdad de planes, suscripciones, identidad, permisos u otros datos persistentes.

En la migración:

- Retirar productores, consumidores, streams y configuración que existan únicamente para copiar/sincronizar tablas entre Auth, Core, Billing y Platform.
- Conservar la infraestructura de conexión a Valkey solo si sigue siendo necesaria o facilita añadir caché después.
- No es requisito implementar caché durante la migración.
- Cuando se añada caché, documentar qué consulta se cachea, su TTL y cómo se invalida ante cambios. PostgreSQL sigue siendo la fuente de verdad.
- Si una consulta no requiere caché, leer directamente de la base compartida.

## Roles y autorización: estado implementado

El RBAC por subsidiaria está implementado; la descripción de este documento reemplaza la antigua propuesta de diseño de acceso. La migración arquitectónica debe conservar las reglas y datos del módulo Auth, no recrear un sistema alternativo.

Principios que se mantienen:

- Los roles son registros dinámicos asociados a una subsidiaria y a asignaciones de usuarios.
- Los permisos son capacidades estables que el backend verifica; no se decide autorización comparando nombres de roles.
- Auth sigue siendo propietario de identidad, pertenencia a subsidiarias, roles, permisos e invitaciones.
- Core y los demás módulos protegen sus propias operaciones de negocio.
- El cliente no es autoridad de autorización.

Al integrar Auth y Core en el mismo proceso, las llamadas de autorización entre servicios se convertirán en llamadas internas. Debe preservarse el comportamiento de los endpoints existentes y evitar que se mantenga un cliente HTTP a Auth para tráfico interno del monolito. La forma concreta de compartir el servicio de autorización se decide al revisar la implementación actual.

## Plan de migración

La migración se hará por etapas pequeñas y verificables. Como no hay datos que conservar, la prioridad es un destino claro y funcional, no compatibilidad gradual con producción.

### Etapa 1: inventario del estado actual

- Revisar rutas, modelos, servicios, middleware, configuración, migraciones y dependencias de Auth, Core, Billing y Platform.
- Identificar tablas repetidas y elegir una sola propietaria por tabla/dominio.
- Mapear cada tabla al esquema destino.
- Enumerar eventos, streams y consumidores Valkey; marcar cuáles solo sincronizan copias.
- Identificar llamadas HTTP entre los cuatro servicios que se convertirán en llamadas internas.
- Registrar qué código de los cuatro servicios ya está referenciado desde `FlorShopCore`.

### Etapa 2: preparar la aplicación `FlorShopCore`

- Mantener el paquete/ejecutable `FlorShopCore` como punto único de entrada.
- Centralizar configuración de entorno, PostgreSQL, logger, middleware y registro de rutas.
- Organizar el código existente y migrado por carpetas/módulo sin reescritura funcional innecesaria.
- Añadir los módulos Auth, Billing y Platform al código de la aplicación.
- Retirar dependencias de cliente/SDK que solo eran necesarias para llamadas entre los servicios que ahora son internos.
- Mantener dependencias realmente compartidas; Valkey queda disponible para caché.

### Etapa 3: consolidar los modelos y propiedad de tablas

- Definir el propietario de cada tabla duplicada.
- Conservar una sola definición de modelo y una sola tabla por concepto, en el esquema de su propietario.
- Reemplazar lecturas desde tablas espejo por consultas al propietario dentro del monolito.
- Resolver referencias repetidas a planes/suscripciones para que Auth y Billing utilicen la misma fuente de verdad.
- Adaptar IDs, claves foráneas y queries al esquema y a la tabla final.
- No mantener tablas espejo por conveniencia ni copiar datos entre módulos.

### Etapa 4: unificar migraciones

- Incorporar las migraciones necesarias de Auth, Billing y Platform al registro de migraciones de `FlorShopCore`.
- Ajustar migraciones para crear esquemas y tablas en el espacio correcto.
- Crear un orden único de migraciones que respete dependencias.
- Eliminar del plan de arranque las ejecuciones de migración de los ejecutables antiguos.
- Como no hay datos que preservar, preparar la base desde cero y probar el flujo completo sobre una base limpia.

### Etapa 5: retirar sincronización por eventos

- Eliminar eventos, productores, consumidores y streams que solo existían para sincronizar tablas duplicadas entre Auth, Core, Billing y Platform.
- Quitar lógica de reintentos/consumidores que solo era necesaria por la comunicación de esos cambios entre servicios.
- Mantener Valkey en el paquete y configuración mínima necesaria para su uso futuro como caché.
- Revisar cada evento restante y conservarlo solo si representa una necesidad independiente de sincronizar tablas del monolito.

### Etapa 6: unificar configuración y endpoints

- Registrar controladores y middleware de Auth, Core, Billing y Platform en la misma aplicación Vapor.
- Reemplazar tráfico HTTP interno entre esos módulos por servicios Swift internos.
- Resolver colisiones de rutas, hostname, CORS, logging y configuración al unir los procesos.
- Revisar autenticación/autorización en cada ruta y preservar las protecciones ya implementadas.
- Mantener Images y Web como integraciones remotas/servicios externos cuando corresponda; no mover sus bases al monolito.

### Etapa 7: reconstruir y retirar los servicios antiguos

- Detener los despliegues de Auth, Billing y Platform.
- Borrar y recrear la base de desarrollo con los esquemas destino.
- Arrancar el único ejecutable `FlorShopCore` y correr su única migración.
- Verificar manualmente los flujos principales y que no queden llamadas/eventos de sincronización entre módulos.
- Una vez que el monolito sea el único backend activo, marcar los paquetes/servicios antiguos como obsoletos y retirarlos del workspace/deploy.
- No realizar doble escritura ni mantener dos fuentes de verdad durante la operación final.

## Criterios para considerar terminada la migración

- Auth, Core, Billing y Platform arrancan desde `FlorShopCore` en un único proceso y despliegue.
- Existe una sola configuración de conexión PostgreSQL para estos módulos.
- Las tablas compartidas o duplicadas se consolidaron en una única tabla bajo un esquema propietario.
- Hay una sola ejecución de migraciones que registra todos los módulos del monolito.
- Una base vacía puede inicializarse completamente desde cero.
- No hay sincronización por eventos/Valkey entre los módulos del monolito.
- Valkey permanece disponible para caché, pero ninguna función de negocio depende de una copia cacheada como fuente de verdad.
- Los flujos de Auth, roles/permisos, Core, Billing y Platform continúan disponibles.
- Images y Web continúan desplegándose de forma independiente y usan sus bases/almacenamientos separados.
- Los servicios antiguos Auth, Billing y Platform ya no se despliegan como autoridades independientes.

## Riesgos y límites conocidos

- Compartir una base facilita consistencia y elimina réplicas, pero puede crear dependencias directas entre módulos. La propiedad de tablas y el acceso mediante servicios internos deben quedar claros.
- Usar un esquema PostgreSQL plano significa que los nombres de tabla deben ser únicos dentro de la base.
- Un único registro de migraciones requiere ordenar correctamente las dependencias que antes estaban separadas.
- Los endpoints antes protegidos por límites de servicio deben conservar middleware y autorización después de la integración.
- Las decisiones detalladas sobre tablas duplicadas, orden exacto de migraciones y nombres de variables de entorno requieren inventario del código antes de ejecutar la migración.

## Modelo de base de datos y posibles réplicas

El resumen de decisiones está en [DATABASE_MODEL.md](DATABASE_MODEL.md), y el DDL de referencia para DrawDB en [DATABASE_SCHEMA.sql](DATABASE_SCHEMA.sql). La base usa el esquema predeterminado; los módulos solo se separan por código. Employee es la persona global; puede tener cero o varias membresías de sucursal. El flujo de alta de Google/Employee y la relación Company–Subscription siguen pendientes de definición antes de modificar esas rutas.

## Instrucción para futuras sesiones

Antes de proponer cambios, leer este documento y [DATABASE_MODEL.md](DATABASE_MODEL.md). La base usa tablas en el esquema PostgreSQL predeterminado; Auth, Core, Billing y Platform son módulos de código. FlorShopImages y FlorShopWeb siguen separados. No volver a preguntar las decisiones ya aprobadas. El flujo de alta de Employee desde Google y la relación obligatoria uno a uno entre Company y Subscription están pendientes; no implementarlos hasta que el usuario los defina. Valkey se conserva para caché futura. No escribir ni ejecutar pruebas salvo que el usuario lo pida.
