/* Repeatable release gate; failures stop the chain before deployment. */
const {spawnSync}=require('node:child_process');
const checks=['tools/check-ui.cjs','tools/test-release-health.cjs','tools/test-customer-performance.cjs','test-entry-lifecycle.cjs','test-store-location-identity.cjs','test-product-sheet.cjs','test-customer-shopping.cjs','test-customer-rewards.cjs','test-home-picks-cart-integration.cjs','test-checkout-resilience.cjs','test-wallet-funds.cjs','test-store-favourites.cjs','test-banner-entrance.cjs','tools/test-customer-release-surface.cjs'];
for(const file of checks){const result=spawnSync(process.execPath,['--experimental-vm-modules',file],{stdio:'inherit',env:process.env});if(result.status!==0)process.exit(result.status||1);}
console.log('PASS customer release gate: startup, store identity, search, cart, checkout recovery, wallet and navigation. Live payments and physical-device QA remain separate.');
