begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(18);

insert into auth.users (instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) values
('00000000-0000-0000-0000-000000000000','81111111-1111-1111-1111-111111111111','authenticated','authenticated','quote-time-a@example.test','',now(),'{}','{}',now(),now()),
('00000000-0000-0000-0000-000000000000','82222222-2222-2222-2222-222222222222','authenticated','authenticated','quote-time-b@example.test','',now(),'{}','{}',now(),now());
insert into public.organizations(id,display_name,legal_name,created_by_user_id) values
('8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','Timezone A','Timezone A Limited','81111111-1111-1111-1111-111111111111'),
('8bbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','Timezone B','Timezone B Limited','82222222-2222-2222-2222-222222222222');
insert into public.organization_members(id,organization_id,user_id,role,status,display_name,joined_at) values
('8a111111-1111-1111-1111-111111111111','8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','81111111-1111-1111-1111-111111111111','owner','active','Owner A',now()),
('8b222222-2222-2222-2222-222222222222','8bbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','82222222-2222-2222-2222-222222222222','owner','active','Owner B',now());
insert into public.business_settings(organization_id,business_display_name,email,address_line_1,city,postcode,gst_registered,gst_number,timezone,updated_by_member_id) values
('8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','Timezone A','a@example.test','1 Queen Street','Auckland','1010',true,'049091850','Pacific/Auckland','8a111111-1111-1111-1111-111111111111'),
('8bbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','Timezone B','b@example.test','2 Queen Street','Auckland','1010',false,null,'Pacific/Chatham','8b222222-2222-2222-2222-222222222222');
insert into public.customers(id,organization_id,first_name,last_name,status) values
('8ca11111-1111-1111-1111-111111111111','8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','Test','Customer','active'),
('8cb22222-2222-2222-2222-222222222222','8bbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','Other','Customer','active');

select is(private.organization_local_date_at('8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','2026-01-01 10:30:00+00'),date '2026-01-01','Auckland local date can remain behind the next Chatham date');
select is(private.organization_local_date_at('8bbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','2026-01-01 10:30:00+00'),date '2026-01-02','A second supported organization timezone is honored');
select is(private.organization_local_date_at('8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','2026-06-01 12:00:00+00'),date '2026-06-02','Auckland midnight boundary uses the new local date');
select is(private.organization_local_date_at('8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','2026-09-26 13:59:00+00'),date '2026-09-27','Date is stable immediately before the NZ spring DST jump');
select is(private.organization_local_date_at('8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','2026-09-26 14:01:00+00'),date '2026-09-27','Date is stable immediately after the NZ spring DST jump');
select is(private.organization_local_date_at('8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','2026-04-04 14:01:00+00'),date '2026-04-05','Date is stable during the NZ autumn DST overlap');
select is(has_function_privilege('authenticated','private.organization_local_date_at(uuid,timestamptz)','execute'),false,'Authenticated callers cannot supply an instant to the private timezone helper');
create temporary table organization_dates(organization_id uuid primary key,today date);
insert into organization_dates values
('8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',private.organization_local_date_at('8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',now())),
('8bbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',private.organization_local_date_at('8bbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',now()));
grant select on organization_dates to authenticated;

select set_config('request.jwt.claims',json_build_object('sub','81111111-1111-1111-1111-111111111111','role','authenticated')::text,true);
set local role authenticated;
create temporary table created_quote(id uuid);
insert into created_quote select public.create_quote(
  '8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','8ca11111-1111-1111-1111-111111111111',null,
  (select today from organization_dates where organization_id='8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),null,null,
  '[{"description":"Service","quantity":1,"unit_price_cents":10000}]'::jsonb);
select is((select issue_date from public.quotes where id=(select id from created_quote)),(select today from organization_dates where organization_id='8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),'New quote issue date uses organization-local today');
select throws_ok($$select public.create_quote('8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','8ca11111-1111-1111-1111-111111111111',null,(select today-1 from organization_dates where organization_id='8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),null,null,'[{"description":"Service","quantity":1,"unit_price_cents":10000}]'::jsonb)$$,'22023','Invalid quote details','Past organization-local expiry is rejected on creation');
select throws_ok($$select public.update_draft_quote((select id from created_quote),'8ca11111-1111-1111-1111-111111111111',null,(select today-1 from organization_dates where organization_id='8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),null,null,'[{"description":"Service","quantity":1,"unit_price_cents":10000}]'::jsonb,(select updated_at from public.quotes where id=(select id from created_quote)))$$,'22023','Invalid quote details','Past organization-local expiry is rejected on draft update');
select throws_ok($$select public.issue_quote((select id from created_quote))$$,'23514','Complete Business Settings before issuing financial documents','GST readiness still blocks quote issuance');
select throws_ok($$select public.create_quote('8bbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','8cb22222-2222-2222-2222-222222222222',null,(select today from organization_dates where organization_id='8bbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),null,null,'[{"description":"Service","quantity":1,"unit_price_cents":10000}]'::jsonb)$$,'42501','Operational role required','Cross-organization quote creation remains denied');

reset role;
update public.business_settings set gst_settings_confirmed_at=now(),gst_settings_confirmed_by_member_id='8a111111-1111-1111-1111-111111111111' where organization_id='8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
insert into public.quotes(id,organization_id,customer_id,quote_number,status,issue_date,expiry_date,customer_name_snapshot,business_name_snapshot,tax_rate_snapshot,created_by_member_id) values
('8e999999-9999-9999-9999-999999999999','8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','8ca11111-1111-1111-1111-111111111111','HIST-001','sent',date '2025-01-01',date '2025-01-31','Historical Customer','Historical Business',15,'8a111111-1111-1111-1111-111111111111');
update public.quotes set status='sent',customer_name_snapshot='Historical Customer',business_name_snapshot='Historical Business',business_gst_registered_snapshot=true,tax_rate_snapshot=15 where id='8e999999-9999-9999-9999-999999999999';
insert into public.quotes(id,organization_id,customer_id,quote_number,status,issue_date,expiry_date,created_by_member_id) values
('8e888888-8888-8888-8888-888888888888','8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','8ca11111-1111-1111-1111-111111111111','EXPIRED-001','draft',(select today-1 from organization_dates where organization_id='8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),(select today-1 from organization_dates where organization_id='8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),'8a111111-1111-1111-1111-111111111111');
insert into public.quote_items(organization_id,quote_id,description,quantity,unit_price_cents,tax_rate,position) values
('8aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','8e888888-8888-8888-8888-888888888888','Expired service',1,10000,15,0);
set local role authenticated;
select lives_ok($$select public.issue_quote((select id from created_quote))$$,'A financially ready quote with a current local expiry can be issued');
select throws_ok($$select public.issue_quote('8e888888-8888-8888-8888-888888888888')$$,'23514','Expired quote cannot be issued','Expired draft cannot be issued');
select is((select customer_name_snapshot from public.quotes where id='8e999999-9999-9999-9999-999999999999'),'Historical Customer','Historical customer snapshot remains unchanged');
select is((select business_name_snapshot from public.quotes where id='8e999999-9999-9999-9999-999999999999'),'Historical Business','Historical business snapshot remains unchanged');
select is((select tax_rate_snapshot from public.quotes where id='8e999999-9999-9999-9999-999999999999'),15.0000::numeric,'Historical tax snapshot remains unchanged');
select is((select status from public.quotes where id='8e999999-9999-9999-9999-999999999999'),'sent','Historical quote lifecycle remains unchanged');

select * from finish();
rollback;
