# Inventory & Single Source of Truth (`docs/INVENTORY.md`)

This document catalogs all external links, social channels, phone numbers, payment accounts, and contact points across the project. It serves as the verification baseline for `scripts/verify-inventory.js`.

## 1. Links Table (جدول الروابط)
*(No external social links or chat redirect links are hardcoded directly in frontend source files other than standard Supabase auth endpoints and router navigation paths; contact interactions and payment gateways use configuration constants or manual transfer methods as detailed below.)*

| ID | File | Line | Type | Target / Value | Label / Context |
|----|------|------|------|----------------|-----------------|
| L1 | README-AR.md | 18 | Doc URL | `https://dollarstorebel7op.github.io/Dollar-Store/` | Site URL |
| L2 | README-AR.md | 19 | Doc URL | `https://dollarstorebel7op.github.io/Dollar-Store/reset-password` | Redirect URL |
| L3 | README-AR.md | 22 | Doc URL | `https://dollarstorebel7op.github.io/Dollar-Store/ds-check.html` | Check URL |

## 2. Transfer & Payment Numbers / Contact Table (جدول أرقام التحويل والتواصل)

| ID | File | Line | Type | Value / Handle | Context |
|----|------|------|------|----------------|---------|
| P1 | site/ds-extras2.js | 185 | Payment method | `Vodafone Cash / InstaPay / Binance` | Manual payment steps |
| P2 | site/ds-extras.js | 72 | Payment method | `InstaPay`, `Binance`, `E-Wallets` | Payment badges |
| P3 | site/ds-extras.js | 101 | Payment steps | `E-Wallets, InstaPay or Binance` | How it works |
| P4 | site/ds-extras.js | 112 | Creator contact | `WhatsApp / Discord` | Idea submission contact |
| P5 | backend-supabase/06_features.sql | 353 | Payment check enum | `vodafone_cash, instapay, binance, bank, other` | Deposit method constraints |
