# Deployment Runbook

This is a production-like runbook for fork or testnet simulation. It is not legal or operational approval for public insurance activity.

## 1. Preflight

- Confirm compiler, Foundry, OpenZeppelin, and Slither versions.
- Confirm payment token has 6 decimals.
- Select oracle adapter per product.
- Choose reviewed Chainlink-compatible feeds.
- Set Safe/account env vars:

```text
SAFE_PROPOSER
INSURER_SAFE
TREASURY_SAFE
PAUSER_SAFE
KEEPER_ADDRESS
TIMELOCK_DELAY
```

## 2. Governed Deploy

Sepolia-style mock-token deployment:

```bash
SEPOLIA_RPC_URL=<rpc> PRIVATE_KEY=<key> \
forge script script/DeployGoverned.s.sol:DeployGovernedSepolia \
  --rpc-url "$SEPOLIA_RPC_URL" --broadcast --verify -vvvv
```

Mainnet fork simulation:

```bash
MAINNET_RPC_URL=<rpc> PRIVATE_KEY=<key> \
forge script script/DeployGoverned.s.sol:DeployGovernedMainnetFork \
  --rpc-url "$MAINNET_RPC_URL" --broadcast -vvvv
```

Do not broadcast fork scripts to mainnet.

## 3. Configure Products

Product creation is a delayed governance action in the governed path. Schedule and execute `ProductRegistry.createProduct` or `createTieredProduct` through the timelock.

For recorded Chainlink products, set `ProductConfig.riskSource` to the feed address. The core uses this field in `riskId` construction.

## 4. Register Recorded Risks

For each product, coverage window, and external reference:

```bash
INSURANCE_CORE=<core> PRODUCT_ID=<id> START_TIME=<unix> END_TIME=<unix> \
EXTERNAL_REF=<ref> PRIVATE_KEY=<oracle-manager-or-safe-executor-key> \
forge script script/RegisterRecordedRisk.s.sol --rpc-url "$RPC_URL" --broadcast -vvvv
```

In governed deployments, registration should be scheduled through the timelock unless the environment is intentionally using direct admin roles.

## 5. Fund Reserve

The insurer safe approves the pool and calls `fundReserve`.

```bash
INSURANCE_POOL=<pool> PAYMENT_TOKEN=<token> RESERVE_AMOUNT=<amount> \
forge script script/FundReserve.s.sol --rpc-url "$RPC_URL" --broadcast -vvvv
```

## 6. Keeper Duties

- Monitor registered risk windows.
- Call `recordLatest(riskId)` while fresh Chainlink data is in-window.
- Triggered observations finalize immediately.
- After `endTime`, call `finalizeNoTrigger(riskId)` only if at least one non-trigger observation was recorded.

## 7. Post-Deploy Checks

- Confirm deployer no longer holds admin/config roles.
- Confirm timelock owns admin/config roles.
- Confirm operational safes/accounts can perform their duties.
- Run fork smoke tests and archive transaction hashes.
