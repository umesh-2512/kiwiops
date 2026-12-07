import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";
const sql = readFileSync(resolve(process.cwd(), "supabase/migrations/20261124001700_business_settings_sections.sql"), "utf8");
describe("independent settings section migration", () => {
  it("adds three owner-controlled updates with stale-write locking", () => { expect(sql).toContain("function public.update_business_information"); expect(sql).toContain("function public.update_gst_configuration"); expect(sql).toContain("function public.update_payment_preferences"); expect(sql.match(/array\['owner'\]/g)).toHaveLength(3); expect(sql.match(/for update/g) ?? []).toHaveLength(3); });
  it("keeps workspace, legal, and trading names separate", () => { expect(sql).toContain("display_name = btrim(p_workspace_name)"); expect(sql).toContain("legal_name = btrim(p_legal_name)"); expect(sql).toContain("business_display_name = btrim(p_trading_name)"); });
  it("retires the combined update grant without broadening access", () => { expect(sql).toContain("revoke execute on function public.update_business_settings"); expect(sql.match(/grant execute on function public\.update_/g)).toHaveLength(3); expect(sql).not.toMatch(/disable row level security|service_role|drop table|truncate/i); });
  it("does not alter financial documents or readiness enforcement", () => { expect(sql).not.toMatch(/alter table public\.(quotes|invoices|quote_items|invoice_items|payments)/i); expect(sql).not.toContain("create or replace function public.issue_quote"); expect(sql).not.toContain("create or replace function public.issue_invoice"); });
});
