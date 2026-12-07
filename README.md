# Real Estate Management Database — DSCI 4710, Group 17

Members: Hayley Vu (Design and Schema), Toan Nguyen (Implementation and Data), An Nguyen (Queries, Testing, Documentation)

A relational database for a real estate agency: properties and their ownership history, agents, clients, listings,
showings, and completed sale/lease transactions. DBMS: PostgreSQL (tested on 14).

## Files

| File | Purpose |
|---|---|
| `Database Systems Group 17 Project Proposal.docx` | Proposal: scope, entities, timeline, responsibilities |
| `Group_17_Project_ER_Diagram_and_Schema (1).docx` | ERD, relational schema (3NF), integrity constraints |
| `schema.sql` | CREATE TABLE statements, constraints, indexes, view, trigger |
| `data.sql` | Sample data (9 owners, 4 agents, 10 clients, 14 properties, 18 ownerships, 16 listings, 26 showings, 7 transactions) |
| `queries.sql` | 11 SELECT / JOIN / aggregate queries |
| `tests.sql` | 24 constraint tests (each bad row must be rejected) |
| `checks.sql` | 8 data-consistency checks (each must return 0 rows) |
| `output/` | Saved results of `queries.sql`, `tests.sql`, `checks.sql` and the load step |
| `Group17_Real_Estate_Presentation.pptx` | 10-slide presentation with speaker notes and timing plan |
| `screenshots/` | Terminal-style images of the load, query, test and check results |

## How to run

```bash
createdb realestate
psql -d realestate -f schema.sql -f data.sql   # build and fill (safe to re-run)
psql -d realestate -f queries.sql              # business queries
psql -d realestate -f tests.sql                # constraint tests (rolls everything back)
psql -d realestate -f checks.sql               # data-consistency checks (all should return 0 rows)
```

## Design summary

Eight tables: `owner`, `agent`, `client`, `property`, `ownership`, `listing`, `showing`, `transaction_record`.

- **Ownership history.** `ownership` links owners to properties over time; the current owner is the row with `end_date IS NULL`
  (partial unique index → one current owner per property).
- **Listing vs. property.** A property can be listed many times (relisted after expiring). Price and status live on `listing`
  (`asking_price`, `listing_status`), not on `property`. A partial unique index allows only one `Active` listing per property.
- **Transactions.** `transaction_record` has `UNIQUE(listing_id)`: a listing closes at most once. Lease terms
  (`lease_start`, `lease_end`, `monthly_rent`) are all filled for rentals and all empty for sales (CHECK).
  A trigger (`trg_transaction_type`) enforces that leases belong to `Rent` listings and sales to `Sale` listings,
  which a CHECK cannot do because it spans two tables.
- **Commission.** Stored as `commission_rate` (0–15%); the amount is derived in the view `v_transaction_commission`.
- **Normalization.** Every table has a surrogate primary key and no repeated groups or transitive dependencies (3NF).
  `transaction` is a reserved word, so the table is `transaction_record`.

Data conventions: for a rental, `final_price` is the total rent over the lease (monthly rent × 12) and the commission rate is 8%.
`client.budget` is the maximum price for buyers and the maximum monthly rent for renters.

Changes from the proposal's draft entities: `list_price` moved from Property to Listing (`asking_price`); Property `status`
became `listing_status`; Ownership was added; Property gained `unit_number`, `state`, `zip_code`.

## Query results

Output of `queries.sql` (see also `output/queries_output.txt`). Q3 counts sales only, Q11 counts sales and leases,
so an agent's commission differs between the two.

```text
=== Q1. Available properties in Denton within client 8 (Noah Reed) budget ===
 property_id |   address    |  city  | type  | bedrooms | asking_price 
-------------+--------------+--------+-------+----------+--------------
          11 | 310 Birch Rd | Denton | Land  |          |     95000.00
          14 | 640 Ridge Rd | Denton | House |        3 |    335000.00
           1 | 123 Oak St   | Denton | House |        3 |    399000.00
(3 rows)

=== Q2. Active listings handled by agent 2 (Marcus Bell) ===
    agent    | listing_id |   address    |  city  | listing_type | asking_price | list_date  
-------------+------------+--------------+--------+--------------+--------------+------------
 Marcus Bell |         10 | 123 Oak St   | Denton | Sale         |    399000.00 | 2024-06-01
 Marcus Bell |         15 | 310 Birch Rd | Denton | Sale         |     95000.00 | 2025-08-01
(2 rows)

=== Q3. Total sales and commission earned per agent (sales only) ===
      agent      | sales_closed | total_sales | total_commission 
-----------------+--------------+-------------+------------------
 Sofia Alvarez   |            1 |   705000.00 |         17625.00
 Emily Ross      |            2 |   615000.00 |         18450.00
 Marcus Bell     |            1 |   478000.00 |         14340.00
 James Whitfield |            0 |             |                 
(4 rows)

=== Q4. Properties with the most showings that have not sold (still actively listed) ===
 property_id |    address    |  city  | listing_type | asking_price | showings 
-------------+---------------+--------+--------------+--------------+----------
           1 | 123 Oak St    | Denton | Sale         |    399000.00 |        4
           6 | 2020 Cedar Ln | Plano  | Sale         |    389000.00 |        2
          10 | 77 Sunset Dr  | Frisco | Sale         |    625000.00 |        2
           4 | 12 Main St    | Dallas | Sale         |    265000.00 |        1
           5 | 12 Main St    | Dallas | Rent         |      1400.00 |        1
(5 rows)

=== Q5. Complete history of client 2 (Daniel Foster): showings and transactions ===
    event    | event_date |    address    | listing_type |              detail               
-------------+------------+---------------+--------------+-----------------------------------
 Showing     | 2021-04-18 | 123 Oak St    | Sale         | Good layout, needs minor updates.
 Transaction | 2021-06-30 | 123 Oak St    | Sale         | Final price 290000.00
 Showing     | 2025-02-08 | 456 Maple Ave | Sale         | Price is a bit high.
 Showing     | 2025-11-05 | 123 Oak St    | Sale         | Still thinking it over.
(4 rows)

=== Q6. Current owner of every property ===
 property_id |      address      | unit_number |  city  |    current_owner     | owner_since 
-------------+-------------------+-------------+--------+----------------------+-------------
           1 | 123 Oak St        |             | Denton | Robert Hayes         | 2021-07-01
           2 | 456 Maple Ave     |             | Denton | Karen Wu             | 2025-03-21
           3 | 789 Elm Dr        |             | Dallas | Linda Carter         | 2019-09-02
           4 | 12 Main St        | 4B          | Dallas | Sunrise Holdings LLC | 2020-03-01
           5 | 12 Main St        | 7A          | Dallas | Sunrise Holdings LLC | 2020-03-01
           6 | 2020 Cedar Ln     |             | Plano  | Greenway Properties  | 2017-08-20
           7 | 88 Pine Ct        |             | Plano  | David Kim            | 2022-04-16
           8 | 500 Lakeview Blvd | 210         | Frisco | Greenway Properties  | 2019-11-01
           9 | 500 Lakeview Blvd | 305         | Frisco | Greenway Properties  | 2019-11-01
          10 | 77 Sunset Dr      |             | Frisco | Robert Hayes         | 2016-07-12
          11 | 310 Birch Rd      |             | Denton | Michael Torres       | 2010-02-01
          12 | 901 Willow Way    |             | Dallas | Patricia Moreno      | 2021-01-10
          13 | 15 Park Pl        |             | Plano  | David Kim            | 2020-10-05
          14 | 640 Ridge Rd      |             | Denton | Susan Patel          | 2023-03-18
(14 rows)

=== Q7. Ownership history of 123 Oak St (property 1) ===
     name     | start_date |  end_date  
--------------+------------+------------
 Linda Carter | 2015-03-01 | 2021-06-30
 Robert Hayes | 2021-07-01 | current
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
 listing_id |    address    | listing_type | days_on_market | asking_price | final_price | pct_vs_asking 
------------+---------------+--------------+----------------+--------------+-------------+---------------
          1 | 789 Elm Dr    | Sale         |             62 |    330000.00 |   325000.00 |          -1.5
          4 | 456 Maple Ave | Sale         |             69 |    485000.00 |   478000.00 |          -1.4
          3 | 88 Pine Ct    | Sale         |             73 |    720000.00 |   705000.00 |          -2.1
          2 | 123 Oak St    | Sale         |             90 |    295000.00 |   290000.00 |          -1.7
(4 rows)

=== Q10. Clients who have viewed properties but never bought or rented ===
 client_id |     name      | showings 
-----------+---------------+----------
         8 | Noah Reed     |        6
         9 | Isabella Diaz |        5
        10 | Jack Murphy   |        4
(3 rows)

=== Q11. Agents with their active listing count and total commission (all deal types) ===
      name       | active_listings | total_commission 
-----------------+-----------------+------------------
 Emily Ross      |               1 |         18450.00
 Sofia Alvarez   |               2 |         17625.00
 Marcus Bell     |               2 |         16212.00
 James Whitfield |               2 |          3456.00
(4 rows)

```

## Constraint tests

Output of `tests.sql` (see also `output/tests_output.txt`). PASS means the database rejected the bad row.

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
PASS  valid sale transaction is accepted
```

Result: 24 of 24 checks passed (23 rejected bad rows, plus one valid row accepted). `schema.sql` and `data.sql` also load
twice in a row on an empty or existing database without errors.

## Data consistency checks

`checks.sql` checks rules that constraints do not enforce, such as: every `Closed` listing has a transaction, the
transaction date equals the listing end date, a closed sale changes the owner on that date, ownership periods do not
overlap, showings fall inside the listing period, and a rental's `final_price` equals monthly rent times lease months.
All 8 checks return 0 rows (see `output/checks_output.txt`).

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
| Constraint tests (24 PASS) | `screenshots/06_constraint_tests.png` |
| Consistency checks (all 0 rows) | `screenshots/07_consistency_checks.png` |

![Load](screenshots/01_load_schema_and_data.png)
![Queries Q1-Q3](screenshots/02_queries_Q1-Q3.png)
![Constraint tests](screenshots/06_constraint_tests.png)

## Known limits

- The lease/Rent rule is enforced by a PL/pgSQL trigger, which is PostgreSQL-specific. The two partial unique indexes are also
  PostgreSQL-specific; MySQL would need triggers or generated columns.
- Closing a transaction does not automatically update `listing_status` or `ownership`; the sample data sets them by hand.
