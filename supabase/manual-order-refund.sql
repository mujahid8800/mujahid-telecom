-- Mujahid Telecom: run once in Supabase SQL Editor.
-- Adds admin order controls and safely refunds wallet balance for failed orders.
ALTER TABLE public.pack_orders
  ADD COLUMN IF NOT EXISTS admin_note text;

ALTER TABLE public.pack_orders
  ADD COLUMN IF NOT EXISTS admin_note text;

ALTER TABLE public.pack_orders
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

CREATE OR REPLACE FUNCTION public.admin_update_pack_order(
  p_order_id uuid,
  p_status text,
  p_note text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  r public.pack_orders%rowtype;
BEGIN
  IF NOT public.is_mujahid_admin() THEN
    RAISE EXCEPTION 'Admin permission required';
  END IF;

  IF p_status NOT IN ('processing','successful','failed') THEN
    RAISE EXCEPTION 'Invalid order status';
  END IF;

  SELECT * INTO r
  FROM public.pack_orders
  WHERE id = p_order_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Order not found';
  END IF;

  IF r.status IN ('successful','failed','refunded') THEN
    RAISE EXCEPTION 'This order has already been completed';
  END IF;

  IF p_status = 'failed' THEN
    UPDATE public.wallets
    SET balance = balance + r.price, updated_at = now()
    WHERE user_id = r.user_id;

    INSERT INTO public.wallet_transactions(user_id, kind, amount, reference, note)
    VALUES (
      r.user_id, 'refund', r.price,
      'order-refund:' || r.id::text,
      'Refund for failed manual offer order'
    )
    ON CONFLICT (reference) DO NOTHING;
  END IF;

  UPDATE public.pack_orders
  SET status = p_status,
      admin_note = NULLIF(TRIM(p_note),''),
      updated_at = now()
  WHERE id = r.id;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_update_pack_order(uuid,text,text) FROM public;
GRANT EXECUTE ON FUNCTION public.admin_update_pack_order(uuid,text,text) TO authenticated;
