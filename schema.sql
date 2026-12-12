DROP VIEW IF EXISTS v_transaction_commission;
DROP TABLE IF EXISTS transaction_record, showing, listing, ownership, property, owner, client, agent CASCADE;
DROP FUNCTION IF EXISTS record_sale(INT, INT, INT, DATE, NUMERIC, NUMERIC);
DROP FUNCTION IF EXISTS check_transaction_type();

CREATE TABLE client (
    client_id SERIAL PRIMARY KEY,
    name      VARCHAR(100) NOT NULL,
    phone     VARCHAR(20),
    email     VARCHAR(100) UNIQUE,
    budget    NUMERIC(12,2) CHECK (budget >= 0)
);

CREATE TABLE owner (
    owner_id  SERIAL PRIMARY KEY,
    name      VARCHAR(100) NOT NULL,
    phone     VARCHAR(20),
    email     VARCHAR(100) UNIQUE,
    client_id INT UNIQUE REFERENCES client(client_id)
);

CREATE TABLE agent (
    agent_id       SERIAL PRIMARY KEY,
    name           VARCHAR(100) NOT NULL,
    license_number VARCHAR(30) NOT NULL UNIQUE,
    phone          VARCHAR(20),
    email          VARCHAR(100) UNIQUE,
    hire_date      DATE NOT NULL
);

CREATE TABLE property (
    property_id     SERIAL PRIMARY KEY,
    address         VARCHAR(150) NOT NULL,
    unit_number     VARCHAR(20) NOT NULL DEFAULT '',
    city            VARCHAR(60) NOT NULL,
    state           CHAR(2) NOT NULL,
    zip_code        VARCHAR(10) NOT NULL,
    type            VARCHAR(20) NOT NULL
                    CHECK (type IN ('House','Condo','Townhouse','Apartment','Land')),
    bedrooms        SMALLINT CHECK (bedrooms >= 0),
    bathrooms       NUMERIC(3,1) CHECK (bathrooms >= 0),
    square_feet     INT CHECK (square_feet > 0),
    school_district VARCHAR(60),
    has_pool        BOOLEAN NOT NULL DEFAULT FALSE,
    photo_url       VARCHAR(200),
    UNIQUE (address, unit_number, city, state, zip_code)
);

CREATE TABLE ownership (
    ownership_id SERIAL PRIMARY KEY,
    owner_id     INT NOT NULL REFERENCES owner(owner_id),
    property_id  INT NOT NULL REFERENCES property(property_id),
    start_date   DATE NOT NULL,
    end_date     DATE,
    UNIQUE (property_id, owner_id, start_date),
    CHECK (end_date IS NULL OR end_date >= start_date)
);

CREATE UNIQUE INDEX uq_ownership_current ON ownership(property_id) WHERE end_date IS NULL;

CREATE TABLE listing (
    listing_id     SERIAL PRIMARY KEY,
    property_id    INT NOT NULL REFERENCES property(property_id),
    agent_id       INT NOT NULL REFERENCES agent(agent_id),
    list_date      DATE NOT NULL,
    end_date       DATE,
    asking_price   NUMERIC(12,2) NOT NULL CHECK (asking_price > 0),
    listing_type   VARCHAR(4) NOT NULL CHECK (listing_type IN ('Sale','Rent')),
    listing_status VARCHAR(10) NOT NULL DEFAULT 'Active'
                   CHECK (listing_status IN ('Active','Closed','Expired','Withdrawn')),
    CHECK (end_date IS NULL OR end_date >= list_date)
);

CREATE UNIQUE INDEX uq_listing_one_active ON listing(property_id) WHERE listing_status = 'Active';

CREATE TABLE showing (
    showing_id       SERIAL PRIMARY KEY,
    listing_id       INT NOT NULL REFERENCES listing(listing_id),
    client_id        INT NOT NULL REFERENCES client(client_id),
    showing_datetime TIMESTAMP NOT NULL,
    feedback         TEXT,
    UNIQUE (listing_id, client_id, showing_datetime)
);

CREATE TABLE transaction_record (
    transaction_id   SERIAL PRIMARY KEY,
    listing_id       INT NOT NULL UNIQUE REFERENCES listing(listing_id),
    client_id        INT NOT NULL REFERENCES client(client_id),
    buyer_agent_id   INT REFERENCES agent(agent_id),
    transaction_date DATE NOT NULL,
    final_price      NUMERIC(12,2) NOT NULL CHECK (final_price > 0),
    commission_rate  NUMERIC(5,4) NOT NULL CHECK (commission_rate BETWEEN 0 AND 0.15),
    lease_start      DATE,
    lease_end        DATE,
    monthly_rent     NUMERIC(10,2) CHECK (monthly_rent > 0),
    CHECK (lease_end > lease_start),
    CHECK ((lease_start IS NULL AND lease_end IS NULL AND monthly_rent IS NULL)
        OR (lease_start IS NOT NULL AND lease_end IS NOT NULL AND monthly_rent IS NOT NULL))
);

COMMENT ON COLUMN listing.asking_price IS
    'Sale listing: asking price of the property. Rent listing: asking rent per month.';
COMMENT ON COLUMN transaction_record.final_price IS
    'Sale: agreed price. Lease: total rent over the lease (monthly_rent x number of months).';
COMMENT ON COLUMN transaction_record.commission_rate IS
    'Fraction of final_price paid to the listing agent (0 to 0.15).';
COMMENT ON COLUMN owner.client_id IS
    'Set when a buyer first becomes an owner. Name, phone and email are copied from the client.';

CREATE OR REPLACE FUNCTION check_transaction_type() RETURNS TRIGGER AS $$
DECLARE
    l_type VARCHAR(4);
BEGIN
    SELECT listing_type INTO l_type FROM listing WHERE listing_id = NEW.listing_id;
    IF NEW.lease_start IS NOT NULL AND l_type <> 'Rent' THEN
        RAISE EXCEPTION 'Lease terms are only allowed for Rent listings (listing %)', NEW.listing_id;
    END IF;
    IF NEW.lease_start IS NULL AND l_type <> 'Sale' THEN
        RAISE EXCEPTION 'A Rent listing needs lease terms (listing %)', NEW.listing_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_transaction_type
BEFORE INSERT OR UPDATE ON transaction_record
FOR EACH ROW EXECUTE FUNCTION check_transaction_type();

CREATE VIEW v_transaction_commission AS
SELECT t.*, l.agent_id, l.property_id, l.listing_type,
       ROUND(t.final_price * t.commission_rate, 2) AS commission_amount
FROM transaction_record t
JOIN listing l ON l.listing_id = t.listing_id;

CREATE OR REPLACE FUNCTION record_sale(
    p_listing_id     INT,
    p_client_id      INT,
    p_buyer_agent_id INT,
    p_date           DATE,
    p_price          NUMERIC,
    p_rate           NUMERIC
) RETURNS INT AS $$
DECLARE
    l       listing%ROWTYPE;
    v_owner INT;
    v_txn   INT;
BEGIN
    SELECT * INTO l FROM listing WHERE listing_id = p_listing_id;
    IF NOT FOUND OR l.listing_type <> 'Sale' OR l.listing_status <> 'Active' THEN
        RAISE EXCEPTION 'Listing % is not an Active Sale listing', p_listing_id;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM client WHERE client_id = p_client_id) THEN
        RAISE EXCEPTION 'Client % does not exist', p_client_id;
    END IF;

    SELECT owner_id INTO v_owner FROM owner WHERE client_id = p_client_id;
    IF v_owner IS NULL THEN
        INSERT INTO owner (name, phone, email, client_id)
        SELECT name, phone, email, client_id FROM client
        WHERE client_id = p_client_id RETURNING owner_id INTO v_owner;
    END IF;

    INSERT INTO transaction_record (listing_id, client_id, buyer_agent_id,
                                    transaction_date, final_price, commission_rate)
    VALUES (p_listing_id, p_client_id, p_buyer_agent_id, p_date, p_price, p_rate)
    RETURNING transaction_id INTO v_txn;

    UPDATE listing SET listing_status = 'Closed', end_date = p_date
    WHERE listing_id = p_listing_id;

    UPDATE ownership SET end_date = p_date
    WHERE property_id = l.property_id AND end_date IS NULL;

    INSERT INTO ownership (owner_id, property_id, start_date)
    VALUES (v_owner, l.property_id, p_date + 1);

    RETURN v_txn;
END;
$$ LANGUAGE plpgsql;

CREATE INDEX idx_property_city     ON property(city);
CREATE INDEX idx_property_district ON property(school_district);
CREATE INDEX idx_listing_agent     ON listing(agent_id);
CREATE INDEX idx_listing_property  ON listing(property_id);
CREATE INDEX idx_ownership_owner   ON ownership(owner_id);
CREATE INDEX idx_showing_client    ON showing(client_id);
