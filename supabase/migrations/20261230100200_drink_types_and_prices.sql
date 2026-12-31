-- Partner portal v1 (3/8): benchmark drink prices, dated so they can be tracked.
-- Shared with the mobile app's planned check-ins (source = 'user').

BEGIN;

CREATE TABLE IF NOT EXISTS public.drink_types (
  id text PRIMARY KEY CHECK (id ~ '^[a-z][a-z0-9_]*$'),
  name text NOT NULL UNIQUE,
  sort_order integer NOT NULL DEFAULT 0,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
INSERT INTO public.drink_types (id, name, sort_order) VALUES
  ('espresso', 'Espresso', 10),
  ('americano', 'Americano', 20),
  ('cappuccino', 'Cappuccino', 30),
  ('latte', 'Latte', 40),
  ('iced_latte', 'Iced latte', 50)
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.cafe_drink_prices (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  cafe_id bigint NOT NULL REFERENCES public."Cafe" (id) ON UPDATE CASCADE ON DELETE CASCADE,
  drink_type_id text NOT NULL REFERENCES public.drink_types (id) ON UPDATE CASCADE,
  price_ngn integer NOT NULL CHECK (price_ngn BETWEEN 1 AND 1000000),
  source text NOT NULL CHECK (source IN ('partner', 'user')),
  observed_at timestamptz NOT NULL DEFAULT now(),
  superseded_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
COMMENT ON COLUMN public.cafe_drink_prices.superseded_at IS
  'Set when a partner changes or removes the price. Current listed prices: source = partner and superseded_at is null.';
CREATE UNIQUE INDEX IF NOT EXISTS cafe_drink_prices_current_idx
  ON public.cafe_drink_prices (cafe_id, drink_type_id) WHERE source = 'partner' AND superseded_at IS NULL;
CREATE INDEX IF NOT EXISTS cafe_drink_prices_history_idx
  ON public.cafe_drink_prices (cafe_id, drink_type_id, observed_at DESC);

ALTER TABLE public.drink_types ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cafe_drink_prices ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.drink_types, public.cafe_drink_prices FROM anon, authenticated;

CREATE OR REPLACE TRIGGER set_drink_types_updated_at BEFORE UPDATE ON public.drink_types
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

COMMIT;
