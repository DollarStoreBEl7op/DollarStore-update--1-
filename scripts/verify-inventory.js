/**
 * scripts/verify-inventory.js
 * Verifies that inventory items (payment methods, crucial configuration markers)
 * are intact across the codebase.
 */
const fs = require('fs');
const path = require('path');

const inventoryPath = path.join(__dirname, '../docs/INVENTORY.md');
if (!fs.existsSync(inventoryPath)) {
  console.error('❌ ERROR: docs/INVENTORY.md missing!');
  process.exit(1);
}

console.log('🔍 Running inventory verification against codebase...');

let checks = [
  { name: 'Vodafone Cash method mention', pattern: /vodafone_cash|Vodafone Cash/i },
  { name: 'InstaPay method mention', pattern: /instapay|InstaPay/i },
  { name: 'Binance method mention', pattern: /binance|Binance/i }
];

let failed = 0;

checks.forEach(chk => {
  // Search in site/ and backend-supabase/
  const found = searchDir('./site', chk.pattern) || searchDir('./backend-supabase', chk.pattern);
  if (found) {
    console.log(`  ✔ [PASS] ${chk.name}`);
  } else {
    console.log(`  ✘ [FAIL] ${chk.name} not found!`);
    failed++;
  }
});

function searchDir(dir, pattern) {
  if (!fs.existsSync(dir)) return false;
  const entries = fs.readdirSync(dir, { withFileTypes: true });
  for (const entry of entries) {
    const fullPath = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      if (entry.name === 'node_modules' || entry.name === '.git') continue;
      if (searchDir(fullPath, pattern)) return true;
    } else if (entry.isFile()) {
      try {
        const content = fs.readFileSync(fullPath, 'utf8');
        if (pattern.test(content)) return true;
      } catch (e) {
        // ignore binary/read errors
      }
    }
  }
  return false;
}

if (failed > 0) {
  console.error(`\n❌ Inventory verification FAILED: ${failed} check(s) failed.`);
  process.exit(1);
} else {
  console.log('\n✅ Inventory verification SUCCESS: All items verified intact.');
  process.exit(0);
}
