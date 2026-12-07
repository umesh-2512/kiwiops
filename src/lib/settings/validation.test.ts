import { describe, expect, it } from "vitest";
import { hasSettingsErrors, isValidNzIrdNumber, normalizeNzIrdNumber, validateBusinessInformation, validateGstConfiguration, validatePaymentPreferences } from "./validation";
const form = (values: Record<string, string>) => { const data = new FormData(); Object.entries(values).forEach(([key, value]) => data.set(key, value)); data.set("expectedUpdatedAt", "2026-11-24T00:00:00Z"); return data; };
describe("business settings section validation", () => {
  it("validates and normalizes New Zealand GST numbers", () => { expect(isValidNzIrdNumber("49-091-850")).toBe(true); expect(normalizeNzIrdNumber("49-091-850")).toBe("049091850"); expect(isValidNzIrdNumber("123-456-789")).toBe(false); });
  it("allows business information to save without GST fields", () => { const result = validateBusinessInformation(form({ workspaceName: "Southern Pools", legalName: "Southern Pools Limited", tradingName: "Southern Pools", businessEmail: "accounts@example.co.nz", addressLine1: "1 Queen Street", city: "Auckland", postcode: "1010" })); expect(hasSettingsErrors(result.fieldErrors)).toBe(false); });
  it("validates GST independently", () => { const result = validateGstConfiguration(form({ gstStatus: "registered", gstNumber: "49-091-850" })); expect(hasSettingsErrors(result.fieldErrors)).toBe(false); expect(result.data.gstNumber).toBe("049091850"); });
  it("accepts an explicit non-GST confirmation", () => { const result = validateGstConfiguration(form({ gstStatus: "not_registered" })); expect(result.data.gstNumber).toBeNull(); expect(hasSettingsErrors(result.fieldErrors)).toBe(false); });
  it("validates payment preferences independently", () => { const result = validatePaymentPreferences(form({ currency: "AUD", timezone: "invalid", paymentTerms: "366" })); expect(result.fieldErrors.currency).toBeDefined(); expect(result.fieldErrors.timezone).toBeDefined(); expect(result.fieldErrors.paymentTerms).toBeDefined(); });
});
