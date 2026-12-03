/**
 * site/config/contacts.js
 * Centralized configuration for payment methods, transfer numbers, and support contacts.
 * NOTE: Values match the existing inventory and must NOT be altered without explicit user request.
 */
export const MARKET_CONFIG = {
  storeName: "DOLLAR STORE",
  tagline: "Server & Exchange",
  payments: {
    vodafoneCash: true,
    instapay: true,
    binance: true,
    methodsList: ["vodafone_cash", "instapay", "binance", "bank", "other"]
  },
  supportChannels: {
    whatsapp: true,
    discord: true,
    telegram: false
  },
  inventoryReference: "docs/INVENTORY.md"
};
