-- Mujahid Telecom: safe manual order status + automatic wallet refund on failure
-- Run once in Supabase SQL Editor.
create or replace function public.admin_update_pack_order(
  p_order_id uuid,
  p_status text,
  p_note text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.pack_orders%rowtype;
begin
  if not public.is_mujahid_admin() then
    raise exception 'Admin permission required';
  end if;

  if p_status not in ('processing','successful','failed') then
    raise exception 'Invalid order status';
  end if;

  select * into r
  from public.pack_orders
  where id = p_order_id
  for update;

  if not found then
    raise exception 'Order not found';
  end if;

  if r.status in ('successful','failed','refunded') then
    raise exception 'This order has already been completed';
  end if;

  if p_status = 'failed' then
    update public.wallets
      set balance = balance + r.price,
          updated_at = now()
      where user_id = r.user_id;

    insert into public.wallet_transactions(user_id, kind, amount, reference, note)
    values (
      r.user_id,
      'refund',
      r.price,
      'order-refund:' || r.id::text,
      'Refund for failed manual offer order'
    )
    on conflict (reference) do nothing;
  end if;

  update public.pack_orders
  set status = p_status,
      admin_note = nullif(trim(p_note),''),
      updated_at = now()
  where id = r.id;
end;
$$;

revoke all on function public.admin_update_pack_order(uuid,text,text) from public;
grant execute on function public.admin_update_pack_order(uuid,text,text) to authenticated;
