import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";
const source = readFileSync(resolve(process.cwd(), "src/components/settings/business-settings-form.tsx"), "utf8");
const css = readFileSync(resolve(process.cwd(), "src/app/globals.css"), "utf8");
describe("business settings UI contract", () => {
  it("uses three independent save actions and messages", () => { expect(source).toContain("updateBusinessInformationAction"); expect(source).toContain("updateGstConfigurationAction"); expect(source).toContain("updatePaymentPreferencesAction"); expect(source.match(/<form action=/g)).toHaveLength(3); expect(source).toContain("Business information saved."); });
  it("keeps GST confirmation visible until financial readiness is complete", () => { expect(source).toContain("GST settings need confirmation"); expect(source).toContain("Confirm GST configuration"); expect(source).toContain('aria-live="polite"'); });
  it("preserves separate workspace, legal, and trading names", () => { expect(source).toContain('name="workspaceName"'); expect(source).toContain('name="legalName"'); expect(source).toContain('name="tradingName"'); });
  it("keeps administrator access read-only and mobile fields single-column", () => { expect(source).toContain("Only the workspace owner can change them"); expect(css).toContain(".settings-fields-two,.settings-fields-three{grid-template-columns:1fr}"); });
});
