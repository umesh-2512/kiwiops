import type { Metadata } from "next";
import { BusinessSettingsForm } from "@/components/settings/business-settings-form";
import { getBusinessSettings, requireSettingsContext } from "@/lib/settings/data";

export const metadata: Metadata = { title: "Business settings" };

export default async function SettingsPage({ searchParams }: { searchParams: Promise<{ saved?: string | string[] }> }) {
  const { organization } = await requireSettingsContext();
  const settings = await getBusinessSettings(organization.id);
  const saved = (await searchParams).saved;
  const savedSection = typeof saved === "string" && ["business", "gst", "payment"].includes(saved) ? saved : undefined;
  return <div className="page-stack settings-page"><section className="page-heading"><div><p className="eyebrow">Business configuration</p><h1>Business settings</h1><p className="page-description">Confirm the details and GST configuration KiwiOps uses for financial documents.</p></div></section><BusinessSettingsForm canEdit={organization.role === "owner"} savedSection={savedSection} settings={settings} /></div>;
}
