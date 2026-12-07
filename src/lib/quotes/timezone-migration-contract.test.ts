import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";

const migration = readFileSync(resolve(process.cwd(), "supabase/migrations/20261207001800_quote_timezone_correction.sql"), "utf8").toLowerCase();

describe("quote timezone migration", () => {
  it("uses the trusted organization timezone instead of current_date", () => {
    expect(migration).toContain("from public.business_settings as settings");
    expect(migration).toContain("p_instant at time zone v_timezone");
    expect(migration).not.toContain("current_date");
    expect(migration).not.toContain("p_timezone");
  });
  it("corrects create, edit, and issue validation without changing signatures", () => {
    expect(migration).toContain("create or replace function public.create_quote(");
    expect(migration).toContain("create or replace function public.update_draft_quote(");
    expect(migration).toContain("create or replace function public.issue_quote(");
    expect(migration).toContain("p_expiry_date < greatest(v_quote.issue_date, v_today)");
    expect(migration).toContain("expired quote cannot be issued");
  });
  it("keeps fixed search paths and private helper permissions", () => {
    expect(migration.match(/set search_path = ''/g)).toHaveLength(4);
    expect(migration).toContain("revoke all on function private.organization_local_date_at(uuid,timestamptz) from public, anon, authenticated");
  });
  it("does not rewrite stored quotes or alter snapshot columns", () => {
    expect(migration).not.toMatch(/alter table public\.quotes|delete from public\.quotes|truncate|drop table/);
    expect(migration).not.toMatch(/update public\.quotes set issue_date|update public\.quotes set expiry_date/);
  });
});
