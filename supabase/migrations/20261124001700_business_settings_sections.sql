-- Milestone 12 Batch 7 follow-up: independently saveable settings sections.

create or replace function public.get_business_settings_v2(p_organization_id uuid)
returns table (
  organization_id uuid,
  workspace_name text,
  legal_name text,
  trading_name text,
  business_email text,
  business_phone text,
  address_line_1 text,
  address_line_2 text,
  suburb text,
  city text,
  postcode text,
  nzbn text,
  gst_registered boolean,
  gst_number text,
  default_gst_rate numeric,
  currency text,
  timezone text,
  invoice_payment_terms_days integer,
  gst_settings_confirmed_at timestamptz,
  financial_ready boolean,
  updated_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not private.has_org_role(p_organization_id, array['owner','admin']) then
    raise exception 'Business settings access denied' using errcode = '42501';
  end if;

  return query
  select settings.organization_id,
    organization.display_name,
    organization.legal_name,
    settings.business_display_name,
    settings.email,
    settings.phone,
    settings.address_line_1,
    settings.address_line_2,
    settings.suburb,
    settings.city,
    settings.postcode,
    settings.nzbn,
    settings.gst_registered,
    settings.gst_number,
    settings.default_gst_rate,
    settings.currency::text,
    settings.timezone,
    settings.invoice_payment_terms_days,
    settings.gst_settings_confirmed_at,
    private.business_settings_are_ready(settings.organization_id),
    settings.updated_at
  from public.business_settings as settings
  join public.organizations as organization on organization.id = settings.organization_id
  where settings.organization_id = p_organization_id;
end;
$$;

create or replace function public.update_business_information(
  p_organization_id uuid,
  p_expected_updated_at timestamptz,
  p_workspace_name text,
  p_legal_name text,
  p_trading_name text,
  p_business_email text,
  p_business_phone text,
  p_address_line_1 text,
  p_address_line_2 text,
  p_suburb text,
  p_city text,
  p_postcode text,
  p_nzbn text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_settings public.business_settings%rowtype;
  v_actor uuid;
begin
  if not private.has_org_role(p_organization_id, array['owner']) then
    raise exception 'Owner role required' using errcode = '42501';
  end if;
  select * into v_settings from public.business_settings
    where organization_id = p_organization_id for update;
  if not found then raise exception 'Business settings not found' using errcode = 'P0002'; end if;
  if v_settings.updated_at is distinct from p_expected_updated_at then
    raise exception 'Business settings were updated by another user' using errcode = '40001';
  end if;
  if nullif(btrim(p_workspace_name), '') is null or char_length(btrim(p_workspace_name)) > 160 then
    raise exception 'Workspace name is required' using errcode = '22023';
  end if;
  if nullif(btrim(p_legal_name), '') is null or char_length(btrim(p_legal_name)) > 200 then
    raise exception 'Legal business name is required' using errcode = '22023';
  end if;
  if nullif(btrim(p_trading_name), '') is null or char_length(btrim(p_trading_name)) > 200 then
    raise exception 'Trading name is required' using errcode = '22023';
  end if;
  if p_business_email !~* '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' or char_length(p_business_email) > 320 then
    raise exception 'A valid business email is required' using errcode = '22023';
  end if;
  if nullif(btrim(p_address_line_1), '') is null or nullif(btrim(p_city), '') is null or nullif(btrim(p_postcode), '') is null then
    raise exception 'Business street address, city, and postcode are required' using errcode = '22023';
  end if;
  if p_nzbn is not null and nullif(btrim(p_nzbn), '') is not null and btrim(p_nzbn) !~ '^[0-9]{13}$' then
    raise exception 'NZBN must contain 13 digits' using errcode = '22023';
  end if;

  v_actor := private.require_current_membership(p_organization_id);
  update public.organizations set
    display_name = btrim(p_workspace_name),
    legal_name = btrim(p_legal_name)
  where id = p_organization_id;
  update public.business_settings set
    business_display_name = btrim(p_trading_name),
    email = lower(btrim(p_business_email)),
    phone = nullif(btrim(p_business_phone), ''),
    address_line_1 = btrim(p_address_line_1),
    address_line_2 = nullif(btrim(p_address_line_2), ''),
    suburb = nullif(btrim(p_suburb), ''),
    city = btrim(p_city),
    postcode = btrim(p_postcode),
    nzbn = nullif(btrim(p_nzbn), ''),
    updated_by_member_id = v_actor
  where organization_id = p_organization_id;
  perform private.log_activity(p_organization_id, v_actor, 'member', 'organization', p_organization_id,
    'business_settings.business_information_updated', 'Business information updated',
    jsonb_build_object('section', 'business_information'));
end;
$$;

create or replace function public.update_gst_configuration(
  p_organization_id uuid,
  p_expected_updated_at timestamptz,
  p_gst_registered boolean,
  p_gst_number text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_settings public.business_settings%rowtype;
  v_actor uuid;
  v_gst_number text;
begin
  if not private.has_org_role(p_organization_id, array['owner']) then
    raise exception 'Owner role required' using errcode = '42501';
  end if;
  select * into v_settings from public.business_settings
    where organization_id = p_organization_id for update;
  if not found then raise exception 'Business settings not found' using errcode = 'P0002'; end if;
  if v_settings.updated_at is distinct from p_expected_updated_at then
    raise exception 'Business settings were updated by another user' using errcode = '40001';
  end if;
  if p_gst_registered is null then raise exception 'GST registration status is required' using errcode = '22023'; end if;
  v_gst_number := case when p_gst_registered then private.normalize_nz_ird_number(p_gst_number) else null end;
  if p_gst_registered and not private.is_valid_nz_ird_number(v_gst_number) then
    raise exception 'Enter a valid New Zealand GST number' using errcode = '22023';
  end if;

  v_actor := private.require_current_membership(p_organization_id);
  update public.business_settings set
    gst_registered = p_gst_registered,
    gst_number = v_gst_number,
    default_gst_rate = 15.0000,
    gst_settings_confirmed_at = now(),
    gst_settings_confirmed_by_member_id = v_actor,
    updated_by_member_id = v_actor
  where organization_id = p_organization_id;
  perform private.log_activity(p_organization_id, v_actor, 'member', 'organization', p_organization_id,
    'business_settings.gst_configuration_updated', 'GST configuration updated',
    jsonb_build_object('section', 'gst_configuration', 'gst_registered', p_gst_registered));
end;
$$;

create or replace function public.update_payment_preferences(
  p_organization_id uuid,
  p_expected_updated_at timestamptz,
  p_currency text,
  p_timezone text,
  p_invoice_payment_terms_days integer
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_settings public.business_settings%rowtype;
  v_actor uuid;
begin
  if not private.has_org_role(p_organization_id, array['owner']) then
    raise exception 'Owner role required' using errcode = '42501';
  end if;
  select * into v_settings from public.business_settings
    where organization_id = p_organization_id for update;
  if not found then raise exception 'Business settings not found' using errcode = 'P0002'; end if;
  if v_settings.updated_at is distinct from p_expected_updated_at then
    raise exception 'Business settings were updated by another user' using errcode = '40001';
  end if;
  if upper(btrim(p_currency)) <> 'NZD' then raise exception 'Only NZD is supported' using errcode = '22023'; end if;
  if not exists (select 1 from pg_catalog.pg_timezone_names where name = p_timezone) then
    raise exception 'Select a valid IANA timezone' using errcode = '22023';
  end if;
  if p_invoice_payment_terms_days < 0 or p_invoice_payment_terms_days > 365 then
    raise exception 'Payment terms must be between 0 and 365 days' using errcode = '22023';
  end if;

  v_actor := private.require_current_membership(p_organization_id);
  update public.business_settings set
    currency = 'NZD',
    timezone = p_timezone,
    invoice_payment_terms_days = p_invoice_payment_terms_days,
    updated_by_member_id = v_actor
  where organization_id = p_organization_id;
  perform private.log_activity(p_organization_id, v_actor, 'member', 'organization', p_organization_id,
    'business_settings.payment_preferences_updated', 'Payment preferences updated',
    jsonb_build_object('section', 'payment_preferences'));
end;
$$;

revoke execute on function public.update_business_settings(uuid,timestamptz,text,text,text,text,text,text,text,text,text,text,boolean,text,text,text,integer) from authenticated;
revoke all on function public.get_business_settings_v2(uuid) from public, anon;
revoke all on function public.update_business_information(uuid,timestamptz,text,text,text,text,text,text,text,text,text,text,text) from public, anon;
revoke all on function public.update_gst_configuration(uuid,timestamptz,boolean,text) from public, anon;
revoke all on function public.update_payment_preferences(uuid,timestamptz,text,text,integer) from public, anon;

grant execute on function public.get_business_settings_v2(uuid) to authenticated;
grant execute on function public.update_business_information(uuid,timestamptz,text,text,text,text,text,text,text,text,text,text,text) to authenticated;
grant execute on function public.update_gst_configuration(uuid,timestamptz,boolean,text) to authenticated;
grant execute on function public.update_payment_preferences(uuid,timestamptz,text,text,integer) to authenticated;

comment on function public.update_business_information(uuid,timestamptz,text,text,text,text,text,text,text,text,text,text,text) is
  'Owner-only business identity and contact update that does not require or alter GST configuration.';
comment on function public.update_gst_configuration(uuid,timestamptz,boolean,text) is
  'Owner-only explicit GST confirmation with New Zealand IRD checksum validation.';
comment on function public.update_payment_preferences(uuid,timestamptz,text,text,integer) is
  'Owner-only currency, timezone, and default invoice payment-term update.';
