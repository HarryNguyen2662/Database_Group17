-- DSCI 4710 Group 17: Real Estate Management Database
-- SQL queries (PostgreSQL). Run after schema.sql and data.sql:
--   psql -d <dbname> -f queries.sql
-- Q1-Q5 are the required business queries; Q6-Q11 are extra reports.

\echo '=== Q1. Available properties in Denton within client 8 (Noah Reed) budget ==='
SELECT p.property_id, p.address, p.city, p.type, p.bedrooms, l.asking_price
FROM listing l
JOIN property p ON p.property_id = l.property_id
JOIN client c   ON c.client_id = 8
WHERE l.listing_status = 'Active'
  AND l.listing_type = 'Sale'
  AND p.city = 'Denton'
  AND l.asking_price <= c.budget
ORDER BY l.asking_price;

\echo '=== Q2. Active listings handled by agent 2 (Marcus Bell) ==='
SELECT a.name AS agent, l.listing_id, p.address, p.city, l.listing_type, l.asking_price, l.list_date
FROM listing l
JOIN agent a    ON a.agent_id = l.agent_id
JOIN property p ON p.property_id = l.property_id
WHERE a.agent_id = 2
  AND l.listing_status = 'Active'
ORDER BY l.list_date;

\echo '=== Q3. Total sales and commission earned per agent (sales only) ==='
SELECT a.name AS agent,
       COUNT(v.transaction_id)    AS sales_closed,
       SUM(v.final_price)         AS total_sales,
       SUM(v.commission_amount)   AS total_commission
FROM agent a
LEFT JOIN v_transaction_commission v
       ON v.agent_id = a.agent_id AND v.listing_type = 'Sale'
GROUP BY a.agent_id, a.name
ORDER BY total_sales DESC NULLS LAST;

\echo '=== Q4. Properties with the most showings that have not sold (still actively listed) ==='
SELECT p.property_id, p.address, p.city, l.listing_type, l.asking_price,
       COUNT(s.showing_id) AS showings
FROM listing l
JOIN property p ON p.property_id = l.property_id
JOIN showing s  ON s.listing_id = l.listing_id
WHERE l.listing_status = 'Active'
  AND NOT EXISTS (SELECT 1 FROM transaction_record t WHERE t.listing_id = l.listing_id)
GROUP BY p.property_id, p.address, p.city, l.listing_type, l.asking_price
ORDER BY showings DESC, p.property_id
LIMIT 5;

\echo '=== Q5. Complete history of client 2 (Daniel Foster): showings and transactions ==='
SELECT 'Showing' AS event, s.showing_datetime::date AS event_date, p.address, l.listing_type,
       s.feedback AS detail
FROM showing s
JOIN listing l  ON l.listing_id = s.listing_id
JOIN property p ON p.property_id = l.property_id
WHERE s.client_id = 2
UNION ALL
SELECT 'Transaction', t.transaction_date, p.address, l.listing_type,
       'Final price ' || t.final_price
FROM transaction_record t
JOIN listing l  ON l.listing_id = t.listing_id
JOIN property p ON p.property_id = l.property_id
WHERE t.client_id = 2
ORDER BY event_date;

-- Extra reporting queries: ownership history, market stats, agent performance

\echo '=== Q6. Current owner of every property ==='
SELECT p.property_id, p.address, p.unit_number, p.city, o.name AS current_owner, w.start_date AS owner_since
FROM property p
JOIN ownership w ON w.property_id = p.property_id AND w.end_date IS NULL
JOIN owner o     ON o.owner_id = w.owner_id
ORDER BY p.property_id;

\echo '=== Q7. Ownership history of 123 Oak St (property 1) ==='
SELECT o.name, w.start_date, COALESCE(w.end_date::text, 'current') AS end_date
FROM ownership w
JOIN owner o ON o.owner_id = w.owner_id
WHERE w.property_id = 1
ORDER BY w.start_date;

\echo '=== Q8. Listings per city: count and average asking price (active sales) ==='
SELECT p.city, COUNT(*) AS active_sale_listings, ROUND(AVG(l.asking_price), 2) AS avg_asking_price
FROM listing l
JOIN property p ON p.property_id = l.property_id
WHERE l.listing_status = 'Active' AND l.listing_type = 'Sale'
GROUP BY p.city
ORDER BY active_sale_listings DESC, p.city;

\echo '=== Q9. Days on market for closed listings, with sale price vs asking price ==='
SELECT l.listing_id, p.address, l.listing_type,
       (l.end_date - l.list_date) AS days_on_market,
       l.asking_price, t.final_price,
       ROUND((t.final_price / l.asking_price - 1) * 100, 1) AS pct_vs_asking
FROM listing l
JOIN property p           ON p.property_id = l.property_id
JOIN transaction_record t ON t.listing_id = l.listing_id
WHERE l.listing_type = 'Sale'
ORDER BY days_on_market;

\echo '=== Q10. Clients who have viewed properties but never bought or rented ==='
SELECT c.client_id, c.name, COUNT(s.showing_id) AS showings
FROM client c
JOIN showing s ON s.client_id = c.client_id
LEFT JOIN transaction_record t ON t.client_id = c.client_id
WHERE t.transaction_id IS NULL
GROUP BY c.client_id, c.name
ORDER BY showings DESC;

\echo '=== Q11. Agents with their active listing count and total commission (all deal types) ==='
SELECT a.name,
       (SELECT COUNT(*) FROM listing l WHERE l.agent_id = a.agent_id AND l.listing_status = 'Active') AS active_listings,
       COALESCE((SELECT SUM(v.commission_amount) FROM v_transaction_commission v WHERE v.agent_id = a.agent_id), 0) AS total_commission
FROM agent a
ORDER BY total_commission DESC;
