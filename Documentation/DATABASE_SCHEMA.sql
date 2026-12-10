-- Modelo objetivo de FlorShopCore (borrador para importar en drawDB).
-- Base de datos: PostgreSQL. Este archivo es un modelo de referencia, no una migración para ejecutar.
-- Importación: https://www.drawdb.app/editor -> seleccionar PostgreSQL -> importar SQL.
--
-- Decisiones del modelo:
-- * Una persona es una fila global en employees. employee_cic identifica a esa persona y se conserva al cambiar o agregar compañías.
-- * Auth.User y Core.Employee dejan de duplicarse; una misma persona puede tener membresías en compañías distintas.
-- * Customer es una entidad independiente: customer_cic tiene su propio identificador y no se fusiona con employee_cic aunque sea la misma persona real.
-- * El perfil requiere name, last_name y email. Google aporta email; el endpoint de perfil completa los nombres.
-- * companies.owner_employee_id es obligatorio y apunta a employees.
-- * Una invitación incompleta existe en invitations con status=pending; no crea una fila incompleta en employees.
-- * La membresía real employee-sucursal se guarda una vez en employee_subsidiaries y contiene el FK a roles.
-- * La suscripción pertenece a Company (subscriptions.company_id); Company no guarda una copia de subscription_id.
-- * FlorShopImages y FlorShopWeb están fuera de esta base.
-- * Los nombres de tablas de este borrador están normalizados; algunos actuales (por ejemplo suscription) se renombrarán al implementar.


-- CORE: persona global compartida por el punto de venta y autenticación.
-- employee_cic es único por persona, no por compañía; sus membresías se modelan aparte.
CREATE TABLE employees (
    id UUID PRIMARY KEY,
    employee_cic VARCHAR(100) NOT NULL UNIQUE,
    name VARCHAR(150) NOT NULL,
    last_name VARCHAR(150) NOT NULL,
    email VARCHAR(320) NOT NULL UNIQUE,
    phone_number VARCHAR(50),
    image_url TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ
);

CREATE TABLE companies (
    id UUID PRIMARY KEY,
    owner_employee_id UUID NOT NULL REFERENCES employees(id) ON DELETE RESTRICT,
    company_cic VARCHAR(100) NOT NULL UNIQUE,
    company_name VARCHAR(200) NOT NULL,
    ruc VARCHAR(20) NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ
);

CREATE TABLE subsidiaries (
    id UUID PRIMARY KEY,
    company_id UUID NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
    subsidiary_cic VARCHAR(100) NOT NULL UNIQUE,
    name VARCHAR(200) NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT true,
    image_url TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ
);

-- AUTH: credenciales, identidades externas y autorización.
CREATE TABLE user_identities (
    id UUID PRIMARY KEY,
    employee_id UUID NOT NULL REFERENCES employees(id) ON DELETE CASCADE,
    provider VARCHAR(50) NOT NULL,
    provider_id VARCHAR(255) NOT NULL,
    email VARCHAR(320) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ,
    CONSTRAINT user_identities_provider_provider_id_key UNIQUE (provider, provider_id)
);

CREATE TABLE roles (
    id UUID PRIMARY KEY,
    subsidiary_id UUID NOT NULL REFERENCES subsidiaries(id) ON DELETE CASCADE,
    role_cic VARCHAR(100) NOT NULL UNIQUE,
    role_name VARCHAR(120) NOT NULL,
    is_system_role BOOLEAN NOT NULL DEFAULT false,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ,
    CONSTRAINT roles_subsidiary_role_name_key UNIQUE (subsidiary_id, role_name),
    CONSTRAINT roles_id_subsidiary_key UNIQUE (id, subsidiary_id)
);

CREATE TABLE permissions (
    id UUID PRIMARY KEY,
    permission_cic VARCHAR(100) NOT NULL UNIQUE,
    name VARCHAR(150) NOT NULL,
    key VARCHAR(100) NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ
);

CREATE TABLE role_permissions (
    id UUID PRIMARY KEY,
    role_id UUID NOT NULL REFERENCES roles(id) ON DELETE CASCADE,
    permission_id UUID NOT NULL REFERENCES permissions(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ,
    CONSTRAINT role_permissions_role_permission_key UNIQUE (role_id, permission_id)
);

-- Una invitación pendiente es una invitación, no un Employee incompleto.
CREATE TABLE invitations (
    id UUID PRIMARY KEY,
    invited_by_employee_id UUID NOT NULL REFERENCES employees(id) ON DELETE RESTRICT,
    invited_employee_id UUID REFERENCES employees(id) ON DELETE SET NULL,
    subsidiary_id UUID NOT NULL REFERENCES subsidiaries(id) ON DELETE CASCADE,
    role_id UUID NOT NULL,
    invitation_cic VARCHAR(255) NOT NULL UNIQUE,
    email VARCHAR(320) NOT NULL,
    status VARCHAR(20) NOT NULL CHECK (
        status IN ('pending', 'accepted', 'rejected', 'expired', 'revoked')
    ),
    expired_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ,
    CONSTRAINT invitations_email_subsidiary_key UNIQUE (email, subsidiary_id),
    CONSTRAINT invitations_role_matches_subsidiary_fk
        FOREIGN KEY (role_id, subsidiary_id) REFERENCES roles(id, subsidiary_id) ON DELETE RESTRICT
);

CREATE TABLE authorization_codes (
    id UUID PRIMARY KEY,
    code TEXT NOT NULL UNIQUE,
    exchange_code TEXT NOT NULL UNIQUE,
    email VARCHAR(320) NOT NULL,
    provider VARCHAR(50) NOT NULL,
    provider_id VARCHAR(255) NOT NULL,
    name VARCHAR(150),
    picture TEXT,
    expired_at TIMESTAMPTZ NOT NULL,
    exchange_expired_at TIMESTAMPTZ NOT NULL,
    is_exchanged BOOLEAN NOT NULL DEFAULT false,
    is_used_for_registration BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ
);

CREATE TABLE internal_services (
    id UUID PRIMARY KEY,
    service_name VARCHAR(120) NOT NULL UNIQUE,
    secret_hash TEXT NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT true,
    scopes TEXT[] NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ
);

-- Esta es la única relación entre empleado y sucursal. Role siempre pertenece a esa sucursal.
CREATE TABLE employee_subsidiaries (
    id UUID PRIMARY KEY,
    employee_id UUID NOT NULL REFERENCES employees(id) ON DELETE CASCADE,
    subsidiary_id UUID NOT NULL REFERENCES subsidiaries(id) ON DELETE CASCADE,
    role_id UUID NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ,
    CONSTRAINT employee_subsidiaries_employee_subsidiary_key UNIQUE (employee_id, subsidiary_id),
    CONSTRAINT employee_subsidiaries_role_matches_subsidiary_fk
        FOREIGN KEY (role_id, subsidiary_id) REFERENCES roles(id, subsidiary_id) ON DELETE RESTRICT
);

CREATE TABLE refresh_tokens (
    id UUID PRIMARY KEY,
    employee_subsidiary_id UUID NOT NULL REFERENCES employee_subsidiaries(id) ON DELETE CASCADE,
    token TEXT NOT NULL UNIQUE,
    expires_at TIMESTAMPTZ NOT NULL,
    revoked BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ
);

-- CORE: operación del punto de venta.
-- Customer permanece separado de Employee y usa su propio customer_cic, aun si representa a la misma persona real.
CREATE TABLE customers (
    id UUID PRIMARY KEY,
    customer_cic VARCHAR(100) NOT NULL UNIQUE,
    is_active BOOLEAN NOT NULL DEFAULT true,
    name VARCHAR(150) NOT NULL,
    last_name VARCHAR(150),
    total_debt BIGINT NOT NULL DEFAULT 0,
    credit_score INTEGER NOT NULL DEFAULT 0,
    credit_days INTEGER NOT NULL DEFAULT 0,
    date_limit DATE NOT NULL,
    last_date_purchase DATE NOT NULL,
    first_date_purchase_with_credit DATE,
    phone_number VARCHAR(50),
    credit_limit BIGINT NOT NULL DEFAULT 0,
    is_credit_limit_active BOOLEAN NOT NULL DEFAULT false,
    is_credit_limit BOOLEAN NOT NULL DEFAULT false,
    is_date_limit_active BOOLEAN NOT NULL DEFAULT false,
    is_date_limit BOOLEAN NOT NULL DEFAULT false,
    image_url TEXT,
    company_id UUID NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ
);

CREATE TABLE products (
    id UUID PRIMARY KEY,
    product_cic VARCHAR(100) NOT NULL UNIQUE,
    bar_code VARCHAR(100) NOT NULL,
    product_name VARCHAR(200) NOT NULL,
    unit_type VARCHAR(50) NOT NULL,
    image_url TEXT,
    company_id UUID NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ
);

CREATE TABLE product_subsidiaries (
    id UUID PRIMARY KEY,
    product_id UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    subsidiary_id UUID NOT NULL REFERENCES subsidiaries(id) ON DELETE CASCADE,
    is_active BOOLEAN NOT NULL DEFAULT true,
    expiration_date DATE,
    quantity_stock INTEGER NOT NULL DEFAULT 0,
    unit_cost BIGINT NOT NULL,
    unit_price BIGINT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ,
    CONSTRAINT product_subsidiaries_product_subsidiary_key UNIQUE (product_id, subsidiary_id)
);

CREATE TABLE sales (
    id UUID PRIMARY KEY,
    payment_type VARCHAR(50) NOT NULL,
    sale_date DATE NOT NULL,
    total BIGINT NOT NULL,
    total_charged BIGINT NOT NULL,
    rounding_difference BIGINT NOT NULL DEFAULT 0,
    employee_subsidiary_id UUID NOT NULL REFERENCES employee_subsidiaries(id) ON DELETE RESTRICT,
    customer_id UUID REFERENCES customers(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ
);

CREATE TABLE sale_details (
    id UUID PRIMARY KEY,
    sale_id UUID NOT NULL REFERENCES sales(id) ON DELETE CASCADE,
    product_name VARCHAR(200) NOT NULL,
    bar_code VARCHAR(100) NOT NULL,
    quantity_sold INTEGER NOT NULL,
    subtotal BIGINT NOT NULL,
    unit_type VARCHAR(50) NOT NULL,
    unit_cost BIGINT NOT NULL,
    unit_price BIGINT NOT NULL,
    image_url TEXT,
    subsidiary_cic VARCHAR(100) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ
);

-- BILLING: única fuente de verdad para planes, características, suscripciones y pagos.
CREATE TABLE plans (
    id UUID PRIMARY KEY,
    plan_cic VARCHAR(100) NOT NULL UNIQUE,
    name VARCHAR(150) NOT NULL,
    description TEXT NOT NULL,
    price BIGINT NOT NULL,
    currency VARCHAR(10) NOT NULL,
    interval VARCHAR(30) NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ
);

CREATE TABLE plan_features (
    id UUID PRIMARY KEY,
    plan_id UUID NOT NULL REFERENCES plans(id) ON DELETE CASCADE,
    key VARCHAR(100) NOT NULL,
    label VARCHAR(150) NOT NULL,
    is_web_visible BOOLEAN NOT NULL DEFAULT false,
    value_int BIGINT,
    value_string TEXT,
    value_bool BOOLEAN,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ,
    CONSTRAINT plan_features_plan_key_key UNIQUE (plan_id, key)
);

CREATE TABLE subscriptions (
    id UUID PRIMARY KEY,
    subscription_cic VARCHAR(100) NOT NULL UNIQUE,
    company_id UUID NOT NULL REFERENCES companies(id) ON DELETE RESTRICT,
    plan_id UUID NOT NULL REFERENCES plans(id) ON DELETE RESTRICT,
    status VARCHAR(30) NOT NULL,
    start_at TIMESTAMPTZ NOT NULL,
    end_at TIMESTAMPTZ NOT NULL,
    cancel_at_period_end BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ
);

-- Solo puede existir una suscripción activa por Company; el historial anterior se conserva.
CREATE UNIQUE INDEX subscriptions_one_active_per_company_key
    ON subscriptions (company_id)
    WHERE status = 'active';

CREATE TABLE payments (
    id UUID PRIMARY KEY,
    payment_cic VARCHAR(100) NOT NULL UNIQUE,
    subscription_id UUID REFERENCES subscriptions(id) ON DELETE SET NULL,
    plan_id UUID NOT NULL REFERENCES plans(id) ON DELETE RESTRICT,
    company_id UUID NOT NULL REFERENCES companies(id) ON DELETE RESTRICT,
    payer_employee_id UUID NOT NULL REFERENCES employees(id) ON DELETE RESTRICT,
    amount BIGINT NOT NULL,
    currency VARCHAR(10) NOT NULL,
    status VARCHAR(30) NOT NULL,
    order_status VARCHAR(30) NOT NULL,
    charge_status VARCHAR(30) NOT NULL DEFAULT 'notGenerated',
    culqi_order TEXT NOT NULL UNIQUE,
    culqi_charge TEXT,
    prorated BOOLEAN NOT NULL DEFAULT false,
    paid_at TIMESTAMPTZ,
    refunded_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ
);

-- PLATFORM
CREATE TABLE app_configs (
    id UUID PRIMARY KEY,
    platform VARCHAR(50) NOT NULL,
    minimum_version VARCHAR(40) NOT NULL,
    latest_version VARCHAR(40) NOT NULL,
    force_update BOOLEAN NOT NULL DEFAULT false,
    maintenance_mode BOOLEAN NOT NULL DEFAULT false
);

-- Reglas de negocio que las FK simples no expresan:
-- 1. Una invitación puede quedar pending sin crear Employee; al completarse el perfil se crea Employee y su membresía activa.
-- 2. La creación inicial de Company, su sucursal principal, el Employee dueño y su membresía debe ocurrir en una sola transacción.
-- 3. Company.owner_employee_id siempre identifica a un empleado existente. El dueño debe obtener su membresía en la sucursal principal.
-- 4. La asignación de cada role a su misma subsidiary se protege con FK compuesta.
-- 5. Una misma fila de Employee puede pertenecer a varias Companies mediante sus memberships y subsidiaries.
-- 6. No crear copias de companies, subsidiaries, employees, plans o subscriptions en otros esquemas; Customer es una entidad distinta.
