DROP FUNCTION public.adjust_inventory(UUID, public.inventory_movement_type, NUMERIC, TEXT, TEXT);

CREATE INDEX catalog_items_supplier_id_idx ON public.catalog_items (supplier_id);
CREATE INDEX inventory_transactions_item_id_idx ON public.inventory_transactions (item_id);

CREATE OR REPLACE FUNCTION public.adjust_inventory(
  _actor_user_id UUID,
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
  IF _actor_user_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.user_roles ur
    WHERE ur.user_id = _actor_user_id AND ur.role = 'admin'::public.app_role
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
  VALUES (_item_id, _movement_type, _quantity_change, NULLIF(btrim(_reference_number), ''), NULLIF(btrim(_notes), ''), _actor_user_id)
  RETURNING id INTO transaction_id;

  RETURN transaction_id;
END;
$$;
REVOKE ALL ON FUNCTION public.adjust_inventory(UUID, UUID, public.inventory_movement_type, NUMERIC, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.adjust_inventory(UUID, UUID, public.inventory_movement_type, NUMERIC, TEXT, TEXT) TO service_role;