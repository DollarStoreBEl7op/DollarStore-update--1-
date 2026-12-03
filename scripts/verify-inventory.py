#!/usr/bin/env python3
import os
import sys
import re

inventory_path = os.path.join(os.path.dirname(__file__), '../docs/INVENTORY.md')
if not os.path.exists(inventory_path):
    print("❌ ERROR: docs/INVENTORY.md missing!")
    sys.exit(1)

print("🔍 Running inventory verification against codebase (Python)...")

checks = [
    {"name": "Vodafone Cash method mention", "pattern": re.compile(r"vodafone_cash|Vodafone Cash", re.IGNORECASE)},
    {"name": "InstaPay method mention", "pattern": re.compile(r"instapay|InstaPay", re.IGNORECASE)},
    {"name": "Binance method mention", "pattern": re.compile(r"binance|Binance", re.IGNORECASE)}
]

def search_dir(directory, pattern):
    if not os.path.exists(directory):
        return False
    for root, dirs, files in os.walk(directory):
        if 'node_modules' in dirs:
            dirs.remove('node_modules')
        if '.git' in dirs:
            dirs.remove('.git')
        for file in files:
            full_path = os.path.join(root, file)
            try:
                with open(full_path, 'r', encoding='utf-8', errors='ignore') as f:
                    content = f.read()
                    if pattern.search(content):
                        return True
            except Exception:
                pass
    return False

failed = 0
for chk in checks:
    found = search_dir('./site', chk["pattern"]) or search_dir('./backend-supabase', chk["pattern"])
    if found:
        print(f"  ✔ [PASS] {chk['name']}")
    else:
        print(f"  ✘ [FAIL] {chk['name']} not found!")
        failed += 1

if failed > 0:
    print(f"\n❌ Inventory verification FAILED: {failed} check(s) failed.")
    sys.exit(1)
else:
    print("\n✅ Inventory verification SUCCESS: All items verified intact.")
    sys.exit(0)
