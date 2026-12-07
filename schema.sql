-- DSCI 4710 Group 17: Real Estate Management Database
-- Relational schema (PostgreSQL 14).
--
-- Defines all eight tables, their constraints and indexes, the
-- transaction-type trigger, and the commission view.
-- Safe to re-run: the DROP statements below rebuild the schema from scratch.
-- Run order: schema.sql -> data.sql -> queries.sql / tests.sql / checks.sql

DROP VIEW IF EXISTS v_transaction_commission;
DROP TABLE IF EXISTS transaction_record, showing, listing, ownership, property, client, agent, owner CASCADE;

-- People: property owners (individuals and companies)
CREATE TABLE owner (
    owner_id SERIAL PRIMARY KEY,
    name     VARCHAR(100) NOT NULL,
    phone    VARCHAR(20),
    email    VARCHAR(100) UNIQUE
);

-- People: licensed agents who handle the listings
CREATE TABLE agent (
    agent_id       SERIAL PRIMARY KEY,
    name           VARCHAR(100) NOT NULL,
    license_number VARCHAR(30) NOT NULL UNIQUE,
    phone          VARCHAR(20),
    email          VARCHAR(100) UNIQUE,
    hire_date      DATE NOT NULL
);

-- People: buyers and renters
CREATE TABLE client (
    client_id SERIAL PRIMARY KEY,
    name      VARCHAR(100) NOT NULL,
    phone     VARCHAR(20),
    email     VARCHAR(100) UNIQUE,
    budget    NUMERIC(12,2) CHECK (budget >= 0)
);

-- The property itself. Asking price and status live on listing, not here,
-- because the same property can be listed again at a different price.
CREATE TABLE property (
    property_id SERIAL PRIMARY KEY,
    address     VARCHAR(150) NOT NULL,
    unit_number VARCHAR(20) NOT NULL DEFAULT '',  -- empty string for stand-alone houses
    city        VARCHAR(60) NOT NULL,
    state       CHAR(2) NOT NULL,
    zip_code    VARCHAR(10) NOT NULL,
    type        VARCHAR(20) NOT NULL
                CHECK (type IN ('House','Condo','Townhouse','Apartment','Land')),
    bedrooms    SMALLINT CHECK (bedrooms >= 0),
    bathrooms   NUMERIC(3,1) CHECK (bathrooms >= 0),
    square_feet INT CHECK (square_feet > 0),
    UNIQUE (address, unit_number, city, state, zip_code)
);

-- Ownership history: which owner held which property, and when
CREATE TABLE ownership (
    ownership_id SERIAL PRIMARY KEY,
    owner_id     INT NOT NULL REFERENCES owner(owner_id),
    property_id  INT NOT NULL REFERENCES property(property_id),
    start_date   DATE NOT NULL,
    end_date     DATE,                            -- NULL = current owner
    UNIQUE (property_id, owner_id, start_date),
    CHECK (end_date IS NULL OR end_date >= start_date)
);

-- at most one current owner per property
CREATE UNIQUE INDEX uq_ownership_current ON ownership(property_id) WHERE end_date IS NULL;

-- One offer of a property for sale or rent, handled by one agent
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

-- at most one active listing per property
CREATE UNIQUE INDEX uq_listing_one_active ON listing(property_id) WHERE listing_status = 'Active';

-- One client viewing one listed property
CREATE TABLE showing (
    showing_id       SERIAL PRIMARY KEY,
    listing_id       INT NOT NULL REFERENCES listing(listing_id),
    client_id        INT NOT NULL REFERENCES client(client_id),
    showing_datetime TIMESTAMP NOT NULL,
    feedback         TEXT,
    UNIQUE (listing_id, client_id, showing_datetime)
);

-- A closed deal: the completed sale or lease of one listing
CREATE TABLE transaction_record (                 -- TRANSACTION is a reserved word
    transaction_id   SERIAL PRIMARY KEY,
    listing_id       INT NOT NULL UNIQUE REFERENCES listing(listing_id),  -- a listing closes at most once
    client_id        INT NOT NULL REFERENCES client(client_id),
    transaction_date DATE NOT NULL,
    final_price      NUMERIC(12,2) NOT NULL CHECK (final_price > 0),
    commission_rate  NUMERIC(5,4) NOT NULL CHECK (commission_rate BETWEEN 0 AND 0.15),
    lease_start      DATE,                        -- lease terms: NULL for sales
    lease_end        DATE,
    monthly_rent     NUMERIC(10,2) CHECK (monthly_rent > 0),
    CHECK (lease_end > lease_start),
    CHECK ((lease_start IS NULL AND lease_end IS NULL AND monthly_rent IS NULL)
        OR (lease_start IS NOT NULL AND lease_end IS NOT NULL AND monthly_rent IS NOT NULL))
);

-- A CHECK cannot look at another table, so a trigger makes sure a lease
-- (lease_start filled) belongs to a Rent listing and a sale belongs to a Sale listing.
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

-- commission amount is derived (final_price * commission_rate), exposed via a view
CREATE VIEW v_transaction_commission AS
SELECT t.*, l.agent_id, l.property_id, l.listing_type,
       ROUND(t.final_price * t.commission_rate, 2) AS commission_amount
FROM transaction_record t
JOIN listing l ON l.listing_id = t.listing_id;

-- Lookup indexes for the joins and filters used in queries.sql
CREATE INDEX idx_property_city    ON property(city);
CREATE INDEX idx_listing_agent    ON listing(agent_id);
CREATE INDEX idx_listing_property ON listing(property_id);
CREATE INDEX idx_ownership_owner  ON ownership(owner_id);
CREATE INDEX idx_showing_client   ON showing(client_id);
