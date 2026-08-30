-- Sample e-commerce dataset backing the bundled Cube data model.
--
-- Idempotent by construction: one advisory lock serialises concurrent boots,
-- every table is created only when missing, and every INSERT is gated on the
-- marker table, which is written last. Re-running this file is a no-op.

BEGIN;

SELECT pg_advisory_xact_lock(4021990);

CREATE TABLE IF NOT EXISTS public.cube_sample_seed (
  version   integer PRIMARY KEY,
  seeded_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.users (
  id           integer PRIMARY KEY,
  first_name   text NOT NULL,
  last_name    text NOT NULL,
  company      text NOT NULL,
  city         text NOT NULL,
  state        text NOT NULL,
  country      text NOT NULL,
  signed_up_at timestamptz NOT NULL
);

CREATE TABLE IF NOT EXISTS public.products (
  id         integer PRIMARY KEY,
  name       text NOT NULL,
  category   text NOT NULL,
  price      numeric(10,2) NOT NULL,
  created_at timestamptz NOT NULL
);

CREATE TABLE IF NOT EXISTS public.orders (
  id           integer PRIMARY KEY,
  user_id      integer NOT NULL REFERENCES public.users (id),
  status       text NOT NULL,
  created_at   timestamptz NOT NULL,
  completed_at timestamptz
);

CREATE TABLE IF NOT EXISTS public.line_items (
  id         integer PRIMARY KEY,
  order_id   integer NOT NULL REFERENCES public.orders (id),
  product_id integer NOT NULL REFERENCES public.products (id),
  quantity   integer NOT NULL,
  price      numeric(10,2) NOT NULL,
  created_at timestamptz NOT NULL
);

CREATE INDEX IF NOT EXISTS orders_created_at_idx     ON public.orders (created_at);
CREATE INDEX IF NOT EXISTS orders_user_id_idx        ON public.orders (user_id);
CREATE INDEX IF NOT EXISTS line_items_created_at_idx ON public.line_items (created_at);
CREATE INDEX IF NOT EXISTS line_items_order_id_idx   ON public.line_items (order_id);
CREATE INDEX IF NOT EXISTS line_items_product_id_idx ON public.line_items (product_id);

-- 1,200 customers across ten cities.
INSERT INTO public.users (id, first_name, last_name, company, city, state, country, signed_up_at)
SELECT s.g,
       (ARRAY['Ada','Grace','Alan','Katherine','Linus','Barbara','Dennis','Radia',
              'Ken','Margaret','Tim','Anita'])[s.first_pick],
       (ARRAY['Lovelace','Hopper','Turing','Johnson','Torvalds','Liskov','Ritchie',
              'Perlman','Thompson','Hamilton','Ellis','Borg'])[s.last_pick],
       (ARRAY['Northwind','Initech','Umbra Labs','Globex','Soylent','Hooli',
              'Vandelay','Wonka Industries','Stark Supply','Cyberdyne'])[s.company_pick],
       l.city, l.state, l.country,
       now() - (random() * 1000)::int * interval '1 day'
FROM (
  SELECT g,
         1 + floor(random() * 12)::int AS first_pick,
         1 + floor(random() * 12)::int AS last_pick,
         1 + floor(random() * 10)::int AS company_pick,
         1 + floor(random() * 10)::int AS location_pick
  FROM generate_series(1, 1200) AS g
) s
JOIN (VALUES
        (1,  'Austin',        'TX',      'United States'),
        (2,  'San Francisco', 'CA',      'United States'),
        (3,  'New York',      'NY',      'United States'),
        (4,  'Chicago',       'IL',      'United States'),
        (5,  'Toronto',       'ON',      'Canada'),
        (6,  'London',        'England', 'United Kingdom'),
        (7,  'Berlin',        'BE',      'Germany'),
        (8,  'Amsterdam',     'NH',      'Netherlands'),
        (9,  'Bengaluru',     'KA',      'India'),
        (10, 'Sydney',        'NSW',     'Australia')
     ) AS l (i, city, state, country) ON l.i = s.location_pick
WHERE NOT EXISTS (SELECT 1 FROM public.cube_sample_seed WHERE version = 1);

-- 120 products across six categories.
INSERT INTO public.products (id, name, category, price, created_at)
SELECT s.g,
       c.category || ' ' ||
         (ARRAY['Classic','Compact','Deluxe','Everyday','Featherweight','Heritage',
                'Modular','Nomad','Prime','Studio'])[s.adjective_pick] || ' ' || s.g,
       c.category,
       round((5 + random() * 495)::numeric, 2),
       now() - (random() * 900)::int * interval '1 day'
FROM (
  SELECT g,
         1 + floor(random() * 6)::int  AS category_pick,
         1 + floor(random() * 10)::int AS adjective_pick
  FROM generate_series(1, 120) AS g
) s
JOIN (VALUES
        (1, 'Accessories'), (2, 'Apparel'),  (3, 'Electronics'),
        (4, 'Home'),        (5, 'Outdoors'), (6, 'Stationery')
     ) AS c (i, category) ON c.i = s.category_pick
WHERE NOT EXISTS (SELECT 1 FROM public.cube_sample_seed WHERE version = 1);

-- 8,000 orders spread over the last two years, weighted 60/20/20 by status.
INSERT INTO public.orders (id, user_id, status, created_at, completed_at)
SELECT s.g,
       s.user_pick,
       st.status,
       s.created_at,
       CASE WHEN st.status = 'completed'
            THEN s.created_at + s.ship_days * interval '1 day'
       END
FROM (
  SELECT g,
         1 + floor(random() * 1200)::int AS user_pick,
         1 + floor(random() * 10)::int   AS status_pick,
         1 + floor(random() * 9)::int    AS ship_days,
         now()
           - (random() * 730)::int * interval '1 day'
           - (random() * 86400)::int * interval '1 second' AS created_at
  FROM generate_series(1, 8000) AS g
) s
JOIN (VALUES
        (1, 'completed'), (2, 'completed'), (3, 'completed'), (4, 'completed'),
        (5, 'completed'), (6, 'completed'), (7, 'shipped'),   (8, 'shipped'),
        (9, 'processing'), (10, 'processing')
     ) AS st (i, status) ON st.i = s.status_pick
WHERE NOT EXISTS (SELECT 1 FROM public.cube_sample_seed WHERE version = 1);

-- One to four line items per order.
INSERT INTO public.line_items (id, order_id, product_id, quantity, price, created_at)
SELECT row_number() OVER (ORDER BY x.order_id, x.i),
       x.order_id,
       p.id,
       x.quantity,
       p.price,
       x.created_at
FROM (
  SELECT o.id AS order_id,
         o.created_at,
         gs.i,
         1 + floor(random() * 120)::int AS product_pick,
         1 + floor(random() * 3)::int   AS quantity
  FROM public.orders o
  CROSS JOIN generate_series(1, 4) AS gs (i)
  WHERE gs.i <= 1 + (o.id % 4)
) x
JOIN public.products p ON p.id = x.product_pick
WHERE NOT EXISTS (SELECT 1 FROM public.cube_sample_seed WHERE version = 1);

INSERT INTO public.cube_sample_seed (version) VALUES (1) ON CONFLICT DO NOTHING;

COMMIT;
