# Modelo de base de datos de FlorShopCore

La base PostgreSQL usa el esquema predeterminado. No se crean esquemas por módulo; la separación Auth, Core, Billing y Platform existe solo en el código.

El DDL de referencia está en [DATABASE_SCHEMA.sql](DATABASE_SCHEMA.sql). Este documento registra las decisiones aprobadas y los puntos aún pendientes para que futuras sesiones no los den por definidos.

## Decisiones aprobadas

- `employees` es la entidad global de una persona. `employee_cic` es único por persona y no cambia entre compañías.
- Un Employee puede tener membresías en varias compañías o no tener ninguna. La pertenencia se obtiene desde `employee_subsidiaries` → `subsidiaries` → `companies`; Employee no guarda company_id.
- `name`, `last_name` y `email` son obligatorios en Employee.
- `customers` es una entidad distinta. Su `customer_cic` pertenece a su propio espacio de identificadores y no se fusiona con `employee_cic`.
- Company requiere un Employee dueño. Cada asignación Employee–sucursal tiene un único rol y un estado activo/inactivo.
- Una invitación pendiente vive en `invitations`; no se crea un Employee incompleto solo por invitar a alguien.
- Billing mantiene una única fuente de verdad para planes, características, suscripciones y pagos. No se duplican esas tablas para Auth, Core o Platform.
- FlorShopImages y FlorShopWeb permanecen separados, con sus propias bases y despliegues.

## Tablas por responsabilidad lógica

| Módulo | Tablas |
| --- | --- |
| Auth | user_identities, refresh_tokens, authorization_codes, internal_services, invitations, roles, permissions, role_permissions |
| Core | employees, companies, subsidiaries, employee_subsidiaries, customers, products, product_subsidiaries, sales, sale_details |
| Billing | plans, plan_features, subscriptions, payments |
| Platform | app_configs |

Los nombres de los módulos describen propiedad del código; no son prefijos ni esquemas de PostgreSQL.

## Pendiente de definir antes de cerrar las rutas de alta

- Login nuevo con Google: Google solo aporta identidad y correo. El flujo que intercambia el código, conserva temporalmente esa identidad y crea un Employee con perfil completo aún se está diseñando. No crear una fila User ni un Employee incompleto.
- Alta de Employee y compañía: Employee puede existir sin compañía. La transacción y las pantallas para crear Employee, Company, primera sucursal, dueño y membresía se definirán antes de implementar ese flujo.
- Relación Company–Subscription: el DDL actual asocia Subscription a Company mediante `subscriptions.company_id` y conserva historial, pero está pendiente decidir si Company debe tener siempre una suscripción actual mediante una relación obligatoria uno a uno.

## Uso

Importa [DATABASE_SCHEMA.sql](DATABASE_SCHEMA.sql) en DrawDB seleccionando PostgreSQL. El archivo es un modelo de referencia y debe actualizarse cuando se cierren los puntos pendientes.
