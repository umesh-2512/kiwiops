"use client";

import { useActionState, useState } from "react";
import { CheckCircle2, CircleAlert, LockKeyhole } from "lucide-react";
import { updateBusinessInformationAction, updateGstConfigurationAction, updatePaymentPreferencesAction } from "@/app/actions/settings";
import { FieldError } from "@/components/auth/field-error";
import { initialSettingsState, type SettingsActionState } from "@/lib/settings/validation";
import type { BusinessSettings } from "@/lib/settings/types";

const nzTimezones = ["Pacific/Auckland", "Pacific/Chatham"];
const message = (state: SettingsActionState, saved: boolean, success: string) => state.message
  ? <p className={`form-message form-message-${state.status}`} role={state.status === "error" ? "alert" : "status"}>{state.message}</p>
  : saved ? <p className="form-message form-message-success" role="status">{success}</p> : null;
const errorProps = (state: SettingsActionState, field: string) => ({ "aria-describedby": state.fieldErrors?.[field] ? `${field}-error` : undefined, "aria-invalid": Boolean(state.fieldErrors?.[field]) as boolean });

export function BusinessSettingsForm({ canEdit, savedSection, settings }: { canEdit: boolean; savedSection?: string; settings: BusinessSettings }) {
  const [businessState, businessAction, businessPending] = useActionState(updateBusinessInformationAction, initialSettingsState);
  const [gstState, gstAction, gstPending] = useActionState(updateGstConfigurationAction, initialSettingsState);
  const [paymentState, paymentAction, paymentPending] = useActionState(updatePaymentPreferencesAction, initialSettingsState);
  const [gstRegistered, setGstRegistered] = useState(settings.gst_registered);
  const timezones = nzTimezones.includes(settings.timezone) ? nzTimezones : [settings.timezone, ...nzTimezones];
  return <div className="settings-form">
    <section className={`settings-readiness ${settings.financial_ready ? "settings-ready" : "settings-not-ready"}`} aria-live="polite">
      {settings.financial_ready ? <CheckCircle2 aria-hidden="true" /> : <CircleAlert aria-hidden="true" />}
      <div><strong>{settings.financial_ready ? "Ready to issue financial documents" : "GST settings need confirmation"}</strong><p>{settings.financial_ready ? "Quotes and invoices can use the confirmed GST configuration below." : "Confirm the GST section before issuing quotes or invoices. You can still save business information and payment preferences."}</p></div>
    </section>
    {!canEdit ? <p className="settings-admin-note"><LockKeyhole aria-hidden="true" size={17} />You can review these settings. Only the workspace owner can change them.</p> : null}

    <form action={businessAction} noValidate>
      <input name="expectedUpdatedAt" type="hidden" value={settings.updated_at} />
      <section className="settings-card" aria-labelledby="business-information-heading"><header><div><p className="eyebrow">Business information</p><h2 id="business-information-heading">Business and workspace details</h2></div><p>Workspace, legal and customer-facing names remain separate.</p></header>
        <fieldset disabled={!canEdit || businessPending}><div className="settings-fields settings-fields-two">
          <div className="field-group"><label htmlFor="workspaceName">Workspace name</label><input {...errorProps(businessState, "workspaceName")} defaultValue={settings.workspace_name} id="workspaceName" name="workspaceName" required /><p className="field-help">Shown in KiwiOps navigation and the workspace card.</p><FieldError errors={businessState.fieldErrors?.workspaceName} id="workspaceName-error" /></div>
          <div className="field-group"><label htmlFor="legalName">Legal business name</label><input {...errorProps(businessState, "legalName")} defaultValue={settings.legal_name ?? ""} id="legalName" name="legalName" required /><FieldError errors={businessState.fieldErrors?.legalName} id="legalName-error" /></div>
          <div className="field-group"><label htmlFor="tradingName">Trading name</label><input {...errorProps(businessState, "tradingName")} defaultValue={settings.trading_name} id="tradingName" name="tradingName" required /><p className="field-help">Used on customer-facing documents.</p><FieldError errors={businessState.fieldErrors?.tradingName} id="tradingName-error" /></div>
          <div className="field-group"><label htmlFor="businessEmail">Business email</label><input {...errorProps(businessState, "businessEmail")} defaultValue={settings.business_email ?? ""} id="businessEmail" name="businessEmail" required type="email" /><FieldError errors={businessState.fieldErrors?.businessEmail} id="businessEmail-error" /></div>
          <div className="field-group"><label htmlFor="businessPhone">Business phone <span>Optional</span></label><input defaultValue={settings.business_phone ?? ""} id="businessPhone" name="businessPhone" type="tel" /></div>
          <div className="field-group settings-wide"><label htmlFor="addressLine1">Street address</label><input {...errorProps(businessState, "addressLine1")} defaultValue={settings.address_line_1 ?? ""} id="addressLine1" name="addressLine1" required /><FieldError errors={businessState.fieldErrors?.addressLine1} id="addressLine1-error" /></div>
          <div className="field-group settings-wide"><label htmlFor="addressLine2">Address line 2 <span>Optional</span></label><input defaultValue={settings.address_line_2 ?? ""} id="addressLine2" name="addressLine2" /></div>
          <div className="field-group"><label htmlFor="suburb">Suburb <span>Optional</span></label><input defaultValue={settings.suburb ?? ""} id="suburb" name="suburb" /></div>
          <div className="field-group"><label htmlFor="city">City or town</label><input {...errorProps(businessState, "city")} defaultValue={settings.city ?? ""} id="city" name="city" required /><FieldError errors={businessState.fieldErrors?.city} id="city-error" /></div>
          <div className="field-group"><label htmlFor="postcode">Postcode</label><input {...errorProps(businessState, "postcode")} defaultValue={settings.postcode ?? ""} id="postcode" maxLength={4} name="postcode" required /><FieldError errors={businessState.fieldErrors?.postcode} id="postcode-error" /></div>
          <div className="field-group"><label htmlFor="nzbn">NZBN <span>Optional</span></label><input {...errorProps(businessState, "nzbn")} defaultValue={settings.nzbn ?? ""} id="nzbn" maxLength={13} name="nzbn" /><FieldError errors={businessState.fieldErrors?.nzbn} id="nzbn-error" /></div>
        </div></fieldset>{message(businessState, savedSection === "business", "Business information saved.")}{canEdit ? <footer className="settings-section-save"><button className="button button-primary" disabled={businessPending} type="submit">{businessPending ? "Saving..." : "Save business information"}</button></footer> : null}
      </section>
    </form>

    <form action={gstAction} noValidate><input name="expectedUpdatedAt" type="hidden" value={settings.updated_at} /><section className="settings-card" aria-labelledby="gst-heading"><header><div><p className="eyebrow">GST configuration</p><h2 id="gst-heading">New Zealand GST</h2></div><p>This section must be explicitly confirmed before financial documents can be issued.</p></header>
      <fieldset disabled={!canEdit || gstPending}><fieldset className="settings-choice"><legend>Is this business GST registered?</legend><label><input checked={gstRegistered} name="gstStatus" onChange={() => setGstRegistered(true)} type="radio" value="registered" />Yes, GST registered</label><label><input checked={!gstRegistered} name="gstStatus" onChange={() => setGstRegistered(false)} type="radio" value="not_registered" />No, not GST registered</label><p>Your GST number is the same as your IRD number. KiwiOps checks its format and checksum, not registration status.</p><FieldError errors={gstState.fieldErrors?.gstStatus} id="gstStatus-error" /></fieldset>
      {gstRegistered ? <div className="settings-fields settings-fields-two settings-gst-fields"><div className="field-group"><label htmlFor="gstNumber">GST number</label><input {...errorProps(gstState, "gstNumber")} defaultValue={settings.gst_number ?? ""} id="gstNumber" name="gstNumber" required /><FieldError errors={gstState.fieldErrors?.gstNumber} id="gstNumber-error" /></div><div className="field-group"><label htmlFor="gstRate">Standard GST rate</label><input disabled id="gstRate" value="15%" /></div></div> : <p className="settings-zero-gst">New drafts will use a 0% tax rate. Existing issued documents will not change.</p>}</fieldset>
      {message(gstState, savedSection === "gst", "GST configuration confirmed.")}{canEdit ? <footer className="settings-section-save"><button className="button button-primary" disabled={gstPending} type="submit">{gstPending ? "Confirming..." : "Confirm GST configuration"}</button></footer> : null}
    </section></form>

    <form action={paymentAction} noValidate><input name="expectedUpdatedAt" type="hidden" value={settings.updated_at} /><section className="settings-card" aria-labelledby="regional-heading"><header><div><p className="eyebrow">Payment preferences</p><h2 id="regional-heading">Dates and payment terms</h2></div><p>Timezone controls local schedule and document dates.</p></header>
      <fieldset disabled={!canEdit || paymentPending}><div className="settings-fields settings-fields-three"><div className="field-group"><label htmlFor="currency">Currency</label><input id="currency" name="currency" readOnly value="NZD" /></div><div className="field-group"><label htmlFor="timezone">Organization timezone</label><select defaultValue={settings.timezone} id="timezone" name="timezone">{timezones.map((zone) => <option key={zone}>{zone}</option>)}</select><FieldError errors={paymentState.fieldErrors?.timezone} id="timezone-error" /></div><div className="field-group"><label htmlFor="paymentTerms">Default payment terms</label><select defaultValue={String(settings.invoice_payment_terms_days)} id="paymentTerms" name="paymentTerms"><option value="0">Due on receipt</option><option value="7">7 days</option><option value="14">14 days</option><option value="20">20 days</option><option value="30">30 days</option></select><FieldError errors={paymentState.fieldErrors?.paymentTerms} id="paymentTerms-error" /></div></div></fieldset>
      {message(paymentState, savedSection === "payment", "Payment preferences saved.")}{canEdit ? <footer className="settings-section-save"><button className="button button-primary" disabled={paymentPending} type="submit">{paymentPending ? "Saving..." : "Save payment preferences"}</button></footer> : null}
    </section></form>
  </div>;
}
