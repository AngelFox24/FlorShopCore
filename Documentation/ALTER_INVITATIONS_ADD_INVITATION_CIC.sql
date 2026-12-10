-- Agrega invitation_cic a la tabla invitations para bases de datos existentes.
-- Los registros actuales reciben un UUID generado en texto.

ALTER TABLE invitations
    ADD COLUMN IF NOT EXISTS invitation_cic VARCHAR(255);

UPDATE invitations
    SET invitation_cic = gen_random_uuid()::text
    WHERE invitation_cic IS NULL;

ALTER TABLE invitations
    ALTER COLUMN invitation_cic SET NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS invitations_invitation_cic_unique
    ON invitations (invitation_cic);
