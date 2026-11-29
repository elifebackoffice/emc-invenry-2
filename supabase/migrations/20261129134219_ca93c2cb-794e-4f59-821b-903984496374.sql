CREATE TYPE public.app_role AS ENUM ('admin', 'user');
CREATE TYPE public.catalog_item_type AS ENUM ('product', 'service');
CREATE TYPE public.inventory_movement_type AS ENUM ('received', 'issued', 'adjustment');
REVOKE ALL ON TYPE public.app_role FROM PUBLIC;
REVOKE ALL ON TYPE public.catalog_item_type FROM PUBLIC;
REVOKE ALL ON TYPE public.inventory_movement_type FROM PUBLIC;
GRANT USAGE ON TYPE public.app_role, public.catalog_item_type, public.inventory_movement_type TO authenticated, service_role;

CREATE TABLE public.profiles (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name TEXT,
  avatar_url TEXT,
  preferences JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT, UPDATE ON public.profiles TO authenticated;
GRANT ALL ON public.profiles TO service_role;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can view their own profile" ON public.profiles FOR SELECT TO authenticated USING (auth.uid() = user_id);
CREATE POLICY "Users can update their own profile" ON public.profiles FOR UPDATE TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE TABLE public.user_roles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  role public.app_role NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, role)
);
GRANT SELECT ON public.user_roles TO authenticated;
GRANT ALL ON public.user_roles TO service_role;
ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can read their own role" ON public.user_roles FOR SELECT TO authenticated USING (auth.uid() = user_id);

CREATE TABLE public.suppliers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  category TEXT,
  contact_name TEXT,
  email TEXT,
  phone TEXT,
  website TEXT,
  address TEXT,
  description TEXT,
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT ON public.suppliers TO anon, authenticated;
GRANT INSERT, UPDATE ON public.suppliers TO authenticated;
GRANT ALL ON public.suppliers TO service_role;
ALTER TABLE public.suppliers ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Anyone can browse active suppliers" ON public.suppliers FOR SELECT TO anon USING (is_active = true);
CREATE POLICY "Signed-in users can browse active suppliers and admins can view all" ON public.suppliers FOR SELECT TO authenticated USING (is_active = true OR EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role = 'admin'));
CREATE POLICY "Admins can add suppliers" ON public.suppliers FOR INSERT TO authenticated WITH CHECK (EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role = 'admin'));
CREATE POLICY "Admins can edit suppliers" ON public.suppliers FOR UPDATE TO authenticated USING (EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role = 'admin')) WITH CHECK (EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role = 'admin'));

CREATE TABLE public.catalog_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  supplier_id UUID NOT NULL REFERENCES public.suppliers(id) ON DELETE RESTRICT,
  item_type public.catalog_item_type NOT NULL DEFAULT 'product',
  name TEXT NOT NULL,
  sku TEXT,
  category TEXT,
  description TEXT,
  unit TEXT NOT NULL DEFAULT 'units',
  quantity_on_hand NUMERIC(12, 3) NOT NULL DEFAULT 0,
  reorder_point NUMERIC(12, 3) NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT ON public.catalog_items TO anon, authenticated;
GRANT INSERT, UPDATE ON public.catalog_items TO authenticated;
GRANT ALL ON public.catalog_items TO service_role;
ALTER TABLE public.catalog_items ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Anyone can browse active catalog items" ON public.catalog_items FOR SELECT TO anon USING (is_active = true AND EXISTS (SELECT 1 FROM public.suppliers s WHERE s.id = supplier_id AND s.is_active = true));
CREATE POLICY "Signed-in users can browse active catalog items and admins can view all" ON public.catalog_items FOR SELECT TO authenticated USING ((is_active = true AND EXISTS (SELECT 1 FROM public.suppliers s WHERE s.id = supplier_id AND s.is_active = true)) OR EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role = 'admin'));
CREATE POLICY "Admins can add catalog items" ON public.catalog_items FOR INSERT TO authenticated WITH CHECK (EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role = 'admin'));
CREATE POLICY "Admins can edit catalog items" ON public.catalog_items FOR UPDATE TO authenticated USING (EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role = 'admin')) WITH CHECK (EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role = 'admin'));

CREATE TABLE public.inventory_transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  item_id UUID NOT NULL REFERENCES public.catalog_items(id) ON DELETE RESTRICT,
  movement_type public.inventory_movement_type NOT NULL,
  quantity_change NUMERIC(12, 3) NOT NULL,
  reference_number TEXT,
  notes TEXT,
  created_by UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT ON public.inventory_transactions TO authenticated;
GRANT ALL ON public.inventory_transactions TO service_role;
ALTER TABLE public.inventory_transactions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Admins can view inventory history" ON public.inventory_transactions FOR SELECT TO authenticated USING (EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role = 'admin'));

CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.set_updated_at() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER profiles_set_updated_at BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER user_roles_set_updated_at BEFORE UPDATE ON public.user_roles FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER suppliers_set_updated_at BEFORE UPDATE ON public.suppliers FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER catalog_items_set_updated_at BEFORE UPDATE ON public.catalog_items FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE OR REPLACE FUNCTION public.sync_auth_user_profile_and_role()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.profiles (user_id, display_name, avatar_url)
  VALUES (
    NEW.id,
    NULLIF(NEW.raw_user_meta_data ->> 'full_name', ''),
    NULLIF(NEW.raw_user_meta_data ->> 'avatar_url', '')
  )
  ON CONFLICT (user_id) DO NOTHING;

  INSERT INTO public.user_roles (user_id, role)
  VALUES (NEW.id, 'user'::public.app_role)
  ON CONFLICT (user_id, role) DO NOTHING;

  IF lower(btrim(coalesce(NEW.email, ''))) = 'evamarketingsolutions@gmail.com'
     AND NEW.email_confirmed_at IS NOT NULL THEN
    INSERT INTO public.user_roles (user_id, role)
    VALUES (NEW.id, 'admin'::public.app_role)
    ON CONFLICT (user_id, role) DO NOTHING;
  ELSE
    DELETE FROM public.user_roles
    WHERE user_id = NEW.id AND role = 'admin'::public.app_role;
  END IF;

  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.sync_auth_user_profile_and_role() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER sync_auth_user_profile_and_role
AFTER INSERT OR UPDATE ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.sync_auth_user_profile_and_role();

INSERT INTO public.profiles (user_id, display_name, avatar_url)
SELECT id, NULLIF(raw_user_meta_data ->> 'full_name', ''), NULLIF(raw_user_meta_data ->> 'avatar_url', '')
FROM auth.users
ON CONFLICT (user_id) DO NOTHING;
INSERT INTO public.user_roles (user_id, role)
SELECT id, 'user'::public.app_role FROM auth.users
ON CONFLICT (user_id, role) DO NOTHING;
INSERT INTO public.user_roles (user_id, role)
SELECT id, 'admin'::public.app_role FROM auth.users
WHERE lower(btrim(coalesce(email, ''))) = 'evamarketingsolutions@gmail.com'
  AND email_confirmed_at IS NOT NULL
ON CONFLICT (user_id, role) DO NOTHING;

CREATE OR REPLACE FUNCTION public.adjust_inventory(
  _item_id UUID,
  _movement_type public.inventory_movement_type,
  _quantity_change NUMERIC,
  _reference_number TEXT DEFAULT NULL,
  _notes TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  current_quantity NUMERIC(12, 3);
  transaction_id UUID;
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.user_roles ur
    WHERE ur.user_id = auth.uid() AND ur.role = 'admin'::public.app_role
  ) THEN
    RAISE EXCEPTION 'Only the super administrator can change stock';
  END IF;

  IF _quantity_change IS NULL OR _quantity_change = 0 THEN
    RAISE EXCEPTION 'A non-zero quantity change is required';
  END IF;
  IF _movement_type = 'received'::public.inventory_movement_type AND _quantity_change <= 0 THEN
    RAISE EXCEPTION 'Received quantity must be positive';
  END IF;
  IF _movement_type = 'issued'::public.inventory_movement_type AND _quantity_change >= 0 THEN
    RAISE EXCEPTION 'Issued quantity must be negative';
  END IF;

  SELECT ci.quantity_on_hand INTO current_quantity
  FROM public.catalog_items ci
  WHERE ci.id = _item_id AND ci.item_type = 'product'::public.catalog_item_type
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Product not found';
  END IF;
  IF current_quantity + _quantity_change < 0 THEN
    RAISE EXCEPTION 'Stock cannot fall below zero';
  END IF;

  UPDATE public.catalog_items
  SET quantity_on_hand = current_quantity + _quantity_change,
      updated_at = now()
  WHERE id = _item_id;

  INSERT INTO public.inventory_transactions (item_id, movement_type, quantity_change, reference_number, notes, created_by)
  VALUES (_item_id, _movement_type, _quantity_change, NULLIF(btrim(_reference_number), ''), NULLIF(btrim(_notes), ''), auth.uid())
  RETURNING id INTO transaction_id;

  RETURN transaction_id;
END;
$$;
REVOKE ALL ON FUNCTION public.adjust_inventory(UUID, public.inventory_movement_type, NUMERIC, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.adjust_inventory(UUID, public.inventory_movement_type, NUMERIC, TEXT, TEXT) TO authenticated;