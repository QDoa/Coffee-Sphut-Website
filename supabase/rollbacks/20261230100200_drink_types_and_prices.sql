-- Undo ..._drink_types_and_prices.sql. DELETES all drink prices.
BEGIN;
DROP TABLE IF EXISTS public.cafe_drink_prices, public.drink_types;
COMMIT;
