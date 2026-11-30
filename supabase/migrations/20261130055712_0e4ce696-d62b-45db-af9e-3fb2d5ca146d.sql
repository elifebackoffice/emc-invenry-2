CREATE OR REPLACE FUNCTION public.is_project_super_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM auth.users AS u
    WHERE u.id = auth.uid()
      AND lower(btrim(coalesce(u.email, ''))) = 'evamarketingsolutions@gmail.com'
      AND u.email_confirmed_at IS NOT NULL
  );
$function$;

CREATE TABLE public.admin_permissions (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  permission_key text NOT NULL,
  granted_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, permission_key)
);
GRANT SELECT ON public.admin_permissions TO authenticated;
GRANT ALL ON public.admin_permissions TO service_role;
ALTER TABLE public.admin_permissions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can read their own admin permissions" ON public.admin_permissions
  FOR SELECT TO authenticated
  USING (auth.uid() = user_id OR public.is_project_super_admin());

CREATE OR REPLACE FUNCTION public.validate_admin_permission_key()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  IF NEW.permission_key NOT IN ('suppliers.manage', 'catalog.manage', 'inventory.read', 'inventory.manage') THEN
    RAISE EXCEPTION 'Unsupported administrator permission';
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.validate_admin_permission_key() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER validate_admin_permission_key_before_write
  BEFORE INSERT OR UPDATE OF permission_key ON public.admin_permissions
  FOR EACH ROW EXECUTE FUNCTION public.validate_admin_permission_key();
CREATE TRIGGER set_admin_permissions_updated_at
  BEFORE UPDATE ON public.admin_permissions
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE OR REPLACE FUNCTION public.user_has_admin_permission(_user_id uuid, _permission_key text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM auth.users AS u
    WHERE u.id = _user_id
      AND lower(btrim(coalesce(u.email, ''))) = 'evamarketingsolutions@gmail.com'
      AND u.email_confirmed_at IS NOT NULL
  ) OR EXISTS (
    SELECT 1
    FROM public.user_roles AS ur
    JOIN public.admin_permissions AS ap ON ap.user_id = ur.user_id
    WHERE ur.user_id = _user_id
      AND ur.role = 'admin'::public.app_role
      AND ap.permission_key = _permission_key
  );
$function$;
REVOKE ALL ON FUNCTION public.user_has_admin_permission(uuid, text) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.has_admin_permission(_permission_key text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT public.user_has_admin_permission(auth.uid(), _permission_key);
$function$;
REVOKE ALL ON FUNCTION public.has_admin_permission(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_admin_permission(text) TO authenticated;
REVOKE ALL ON FUNCTION public.is_project_super_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_project_super_admin() TO authenticated;

CREATE OR REPLACE FUNCTION public.set_admin_access(_user_id uuid, _permission_keys text[], _grant_admin boolean)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  is_protected_super_admin boolean;
BEGIN
  IF NOT public.is_project_super_admin() THEN
    RAISE EXCEPTION 'Only the Super Admin can manage administrator access';
  END IF;

  IF _user_id IS NULL THEN
    RAISE EXCEPTION 'A user is required';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM auth.users AS u
    WHERE u.id = _user_id
      AND lower(btrim(coalesce(u.email, ''))) = 'evamarketingsolutions@gmail.com'
      AND u.email_confirmed_at IS NOT NULL
  ) INTO is_protected_super_admin;

  IF is_protected_super_admin AND NOT _grant_admin THEN
    RAISE EXCEPTION 'The designated Super Admin cannot be removed';
  END IF;

  IF _grant_admin THEN
    INSERT INTO public.user_roles (user_id, role)
    VALUES (_user_id, 'admin'::public.app_role)
    ON CONFLICT (user_id, role) DO NOTHING;

    DELETE FROM public.admin_permissions WHERE user_id = _user_id;
    INSERT INTO public.admin_permissions (user_id, permission_key, granted_by)
    SELECT _user_id, requested.permission_key, auth.uid()
    FROM (SELECT DISTINCT unnest(coalesce(_permission_keys, ARRAY[]::text[])) AS permission_key) AS requested;
  ELSE
    DELETE FROM public.admin_permissions WHERE user_id = _user_id;
    DELETE FROM public.user_roles WHERE user_id = _user_id AND role = 'admin'::public.app_role;
  END IF;

  RETURN true;
END;
$function$;
REVOKE ALL ON FUNCTION public.set_admin_access(uuid, text[], boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_admin_access(uuid, text[], boolean) TO authenticated;

INSERT INTO public.user_roles (user_id, role)
SELECT u.id, 'admin'::public.app_role
FROM auth.users AS u
WHERE lower(btrim(coalesce(u.email, ''))) = 'evamarketingsolutions@gmail.com'
  AND u.email_confirmed_at IS NOT NULL
ON CONFLICT (user_id, role) DO NOTHING;

INSERT INTO public.admin_permissions (user_id, permission_key)
SELECT ur.user_id, permission.permission_key
FROM public.user_roles AS ur
CROSS JOIN (VALUES ('suppliers.manage'), ('catalog.manage'), ('inventory.read'), ('inventory.manage')) AS permission(permission_key)
WHERE ur.role = 'admin'::public.app_role
  AND NOT EXISTS (
    SELECT 1 FROM auth.users AS u
    WHERE u.id = ur.user_id
      AND lower(btrim(coalesce(u.email, ''))) = 'evamarketingsolutions@gmail.com'
  )
ON CONFLICT (user_id, permission_key) DO NOTHING;

CREATE OR REPLACE FUNCTION public.sync_auth_user_profile_and_role()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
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
  END IF;

  RETURN NEW;
END;
$function$;

DROP POLICY IF EXISTS "Admins can add suppliers" ON public.suppliers;
DROP POLICY IF EXISTS "Admins can edit suppliers" ON public.suppliers;
DROP POLICY IF EXISTS "Admins can add catalog items" ON public.catalog_items;
DROP POLICY IF EXISTS "Admins can edit catalog items" ON public.catalog_items;
DROP POLICY IF EXISTS "Admins can view inventory history" ON public.inventory_transactions;
DROP POLICY IF EXISTS "Admins can view inventory history" ON public.inventory_transactions;
DROP POLICY IF EXISTS "Signed-in users can browse active suppliers and admins can view all" ON public.suppliers;
DROP POLICY IF EXISTS "Signed-in users can browse active catalog items and admins can view all" ON public.catalog_items;

DO $policies$
DECLARE
  policy_row record;
BEGIN
  FOR policy_row IN
    SELECT schemaname, tablename, policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND (
        (tablename = 'suppliers' AND policyname LIKE 'Signed-in users can browse active suppliers%')
        OR (tablename = 'catalog_items' AND policyname LIKE 'Signed-in users can browse active catalog items%')
      )
  LOOP
    EXECUTE format('DROP POLICY %I ON %I.%I', policy_row.policyname, policy_row.schemaname, policy_row.tablename);
  END LOOP;
END;
$policies$;

CREATE POLICY "Admins can add suppliers" ON public.suppliers
  FOR INSERT TO authenticated
  WITH CHECK (public.has_admin_permission('suppliers.manage'));
CREATE POLICY "Admins can edit suppliers" ON public.suppliers
  FOR UPDATE TO authenticated
  USING (public.has_admin_permission('suppliers.manage'))
  WITH CHECK (public.has_admin_permission('suppliers.manage'));
CREATE POLICY "Signed-in users can browse active suppliers and permitted admins can view all" ON public.suppliers
  FOR SELECT TO authenticated
  USING (is_active = true OR public.has_admin_permission('suppliers.manage'));

CREATE POLICY "Admins can add catalog items" ON public.catalog_items
  FOR INSERT TO authenticated
  WITH CHECK (public.has_admin_permission('catalog.manage'));
CREATE POLICY "Admins can edit catalog items" ON public.catalog_items
  FOR UPDATE TO authenticated
  USING (public.has_admin_permission('catalog.manage'))
  WITH CHECK (public.has_admin_permission('catalog.manage'));
CREATE POLICY "Signed-in users can browse active catalog items and permitted admins can view all" ON public.catalog_items
  FOR SELECT TO authenticated
  USING (
    (is_active = true AND EXISTS (
      SELECT 1 FROM public.suppliers AS s
      WHERE s.id = catalog_items.supplier_id AND s.is_active = true
    ))
    OR public.has_admin_permission('catalog.manage')
    OR public.has_admin_permission('inventory.read')
  );
CREATE POLICY "Admins can view inventory history" ON public.inventory_transactions
  FOR SELECT TO authenticated
  USING (public.has_admin_permission('inventory.read'));

CREATE OR REPLACE FUNCTION public.adjust_inventory(_actor_user_id uuid, _item_id uuid, _movement_type public.inventory_movement_type, _quantity_change numeric, _reference_number text DEFAULT NULL::text, _notes text DEFAULT NULL::text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  current_quantity NUMERIC(12, 3);
  transaction_id UUID;
BEGIN
  IF _actor_user_id IS NULL OR NOT public.user_has_admin_permission(_actor_user_id, 'inventory.manage') THEN
    RAISE EXCEPTION 'You do not have permission to change stock';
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
  FROM public.catalog_items AS ci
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
  VALUES (_item_id, _movement_type, _quantity_change, NULLIF(btrim(_reference_number), ''), NULLIF(btrim(_notes), ''), _actor_user_id)
  RETURNING id INTO transaction_id;

  RETURN transaction_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.adjust_inventory(uuid, uuid, public.inventory_movement_type, numeric, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.adjust_inventory(uuid, uuid, public.inventory_movement_type, numeric, text, text) TO service_role;