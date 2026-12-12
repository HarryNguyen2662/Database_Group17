CREATE FUNCTION pg_temp.expect_error(label TEXT, stmt TEXT) RETURNS VOID AS $$
BEGIN
    BEGIN
        EXECUTE stmt;
        RAISE EXCEPTION USING ERRCODE = 'XX999', MESSAGE = 'statement was accepted';
    EXCEPTION
        WHEN SQLSTATE 'XX999' THEN RAISE NOTICE 'FAIL  %  (bad row was accepted)', label;
        WHEN OTHERS THEN RAISE NOTICE 'PASS  %  -> %', label, SQLERRM;
    END;
END;
$$ LANGUAGE plpgsql;

\o /dev/null

SELECT pg_temp.expect_error('duplicate agent license_number',
  $$INSERT INTO agent(name, license_number, hire_date) VALUES ('Dup', 'TX-100234', '2024-01-01')$$);
SELECT pg_temp.expect_error('duplicate client email',
  $$INSERT INTO client(name, email) VALUES ('Dup', 'olivia.bennett@example.com')$$);
SELECT pg_temp.expect_error('duplicate property address + unit',
  $$INSERT INTO property(address, city, state, zip_code, type) VALUES ('123 Oak St', 'Denton', 'TX', '76201', 'House')$$);
SELECT pg_temp.expect_error('NULL agent name',
  $$INSERT INTO agent(name, license_number, hire_date) VALUES (NULL, 'TX-999', '2024-01-01')$$);

SELECT pg_temp.expect_error('showing for a missing listing',
  $$INSERT INTO showing(listing_id, client_id, showing_datetime) VALUES (999, 1, now())$$);
SELECT pg_temp.expect_error('listing for a missing agent',
  $$INSERT INTO listing(property_id, agent_id, list_date, asking_price, listing_type) VALUES (2, 999, '2025-12-01', 1000, 'Sale')$$);
SELECT pg_temp.expect_error('delete a property that has listings',
  $$DELETE FROM property WHERE property_id = 1$$);
SELECT pg_temp.expect_error('delete an agent that has listings',
  $$DELETE FROM agent WHERE agent_id = 1$$);

SELECT pg_temp.expect_error('invalid property type',
  $$INSERT INTO property(address, city, state, zip_code, type) VALUES ('1 Test St', 'Denton', 'TX', '76201', 'Castle')$$);
SELECT pg_temp.expect_error('negative bedrooms',
  $$INSERT INTO property(address, city, state, zip_code, type, bedrooms) VALUES ('2 Test St', 'Denton', 'TX', '76201', 'House', -1)$$);
SELECT pg_temp.expect_error('negative client budget',
  $$INSERT INTO client(name, budget) VALUES ('Neg', -5)$$);
SELECT pg_temp.expect_error('asking_price of zero',
  $$INSERT INTO listing(property_id, agent_id, list_date, asking_price, listing_type, listing_status) VALUES (2, 1, '2025-12-01', 0, 'Sale', 'Withdrawn')$$);
SELECT pg_temp.expect_error('invalid listing_status',
  $$INSERT INTO listing(property_id, agent_id, list_date, asking_price, listing_type, listing_status) VALUES (2, 1, '2025-12-01', 100, 'Sale', 'Pending')$$);
SELECT pg_temp.expect_error('commission_rate above 15%',
  $$INSERT INTO transaction_record(listing_id, client_id, transaction_date, final_price, commission_rate) VALUES (10, 2, '2025-12-01', 100, 0.20)$$);

SELECT pg_temp.expect_error('ownership end_date before start_date',
  $$INSERT INTO ownership(owner_id, property_id, start_date, end_date) VALUES (1, 2, '2025-05-01', '2025-04-01')$$);
SELECT pg_temp.expect_error('listing end_date before list_date',
  $$INSERT INTO listing(property_id, agent_id, list_date, end_date, asking_price, listing_type, listing_status) VALUES (2, 1, '2025-05-01', '2025-04-01', 100, 'Sale', 'Withdrawn')$$);
SELECT pg_temp.expect_error('lease_end before lease_start',
  $$INSERT INTO transaction_record(listing_id, client_id, transaction_date, final_price, commission_rate, lease_start, lease_end, monthly_rent) VALUES (12, 2, '2025-12-01', 100, 0.08, '2026-01-01', '2025-01-01', 100)$$);

SELECT pg_temp.expect_error('second Active listing on the same property',
  $$INSERT INTO listing(property_id, agent_id, list_date, asking_price, listing_type) VALUES (1, 1, '2025-12-01', 100, 'Sale')$$);
SELECT pg_temp.expect_error('second current owner on the same property',
  $$INSERT INTO ownership(owner_id, property_id, start_date) VALUES (1, 1, '2025-01-01')$$);
SELECT pg_temp.expect_error('second transaction on a closed listing',
  $$INSERT INTO transaction_record(listing_id, client_id, transaction_date, final_price, commission_rate) VALUES (1, 2, '2020-01-01', 100, 0.03)$$);
SELECT pg_temp.expect_error('half-filled lease terms',
  $$INSERT INTO transaction_record(listing_id, client_id, transaction_date, final_price, commission_rate, lease_start) VALUES (12, 2, '2025-12-01', 100, 0.08, '2025-12-01')$$);
SELECT pg_temp.expect_error('lease terms on a Sale listing (trigger)',
  $$INSERT INTO transaction_record(listing_id, client_id, transaction_date, final_price, commission_rate, lease_start, lease_end, monthly_rent) VALUES (10, 2, '2025-12-01', 100, 0.03, '2026-01-01', '2026-12-31', 100)$$);
SELECT pg_temp.expect_error('Rent listing closed without lease terms (trigger)',
  $$INSERT INTO transaction_record(listing_id, client_id, transaction_date, final_price, commission_rate) VALUES (12, 2, '2025-12-01', 100, 0.08)$$);

SELECT pg_temp.expect_error('second owner row for the same client',
  $$INSERT INTO owner(name, client_id) VALUES ('Duplicate buyer', 1)$$);
SELECT pg_temp.expect_error('owner linked to a missing client',
  $$INSERT INTO owner(name, client_id) VALUES ('Ghost', 999)$$);
SELECT pg_temp.expect_error('transaction with a missing buyer agent',
  $$INSERT INTO transaction_record(listing_id, client_id, buyer_agent_id, transaction_date, final_price, commission_rate) VALUES (10, 8, 999, '2025-12-01', 395000, 0.03)$$);
SELECT pg_temp.expect_error('has_pool set to NULL',
  $$INSERT INTO property(address, city, state, zip_code, type, has_pool) VALUES ('3 Test St', 'Denton', 'TX', '76201', 'House', NULL)$$);

SELECT pg_temp.expect_error('record_sale on a Rent listing',
  $$SELECT record_sale(12, 8, NULL, DATE '2026-12-10', 1000, 0.03)$$);
SELECT pg_temp.expect_error('record_sale on a listing that is already Closed',
  $$SELECT record_sale(1, 8, NULL, DATE '2026-12-10', 1000, 0.03)$$);

DO $$
BEGIN
    BEGIN
        INSERT INTO transaction_record(listing_id, client_id, transaction_date, final_price, commission_rate)
        VALUES (10, 8, '2025-12-01', 395000, 0.03);
        RAISE NOTICE 'PASS  valid sale transaction is accepted';
        RAISE EXCEPTION USING ERRCODE = 'XX999', MESSAGE = 'rollback';
    EXCEPTION WHEN SQLSTATE 'XX999' THEN NULL;
    END;
END $$;

DO $$
DECLARE
    v_status VARCHAR;
    v_client INT;
BEGIN
    BEGIN
        PERFORM record_sale(16, 8, 2, DATE '2026-12-10', 332000, 0.03);
        SELECT listing_status INTO v_status FROM listing WHERE listing_id = 16;
        SELECT o.client_id INTO v_client
        FROM ownership w JOIN owner o ON o.owner_id = w.owner_id
        WHERE w.property_id = 14 AND w.end_date IS NULL;
        IF v_status = 'Closed' AND v_client = 8 THEN
            RAISE NOTICE 'PASS  record_sale() closes the listing and makes the buyer the current owner';
        ELSE
            RAISE NOTICE 'FAIL  record_sale() left status % and current owner client %', v_status, v_client;
        END IF;
        RAISE EXCEPTION USING ERRCODE = 'XX999', MESSAGE = 'rollback';
    EXCEPTION WHEN SQLSTATE 'XX999' THEN NULL;
    END;
END $$;

\o
