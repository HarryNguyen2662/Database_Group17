# Real Estate Management Database — DSCI 4710, Group 17

Members: Hayley Vu (Design and Schema), Toan Nguyen (Implementation and Data), An Nguyen (Queries, Testing, Documentation)

A relational database for a real estate agency: properties and their ownership history, agents, clients, listings,
showings, and completed sale/lease transactions. DBMS: PostgreSQL (the scripts were verified on a clean PostgreSQL 14 server
and use nothing newer than PostgreSQL 11).

## Files

| File | Purpose |
|---|---|
| `schema.sql` | CREATE TABLE statements, constraints, partial unique indexes, trigger, commission view, `record_sale()` |
| `data.sql` | Sample data, 130 rows (15 owners, 4 agents, 12 clients, 16 properties, 22 ownerships, 19 listings, 32 showings, 10 transactions) |
| `queries.sql` | 17 queries: Q1 and Q12-Q17 answer the seven standard questions, Q2-Q11 are our own |
| `tests.sql` | 31 constraint tests (29 bad rows must be rejected, 2 valid cases must be accepted) |
| `checks.sql` | 10 data-consistency checks (each must return 0 rows) |
| `output/` | Saved results of `queries.sql`, `tests.sql`, `checks.sql` and the load step |
| `screenshots/` | Terminal-style images of the load, query, test and check results |
| `er_diagram.png` | ER diagram (crow's foot notation) |
| `Database Systems Group 17 Project Proposal.docx` | Proposal: scope, entities, timeline, responsibilities |
| `Group_17_Project_ER_Diagram_and_Schema (1).docx` | First version of the ERD and schema document (before the buyer link, `record_sale()` and the new columns; the final report supersedes it) |
| `Group17_Real_Estate_Presentation.pptx` | Presentation slides |

## How to run

```bash
createdb realestate
psql -d realestate -f schema.sql -f data.sql   # build and fill (safe to re-run)
psql -d realestate -f queries.sql              # 17 queries (Q16 and Q17 roll back)
psql -d realestate -f tests.sql                # constraint tests (rolls everything back)
psql -d realestate -f checks.sql               # data-consistency checks (all should return 0 rows)
```

## Design summary

Eight tables: `client`, `owner`, `agent`, `property`, `ownership`, `listing`, `showing`, `transaction_record`.

- **Ownership history.** `ownership` links owners to properties over time; the current owner is the row with `end_date IS NULL`
  (partial unique index, so one current owner per property).
- **Listing vs. property.** A property can be listed many times (relisted after expiring). Price and status live on `listing`
  (`asking_price`, `listing_status`), not on `property`. A partial unique index allows only one `Active` listing per property.
- **Transactions.** `transaction_record` has `UNIQUE(listing_id)`: a listing closes at most once. Lease terms
  (`lease_start`, `lease_end`, `monthly_rent`) are all filled for rentals and all empty for sales (CHECK).
  A trigger (`trg_transaction_type`) enforces that leases belong to `Rent` listings and sales to `Sale` listings,
  which a CHECK cannot do because it spans two tables. `buyer_agent_id` optionally names the buyer's agent.
- **Buyer becomes owner.** `owner.client_id` (unique, optional) links an owner to the client they were before buying.
  `record_sale()` records a sale in one call: it finds or creates the buyer's owner row, inserts the transaction,
  closes the listing, ends the seller's ownership on the sale date and starts the buyer's the next day.
- **Commission.** Stored as `commission_rate` (0-15%); the amount is derived in the view `v_transaction_commission`.
- **Normalization.** Every table has a surrogate primary key. The design is in 3NF with deliberate exceptions: ZIP code
  determines city and state on `property`, `final_price` of a lease repeats `monthly_rent` times the months, and a buyer's name,
  phone and email are copied from `client` into `owner`. `transaction` is a reserved word, so the table is `transaction_record`.

Data conventions: for a rental, `final_price` is the total rent over the lease (monthly rent x 12) and the commission rate is 8%,
so `asking_price` on a `Rent` listing is per month. `client.budget` is the maximum price for buyers and the maximum monthly
rent for renters. `property.photo_url` stores only a path; the image files are not in the repository.

## Query results

Output of `queries.sql` (see also `output/queries_output.txt`). Q3 counts sales only, Q11 counts sales and leases,
so an agent's commission differs between the two.

```text
=== Q1 (a). Active sale listings in Denton between $250,000 and $400,000 ===
 property_id |   address    |  city  | type  | bedrooms | asking_price 
-------------+--------------+--------+-------+----------+--------------
          14 | 640 Ridge Rd | Denton | House |        3 |    335000.00
           1 | 123 Oak St   | Denton | House |        3 |    399000.00
(2 rows)

=== Q2. Active listings handled by agent 2 (Marcus Bell) ===
    agent    | listing_id |   address    |  city  | listing_type | asking_price | list_date  
-------------+------------+--------------+--------+--------------+--------------+------------
 Marcus Bell |         10 | 123 Oak St   | Denton | Sale         |    399000.00 | 2024-06-01
 Marcus Bell |         15 | 310 Birch Rd | Denton | Sale         |     95000.00 | 2025-08-01
(2 rows)

=== Q3. Total sales and commission earned per agent (sales only) ===
      agent      | sales_closed | total_sales | total_commission 
-----------------+--------------+-------------+------------------
 Emily Ross      |            3 |  1163000.00 |         34890.00
 Sofia Alvarez   |            2 |  1012000.00 |         26835.00
 Marcus Bell     |            1 |   478000.00 |         14340.00
 James Whitfield |            0 |             |                 
(4 rows)

=== Q4. Active sale listings with the most showings and no transaction ===
 property_id |    address    |  city  | listing_type | asking_price | showings 
-------------+---------------+--------+--------------+--------------+----------
           1 | 123 Oak St    | Denton | Sale         |    399000.00 |        4
           6 | 2020 Cedar Ln | Plano  | Sale         |    389000.00 |        2
          10 | 77 Sunset Dr  | Frisco | Sale         |    625000.00 |        2
           4 | 12 Main St    | Dallas | Sale         |    265000.00 |        1
          11 | 310 Birch Rd  | Denton | Sale         |     95000.00 |        1
(5 rows)

=== Q5. Complete history of client 2 (Daniel Foster): showings and transactions ===
    event    | event_date |    address    | listing_type |              detail               
-------------+------------+---------------+--------------+-----------------------------------
 Showing     | 2021-04-18 | 123 Oak St    | Sale         | Good layout, needs minor updates.
 Transaction | 2021-06-30 | 123 Oak St    | Sale         | Final price 290000.00
 Showing     | 2025-02-08 | 456 Maple Ave | Sale         | Price is a bit high.
(3 rows)

=== Q6. Current owner of every property ===
 property_id |      address      | unit_number |  city  |    current_owner     | owner_since 
-------------+-------------------+-------------+--------+----------------------+-------------
           1 | 123 Oak St        |             | Denton | Daniel Foster        | 2021-07-01
           2 | 456 Maple Ave     |             | Denton | Ethan Brooks         | 2025-03-21
           3 | 789 Elm Dr        |             | Dallas | Olivia Bennett       | 2019-09-02
           4 | 12 Main St        | 4B          | Dallas | Sunrise Holdings LLC | 2020-03-01
           5 | 12 Main St        | 7A          | Dallas | Sunrise Holdings LLC | 2020-03-01
           6 | 2020 Cedar Ln     |             | Plano  | Greenway Properties  | 2017-08-20
           7 | 88 Pine Ct        |             | Plano  | Grace Lin            | 2022-04-16
           8 | 500 Lakeview Blvd | 210         | Frisco | Greenway Properties  | 2019-11-01
           9 | 500 Lakeview Blvd | 305         | Frisco | Greenway Properties  | 2019-11-01
          10 | 77 Sunset Dr      |             | Frisco | Robert Hayes         | 2016-07-12
          11 | 310 Birch Rd      |             | Denton | Michael Torres       | 2010-02-01
          12 | 901 Willow Way    |             | Dallas | Patricia Moreno      | 2021-01-10
          13 | 15 Park Pl        |             | Plano  | David Kim            | 2020-10-05
          14 | 640 Ridge Rd      |             | Denton | Susan Patel          | 2023-03-18
          15 | 1822 Creek Rd     |             | Denton | Priya Shah           | 2025-07-05
          16 | 4410 Heritage Way |             | Dallas | Ryan Cooper          | 2026-05-17
(16 rows)

=== Q7. Ownership history of 123 Oak St (property 1) ===
     name      | start_date |  end_date  
---------------+------------+------------
 Linda Carter  | 2015-03-01 | 2021-06-30
 Daniel Foster | 2021-07-01 | current
(2 rows)

=== Q8. Listings per city: count and average asking price (active sales) ===
  city  | active_sale_listings | avg_asking_price 
--------+----------------------+------------------
 Denton |                    3 |        276333.33
 Dallas |                    1 |        265000.00
 Frisco |                    1 |        625000.00
 Plano  |                    1 |        389000.00
(4 rows)

=== Q9. Days on market for closed listings, with sale price vs asking price ===
 listing_id |      address      | listing_type | days_on_market | asking_price | final_price | pct_vs_asking 
------------+-------------------+--------------+----------------+--------------+-------------+---------------
         18 | 1822 Creek Rd     | Sale         |             50 |    562000.00 |   548000.00 |          -2.5
          1 | 789 Elm Dr        | Sale         |             62 |    330000.00 |   325000.00 |          -1.5
          4 | 456 Maple Ave     | Sale         |             69 |    485000.00 |   478000.00 |          -1.4
          3 | 88 Pine Ct        | Sale         |             73 |    720000.00 |   705000.00 |          -2.1
         19 | 4410 Heritage Way | Sale         |             75 |    313000.00 |   307000.00 |          -1.9
          2 | 123 Oak St        | Sale         |             90 |    295000.00 |   290000.00 |          -1.7
(6 rows)

=== Q10. Clients who have viewed properties but never bought or rented ===
 client_id |     name      | showings 
-----------+---------------+----------
         9 | Isabella Diaz |        6
         8 | Noah Reed     |        6
        10 | Jack Murphy   |        5
(3 rows)

=== Q11. Agents with their active listing count and total commission (all deal types) ===
      name       | active_listings | total_commission 
-----------------+-----------------+------------------
 Emily Ross      |               1 |         34890.00
 Sofia Alvarez   |               2 |         26835.00
 Marcus Bell     |               2 |         16212.00
 James Whitfield |               2 |          5424.00
(4 rows)

=== Q12 (b). Denton ISD houses with at least 4 bedrooms and no pool ===
 property_id |    address    |  city  | bedrooms | school_district | has_pool 
-------------+---------------+--------+----------+-----------------+----------
           2 | 456 Maple Ave | Denton |        4 | Denton ISD      | f
          15 | 1822 Creek Rd | Denton |        4 | Denton ISD      | f
(2 rows)

=== Q13 (c). Agents ranked by sales value in 2025 ===
 rank |    agent    | sales_closed | total_sales 
------+-------------+--------------+-------------
    1 | Emily Ross  |            1 |   548000.00
    2 | Marcus Bell |            1 |   478000.00
(2 rows)

=== Q14 (d). Average selling price and days on market per agent (sales) ===
      name       | sales_closed | avg_selling_price | avg_days_on_market 
-----------------+--------------+-------------------+--------------------
 Emily Ross      |            3 |         387666.67 |               67.3
 James Whitfield |            0 |                   |                   
 Marcus Bell     |            1 |         478000.00 |               69.0
 Sofia Alvarez   |            2 |         506000.00 |               74.0
(4 rows)

=== Q15 (e). Photo of the most expensive house on the market ===
   address    |  city  | asking_price |        photo_url        
--------------+--------+--------------+-------------------------
 77 Sunset Dr | Frisco |    625000.00 | photos/77_sunset_dr.jpg
(1 row)

=== Q16 (f). Record a sale: client 8 buys listing 16 with buyer agent 2 (rolled back) ===
 new_transaction_id 
--------------------
                 11
(1 row)

 listing_id | listing_status |  end_date  
------------+----------------+------------
         16 | Closed         | 2026-12-10
(1 row)

    owner    | start_date |  end_date  
-------------+------------+------------
 Susan Patel | 2023-03-18 | 2026-12-10
 Noah Reed   | 2026-12-11 | current
(2 rows)

=== Q17 (g). Add a new agent (rolled back) ===
 agent_id |    name    | license_number | hire_date  
----------+------------+----------------+------------
        5 | Test Agent | TX-999999      | 2026-12-11
(1 row)
```

## Constraint tests

Output of `tests.sql` (see also `output/tests_output.txt`). PASS means the database rejected the bad row, or accepted a valid one.

```text
PASS  duplicate agent license_number  -> duplicate key value violates unique constraint "agent_license_number_key"
PASS  duplicate client email  -> duplicate key value violates unique constraint "client_email_key"
PASS  duplicate property address + unit  -> duplicate key value violates unique constraint "property_address_unit_number_city_state_zip_code_key"
PASS  NULL agent name  -> null value in column "name" of relation "agent" violates not-null constraint
PASS  showing for a missing listing  -> insert or update on table "showing" violates foreign key constraint "showing_listing_id_fkey"
PASS  listing for a missing agent  -> insert or update on table "listing" violates foreign key constraint "listing_agent_id_fkey"
PASS  delete a property that has listings  -> update or delete on table "property" violates foreign key constraint "ownership_property_id_fkey" on table "ownership"
PASS  delete an agent that has listings  -> update or delete on table "agent" violates foreign key constraint "listing_agent_id_fkey" on table "listing"
PASS  invalid property type  -> new row for relation "property" violates check constraint "property_type_check"
PASS  negative bedrooms  -> new row for relation "property" violates check constraint "property_bedrooms_check"
PASS  negative client budget  -> new row for relation "client" violates check constraint "client_budget_check"
PASS  asking_price of zero  -> new row for relation "listing" violates check constraint "listing_asking_price_check"
PASS  invalid listing_status  -> new row for relation "listing" violates check constraint "listing_listing_status_check"
PASS  commission_rate above 15%  -> new row for relation "transaction_record" violates check constraint "transaction_record_commission_rate_check"
PASS  ownership end_date before start_date  -> new row for relation "ownership" violates check constraint "ownership_check"
PASS  listing end_date before list_date  -> new row for relation "listing" violates check constraint "listing_check"
PASS  lease_end before lease_start  -> new row for relation "transaction_record" violates check constraint "transaction_record_check"
PASS  second Active listing on the same property  -> duplicate key value violates unique constraint "uq_listing_one_active"
PASS  second current owner on the same property  -> duplicate key value violates unique constraint "uq_ownership_current"
PASS  second transaction on a closed listing  -> duplicate key value violates unique constraint "transaction_record_listing_id_key"
PASS  half-filled lease terms  -> new row for relation "transaction_record" violates check constraint "transaction_record_check1"
PASS  lease terms on a Sale listing (trigger)  -> Lease terms are only allowed for Rent listings (listing 10)
PASS  Rent listing closed without lease terms (trigger)  -> A Rent listing needs lease terms (listing 12)
PASS  second owner row for the same client  -> duplicate key value violates unique constraint "owner_client_id_key"
PASS  owner linked to a missing client  -> insert or update on table "owner" violates foreign key constraint "owner_client_id_fkey"
PASS  transaction with a missing buyer agent  -> insert or update on table "transaction_record" violates foreign key constraint "transaction_record_buyer_agent_id_fkey"
PASS  has_pool set to NULL  -> null value in column "has_pool" of relation "property" violates not-null constraint
PASS  record_sale on a Rent listing  -> Listing 12 is not an Active Sale listing
PASS  record_sale on a listing that is already Closed  -> Listing 1 is not an Active Sale listing
PASS  valid sale transaction is accepted
PASS  record_sale() closes the listing and makes the buyer the current owner
```

Result: 31 of 31 tests passed (29 rejected bad rows and 2 valid cases accepted). `schema.sql` and `data.sql` also load
twice in a row on an empty or existing database without errors.

## Data consistency checks

`checks.sql` checks rules that constraints do not enforce: every `Closed` listing has a transaction and every transaction
belongs to a closed listing (C1, C2), the transaction date equals the listing end date (C3), a closed sale ends the old
ownership on the sale date (C4), ownership periods do not overlap (C5), showings fall inside the listing period (C6),
every active listing has a current owner (C7), a lease total equals monthly rent times the months (C8), the next owner after
a closed sale is the buyer (C9), and an owner linked to a client has the same name and email as the client (C10).
All 10 checks return 0 rows (see `output/checks_output.txt`).

## Screenshots

The images in `screenshots/` were rendered from the real `psql` output saved in `output/` (they are not literal
captures of a terminal window).

| Step | Image |
|---|---|
| Load `schema.sql` + `data.sql`, table row counts | `screenshots/01_load_schema_and_data.png` |
| Queries Q1-Q3 | `screenshots/02_queries_Q1-Q3.png` |
| Queries Q4-Q5 | `screenshots/03_queries_Q4-Q5.png` |
| Queries Q6-Q8 | `screenshots/04_queries_Q6-Q8.png` |
| Queries Q9-Q11 | `screenshots/05_queries_Q9-Q11.png` |
| Queries Q12-Q17 | `screenshots/08_queries_Q12-Q17.png` |
| Constraint tests (31 PASS) | `screenshots/06_constraint_tests.png` |
| Consistency checks (all 0 rows) | `screenshots/07_consistency_checks.png` |

![Load](screenshots/01_load_schema_and_data.png)
![Queries Q1-Q3](screenshots/02_queries_Q1-Q3.png)
![Queries Q12-Q17](screenshots/08_queries_Q12-Q17.png)
![Constraint tests](screenshots/06_constraint_tests.png)

## Known limits

- `record_sale()` is the safe path, but nothing forces its use. A direct INSERT into `transaction_record` still works and then
  leaves the listing and ownership unchanged; check C2 detects this and does not prevent it.
- Overlapping ownership periods and showings outside the listing dates are found by checks C5 and C6 but not blocked.
- The trigger checks transactions only. Changing the type of a listing after it has closed is not blocked.
- The sample data is small (six sales over eight years), so year-based queries return few rows. Performance has not been measured.
- The partial unique indexes and the PL/pgSQL trigger and function are PostgreSQL-specific; MySQL would need triggers or generated columns.
