-- Milestone 12 Batch 8: use the trusted organization timezone for quote dates.

create or replace function private.organization_local_date_at(
  p_organization_id uuid,
  p_instant timestamptz
)
returns date
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_timezone text;
begin
  select settings.timezone into strict v_timezone
  from public.business_settings as settings
  where settings.organization_id = p_organization_id
  for share;
  return (p_instant at time zone v_timezone)::date;
exception
  when no_data_found then
    raise exception 'Organization timezone is not configured' using errcode = '23514';
  when invalid_parameter_value then
    raise exception 'Organization timezone is invalid' using errcode = '22023';
end;
$$;

revoke all on function private.organization_local_date_at(uuid,timestamptz) from public, anon, authenticated;

create or replace function public.create_quote(
  p_organization_id uuid,
  p_customer_id uuid,
  p_enquiry_id uuid,
  p_expiry_date date,
  p_notes text,
  p_terms text,
  p_items jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid;
  v_quote_id uuid;
  v_settings public.business_settings%rowtype;
  v_today date;
begin
  if not private.has_org_role(p_organization_id, array['owner', 'admin']) then
    raise exception 'Operational role required' using errcode = '42501';
  end if;
  if not exists (select 1 from public.customers where id = p_customer_id and organization_id = p_organization_id and status = 'active') then
    raise exception 'Active customer not found' using errcode = 'P0002';
  end if;
  if p_enquiry_id is not null and not exists (
    select 1 from public.enquiries where id = p_enquiry_id and organization_id = p_organization_id
      and customer_id = p_customer_id and status <> 'closed'
  ) then
    raise exception 'Valid enquiry not found for customer' using errcode = 'P0002';
  end if;

  select * into strict v_settings from public.business_settings
  where organization_id = p_organization_id for share;
  v_today := private.organization_local_date_at(p_organization_id, now());
  if p_expiry_date < v_today or char_length(coalesce(p_notes, '')) > 5000 or char_length(coalesce(p_terms, '')) > 5000 then
    raise exception 'Invalid quote details' using errcode = '22023';
  end if;

  v_actor := private.require_current_membership(p_organization_id);
  insert into public.quotes (organization_id, customer_id, enquiry_id, issue_date, expiry_date, currency, notes, terms)
  values (p_organization_id, p_customer_id, p_enquiry_id, v_today, p_expiry_date, v_settings.currency,
    nullif(btrim(p_notes), ''), nullif(btrim(p_terms), '')) returning id into v_quote_id;
  perform private.insert_quote_items(p_organization_id, v_quote_id, p_items,
    case when v_settings.gst_registered then v_settings.default_gst_rate else 0 end);
  perform private.log_activity(p_organization_id, v_actor, 'member', 'quote', v_quote_id,
    'quote.created', 'Quote draft created', jsonb_build_object('item_count', jsonb_array_length(p_items)));
  return v_quote_id;
end;
$$;

create or replace function public.update_draft_quote(
  p_quote_id uuid,
  p_customer_id uuid,
  p_enquiry_id uuid,
  p_expiry_date date,
  p_notes text,
  p_terms text,
  p_items jsonb,
  p_expected_updated_at timestamptz
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_quote public.quotes%rowtype;
  v_actor uuid;
  v_tax_rate numeric(7,4);
  v_today date;
begin
  select * into v_quote from public.quotes where id = p_quote_id for update;
  if not found then raise exception 'Quote not found' using errcode = 'P0002'; end if;
  if not private.has_org_role(v_quote.organization_id, array['owner', 'admin']) then raise exception 'Operational role required' using errcode = '42501'; end if;
  if v_quote.status <> 'draft' then raise exception 'Only draft quotes may be updated' using errcode = '55000'; end if;
  if v_quote.updated_at is distinct from p_expected_updated_at then raise exception 'Quote was updated by another user' using errcode = '40001'; end if;
  if not exists (select 1 from public.customers where id = p_customer_id and organization_id = v_quote.organization_id and status = 'active') then raise exception 'Active customer not found' using errcode = 'P0002'; end if;
  if p_enquiry_id is not null and not exists (
    select 1 from public.enquiries where id = p_enquiry_id and organization_id = v_quote.organization_id
      and customer_id = p_customer_id and status <> 'closed'
  ) then raise exception 'Valid enquiry not found for customer' using errcode = 'P0002'; end if;

  v_today := private.organization_local_date_at(v_quote.organization_id, now());
  if p_expiry_date < greatest(v_quote.issue_date, v_today)
    or char_length(coalesce(p_notes, '')) > 5000
    or char_length(coalesce(p_terms, '')) > 5000 then
    raise exception 'Invalid quote details' using errcode = '22023';
  end if;

  select case when gst_registered then default_gst_rate else 0 end into strict v_tax_rate
  from public.business_settings where organization_id = v_quote.organization_id for share;
  v_actor := private.require_current_membership(v_quote.organization_id);
  update public.quotes set customer_id = p_customer_id, enquiry_id = p_enquiry_id, expiry_date = p_expiry_date,
    notes = nullif(btrim(p_notes), ''), terms = nullif(btrim(p_terms), '') where id = p_quote_id;
  delete from public.quote_items where quote_id = p_quote_id;
  perform private.insert_quote_items(v_quote.organization_id, p_quote_id, p_items, v_tax_rate);
  perform private.log_activity(v_quote.organization_id, v_actor, 'member', 'quote', p_quote_id,
    'quote.updated', 'Quote draft updated', jsonb_build_object('item_count', jsonb_array_length(p_items)));
end;
$$;

create or replace function public.issue_quote(p_quote_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_quote public.quotes%rowtype;
  v_customer public.customers%rowtype;
  v_settings public.business_settings%rowtype;
  v_actor uuid;
  v_tax_rate numeric(7,4);
  v_expected_tax_rate numeric(7,4);
  v_today date;
begin
  select * into v_quote from public.quotes where id = p_quote_id for update;
  if not found then raise exception 'Quote not found' using errcode = 'P0002'; end if;
  if not private.has_org_role(v_quote.organization_id, array['owner', 'admin']) then raise exception 'Operational role required' using errcode = '42501'; end if;
  if v_quote.status <> 'draft' then raise exception 'Only a draft quote may be issued' using errcode = '55000'; end if;
  if not exists (select 1 from public.quote_items where quote_id = p_quote_id) then raise exception 'Quote requires at least one item' using errcode = '23514'; end if;
  select * into strict v_customer from public.customers
    where organization_id = v_quote.organization_id and id = v_quote.customer_id;
  select * into strict v_settings from public.business_settings
    where organization_id = v_quote.organization_id for share;
  v_today := private.organization_local_date_at(v_quote.organization_id, now());
  if v_quote.expiry_date < v_today then
    raise exception 'Expired quote cannot be issued' using errcode = '23514';
  end if;
  perform private.require_financial_readiness(v_quote.organization_id);
  v_expected_tax_rate := case when v_settings.gst_registered then 15.0000 else 0 end;
  if exists (select 1 from public.quote_items where quote_id = p_quote_id and tax_rate <> v_expected_tax_rate) then
    raise exception 'GST settings changed. Review and save this draft before issuing it' using errcode = '23514';
  end if;
  select max(item.tax_rate) into strict v_tax_rate from public.quote_items as item where item.quote_id = p_quote_id;

  v_actor := private.require_current_membership(v_quote.organization_id);
  update public.quotes set status = 'sent',
    customer_name_snapshot = btrim(v_customer.first_name || ' ' || v_customer.last_name),
    customer_email_snapshot = v_customer.email, customer_phone_snapshot = v_customer.phone,
    billing_address_line_1_snapshot = v_customer.address_line_1, billing_address_line_2_snapshot = v_customer.address_line_2,
    billing_suburb_snapshot = v_customer.suburb, billing_city_snapshot = v_customer.city, billing_postcode_snapshot = v_customer.postcode,
    business_name_snapshot = v_settings.business_display_name, business_email_snapshot = v_settings.email,
    business_phone_snapshot = v_settings.phone, business_address_line_1_snapshot = v_settings.address_line_1,
    business_address_line_2_snapshot = v_settings.address_line_2, business_suburb_snapshot = v_settings.suburb,
    business_city_snapshot = v_settings.city, business_postcode_snapshot = v_settings.postcode,
    business_gst_number_snapshot = v_settings.gst_number, business_gst_registered_snapshot = v_settings.gst_registered,
    tax_rate_snapshot = v_tax_rate
  where id = p_quote_id;

  if v_quote.enquiry_id is not null then
    update public.enquiries set status = 'quoted' where id = v_quote.enquiry_id and status in ('new', 'reviewing');
    if found then perform private.log_activity(v_quote.organization_id, v_actor, 'member', 'enquiry', v_quote.enquiry_id,
      'enquiry.status_changed', 'Status changed to Quoted when quote was issued', jsonb_build_object('quote_id', p_quote_id)); end if;
  end if;
  perform private.log_activity(v_quote.organization_id, v_actor, 'member', 'quote', p_quote_id,
    'quote.issued', 'Quote issued', jsonb_build_object('total_cents', v_quote.total_cents));
end;
$$;

revoke all on function public.create_quote(uuid,uuid,uuid,date,text,text,jsonb) from public, anon;
revoke all on function public.update_draft_quote(uuid,uuid,uuid,date,text,text,jsonb,timestamptz) from public, anon;
revoke all on function public.issue_quote(uuid) from public, anon;
grant execute on function public.create_quote(uuid,uuid,uuid,date,text,text,jsonb) to authenticated;
grant execute on function public.update_draft_quote(uuid,uuid,uuid,date,text,text,jsonb,timestamptz) to authenticated;
grant execute on function public.issue_quote(uuid) to authenticated;

comment on function private.organization_local_date_at(uuid,timestamptz) is
  'Returns an instant as a calendar date using the organization timezone from trusted business settings.';
