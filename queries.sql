\echo '=== Q1 (a). Active sale listings in Denton between $250,000 and $400,000 ==='
SELECT p.property_id, p.address, p.city, p.type, p.bedrooms, l.asking_price
FROM listing l
JOIN property p ON p.property_id = l.property_id
WHERE l.listing_status = 'Active'
  AND l.listing_type = 'Sale'
  AND p.city = 'Denton'
  AND l.asking_price BETWEEN 250000 AND 400000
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

\echo '=== Q4. Active sale listings with the most showings and no transaction ==='
SELECT p.property_id, p.address, p.city, l.listing_type, l.asking_price,
       COUNT(s.showing_id) AS showings
FROM listing l
JOIN property p ON p.property_id = l.property_id
JOIN showing s  ON s.listing_id = l.listing_id
WHERE l.listing_status = 'Active'
  AND l.listing_type = 'Sale'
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
ORDER BY showings DESC, c.name;

\echo '=== Q11. Agents with their active listing count and total commission (all deal types) ==='
SELECT a.name,
       (SELECT COUNT(*) FROM listing l WHERE l.agent_id = a.agent_id AND l.listing_status = 'Active') AS active_listings,
       COALESCE((SELECT SUM(v.commission_amount) FROM v_transaction_commission v WHERE v.agent_id = a.agent_id), 0) AS total_commission
FROM agent a
ORDER BY total_commission DESC;

\echo '=== Q12 (b). Denton ISD houses with at least 4 bedrooms and no pool ==='
SELECT property_id, address, city, bedrooms, school_district, has_pool
FROM property
WHERE school_district = 'Denton ISD'
  AND bedrooms >= 4
  AND NOT has_pool
ORDER BY property_id;

\echo '=== Q13 (c). Agents ranked by sales value in 2025 ==='
SELECT RANK() OVER (ORDER BY SUM(t.final_price) DESC) AS rank,
       a.name AS agent,
       COUNT(*)            AS sales_closed,
       SUM(t.final_price)  AS total_sales
FROM transaction_record t
JOIN listing l ON l.listing_id = t.listing_id
JOIN agent a   ON a.agent_id = l.agent_id
WHERE l.listing_type = 'Sale'
  AND EXTRACT(YEAR FROM t.transaction_date) = 2025
GROUP BY a.agent_id, a.name
ORDER BY rank, a.name;

\echo '=== Q14 (d). Average selling price and days on market per agent (sales) ==='
SELECT a.name, COUNT(t.transaction_id) AS sales_closed,
       ROUND(AVG(t.final_price), 2) AS avg_selling_price,
       ROUND(AVG(l.end_date - l.list_date), 1) AS avg_days_on_market
FROM agent a
LEFT JOIN listing l ON l.agent_id = a.agent_id
                   AND l.listing_type = 'Sale' AND l.listing_status = 'Closed'
LEFT JOIN transaction_record t ON t.listing_id = l.listing_id
GROUP BY a.agent_id, a.name
ORDER BY a.name;

\echo '=== Q15 (e). Photo of the most expensive house on the market ==='
SELECT p.address, p.city, l.asking_price, p.photo_url
FROM listing l
JOIN property p ON p.property_id = l.property_id
WHERE l.listing_status = 'Active'
  AND l.listing_type = 'Sale'
  AND p.type = 'House'
ORDER BY l.asking_price DESC
LIMIT 1;

\echo '=== Q16 (f). Record a sale: client 8 buys listing 16 with buyer agent 2 (rolled back) ==='
BEGIN;
SELECT record_sale(16, 8, 2, DATE '2026-12-10', 332000, 0.03) AS new_transaction_id;
SELECT listing_id, listing_status, end_date FROM listing WHERE listing_id = 16;
SELECT o.name AS owner, w.start_date, COALESCE(w.end_date::text, 'current') AS end_date
FROM ownership w
JOIN owner o ON o.owner_id = w.owner_id
WHERE w.property_id = 14
ORDER BY w.start_date;
ROLLBACK;

\echo '=== Q17 (g). Add a new agent (rolled back) ==='
BEGIN;
INSERT INTO agent (agent_id, name, license_number, phone, email, hire_date)
VALUES ((SELECT MAX(agent_id) + 1 FROM agent), 'Test Agent', 'TX-999999',
        '940-555-0299', 'test.agent@agency.example.com', DATE '2026-12-11')
RETURNING agent_id, name, license_number, hire_date;
ROLLBACK;
