"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { requireSettingsContext } from "@/lib/settings/data";
import { hasSettingsErrors, type SettingsActionState, validateBusinessInformation, validateGstConfiguration, validatePaymentPreferences } from "@/lib/settings/validation";
import { createClient } from "@/lib/supabase/server";

const denied = (): SettingsActionState => ({ message: "Only the business owner can update these settings.", status: "error" });
const failed = (message: string): SettingsActionState => ({ message: message.includes("another user") ? "These settings changed in another session. Refresh before saving again." : "KiwiOps could not save this section. Check the fields and try again.", status: "error" });
async function owner() { const context = await requireSettingsContext(); return context.organization.role === "owner" ? context.organization : null; }
function refresh() { revalidatePath("/", "layout"); revalidatePath("/settings"); revalidatePath("/quotes"); revalidatePath("/invoices"); }

export async function updateBusinessInformationAction(_state: SettingsActionState, form: FormData): Promise<SettingsActionState> {
  const organization = await owner(); if (!organization) return denied();
  const { data, fieldErrors } = validateBusinessInformation(form); if (hasSettingsErrors(fieldErrors)) return { fieldErrors, status: "error" };
  const supabase = await createClient(); const result = await supabase.rpc("update_business_information", {
    p_organization_id: organization.id, p_expected_updated_at: data.expectedUpdatedAt, p_workspace_name: data.workspaceName,
    p_legal_name: data.legalName, p_trading_name: data.tradingName, p_business_email: data.businessEmail,
    p_business_phone: data.businessPhone || null, p_address_line_1: data.addressLine1, p_address_line_2: data.addressLine2 || null,
    p_suburb: data.suburb || null, p_city: data.city, p_postcode: data.postcode, p_nzbn: data.nzbn || null,
  });
  if (result.error) return failed(result.error.message); refresh(); redirect("/settings?saved=business");
}

export async function updateGstConfigurationAction(_state: SettingsActionState, form: FormData): Promise<SettingsActionState> {
  const organization = await owner(); if (!organization) return denied();
  const { data, fieldErrors } = validateGstConfiguration(form); if (hasSettingsErrors(fieldErrors)) return { fieldErrors, status: "error" };
  const supabase = await createClient(); const result = await supabase.rpc("update_gst_configuration", { p_organization_id: organization.id, p_expected_updated_at: data.expectedUpdatedAt, p_gst_registered: data.gstRegistered, p_gst_number: data.gstNumber });
  if (result.error) return failed(result.error.message); refresh(); redirect("/settings?saved=gst");
}

export async function updatePaymentPreferencesAction(_state: SettingsActionState, form: FormData): Promise<SettingsActionState> {
  const organization = await owner(); if (!organization) return denied();
  const { data, fieldErrors } = validatePaymentPreferences(form); if (hasSettingsErrors(fieldErrors)) return { fieldErrors, status: "error" };
  const supabase = await createClient(); const result = await supabase.rpc("update_payment_preferences", { p_organization_id: organization.id, p_expected_updated_at: data.expectedUpdatedAt, p_currency: data.currency, p_timezone: data.timezone, p_invoice_payment_terms_days: data.paymentTerms });
  if (result.error) return failed(result.error.message); refresh(); redirect("/settings?saved=payment");
}
