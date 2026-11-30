DROP POLICY IF EXISTS "Users can read their own admin permissions" ON public.admin_permissions;
CREATE POLICY "Users can read their own admin permissions" ON public.admin_permissions
  FOR SELECT TO authenticated
  USING (auth.uid() = user_id);

CREATE OR REPLACE FUNCTION public.is_project_super_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.user_roles AS ur
    JOIN public.admin_permissions AS ap ON ap.user_id = ur.user_id
    WHERE ur.user_id = auth.uid()
      AND ur.role = 'admin'::public.app_role
      AND ap.permission_key = 'admin.manage'
  );
$function$;
REVOKE ALL ON FUNCTION public.is_project_super_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_project_super_admin() TO authenticated;

CREATE OR REPLACE FUNCTION public.has_admin_permission(_permission_key text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.user_roles AS ur
    JOIN public.admin_permissions AS ap ON ap.user_id = ur.user_id
    WHERE ur.user_id = auth.uid()
      AND ur.role = 'admin'::public.app_role
      AND ap.permission_key IN (_permission_key, 'admin.manage')
  );
$function$;
REVOKE ALL ON FUNCTION public.has_admin_permission(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_admin_permission(text) TO authenticated;

CREATE OR REPLACE FUNCTION public.validate_admin_permission_key()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  IF NEW.permission_key NOT IN ('admin.manage', 'suppliers.manage', 'catalog.manage', 'inventory.read', 'inventory.manage') THEN
    RAISE EXCEPTION 'Unsupported administrator permission';
  END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.user_has_admin_permission(uuid, text) FROM PUBLIC, anon, authenticated;

DROP FUNCTION public.set_admin_access(uuid, text[], boolean);
CREATE FUNCTION public.set_admin_access(_user_id uuid, _permission_keys text[], _grant_admin boolean, _granted_by uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  is_protected_super_admin boolean;
BEGIN
  IF _user_id IS NULL THEN
    RAISE EXCEPTION 'A user is required';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM public.admin_permissions AS ap
    WHERE ap.user_id = _user_id AND ap.permission_key = 'admin.manage'
  ) INTO is_protected_super_admin;

  IF is_protected_super_admin AND NOT _grant_admin THEN
    RAISE EXCEPTION 'The designated Super Admin cannot be removed';
  END IF;

  IF _grant_admin THEN
    INSERT INTO public.user_roles (user_id, role)
    VALUES (_user_id, 'admin'::public.app_role)
    ON CONFLICT (user_id, role) DO NOTHING;

    IF is_protected_super_admin THEN
      DELETE FROM public.admin_permissions
      WHERE user_id = _user_id AND permission_key <> 'admin.manage';
    ELSE
      DELETE FROM public.admin_permissions WHERE user_id = _user_id;
    END IF;

    INSERT INTO public.admin_permissions (user_id, permission_key, granted_by)
    SELECT _user_id, requested.permission_key, _granted_by
    FROM (
      SELECT DISTINCT unnest(coalesce(_permission_keys, ARRAY[]::text[])) AS permission_key
    ) AS requested;
  ELSE
    DELETE FROM public.admin_permissions WHERE user_id = _user_id;
    DELETE FROM public.user_roles WHERE user_id = _user_id AND role = 'admin'::public.app_role;
  END IF;

  RETURN true;
END;
$function$;
REVOKE ALL ON FUNCTION public.set_admin_access(uuid, text[], boolean, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.set_admin_access(uuid, text[], boolean, uuid) TO service_role;

INSERT INTO public.admin_permissions (user_id, permission_key)
SELECT u.id, permission.permission_key
FROM auth.users AS u
JOIN public.user_roles AS ur ON ur.user_id = u.id AND ur.role = 'admin'::public.app_role
CROSS JOIN (VALUES ('admin.manage'), ('suppliers.manage'), ('catalog.manage'), ('inventory.read'), ('inventory.manage')) AS permission(permission_key)
WHERE lower(btrim(coalesce(u.email, ''))) = 'evamarketingsolutions@gmail.com'
  AND u.email_confirmed_at IS NOT NULL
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

    INSERT INTO public.admin_permissions (user_id, permission_key)
    SELECT NEW.id, permission.permission_key
    FROM (VALUES ('admin.manage'), ('suppliers.manage'), ('catalog.manage'), ('inventory.read'), ('inventory.manage')) AS permission(permission_key)
    ON CONFLICT (user_id, permission_key) DO NOTHING;
  END IF;

  RETURN NEW;
END;
$function$;

CREATE INDEX IF NOT EXISTS admin_permissions_granted_by_idx
  ON public.admin_permissions (granted_by);