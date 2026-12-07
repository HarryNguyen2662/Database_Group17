-- DSCI 4710 Group 17: data consistency checks (PostgreSQL). Run after schema.sql and data.sql:
--   psql -d <dbname> -f checks.sql
-- Each query lists rows that BREAK a rule, so every check should return 0 rows.
-- These rules are not enforced by constraints (see "Known limits" in README.md).

\echo '=== C1. Closed listings with no transaction (expect 0 rows) ==='
SELECT l.listing_id FROM listing l
LEFT JOIN transaction_record t ON t.listing_id = l.listing_id
WHERE l.listing_status = 'Closed' AND t.transaction_id IS NULL;

\echo '=== C2. Transactions whose listing is not Closed (expect 0 rows) ==='
SELECT t.transaction_id, l.listing_status FROM transaction_record t
JOIN listing l ON l.listing_id = t.listing_id
WHERE l.listing_status <> 'Closed';

\echo '=== C3. Transaction date differs from listing end_date (expect 0 rows) ==='
SELECT t.transaction_id FROM transaction_record t
JOIN listing l ON l.listing_id = t.listing_id
WHERE t.transaction_date <> l.end_date;

\echo '=== C4. Every closed sale has an ownership change on its date (expect 0 rows) ==='
SELECT t.transaction_id FROM transaction_record t
JOIN listing l ON l.listing_id = t.listing_id
WHERE l.listing_type = 'Sale'
  AND NOT EXISTS (SELECT 1 FROM ownership o
                  WHERE o.property_id = l.property_id AND o.end_date = t.transaction_date);

\echo '=== C5. Ownership periods that overlap for the same property (expect 0 rows) ==='
SELECT a.property_id, a.ownership_id, b.ownership_id AS overlaps_with
FROM ownership a JOIN ownership b
  ON a.property_id = b.property_id AND a.ownership_id < b.ownership_id
 AND a.start_date <= COALESCE(b.end_date, 'infinity') AND b.start_date <= COALESCE(a.end_date, 'infinity');

\echo '=== C6. Showings dated before the listing started or after it ended (expect 0 rows) ==='
SELECT s.showing_id FROM showing s JOIN listing l ON l.listing_id = s.listing_id
WHERE s.showing_datetime::date < l.list_date
   OR s.showing_datetime::date > COALESCE(l.end_date, 'infinity');

\echo '=== C7. Properties with an Active listing but no current owner (expect 0 rows) ==='
SELECT l.property_id FROM listing l
WHERE l.listing_status = 'Active'
  AND NOT EXISTS (SELECT 1 FROM ownership o WHERE o.property_id = l.property_id AND o.end_date IS NULL);

\echo '=== C8. Rent transactions where final_price <> monthly_rent x lease months (expect 0 rows) ==='
SELECT transaction_id FROM transaction_record
WHERE lease_start IS NOT NULL
  AND final_price <> monthly_rent * ((EXTRACT(YEAR FROM age(lease_end + 1, lease_start)) * 12)
                                    + EXTRACT(MONTH FROM age(lease_end + 1, lease_start)));
