# Deployment

## Local

```bash
forge script script/DeployLocal.s.sol --rpc-url http://127.0.0.1:8545 --broadcast -vvvv
```

## Sepolia

```bash
SEPOLIA_RPC_URL=<rpc> PRIVATE_KEY=<key> \
forge script script/DeploySepolia.s.sol --rpc-url "$SEPOLIA_RPC_URL" --broadcast --verify -vvvv
```

## Governed Sepolia Simulation

```bash
SAFE_PROPOSER=<safe> INSURER_SAFE=<safe> TREASURY_SAFE=<safe> PAUSER_SAFE=<safe> KEEPER_ADDRESS=<keeper> \
SEPOLIA_RPC_URL=<rpc> PRIVATE_KEY=<key> \
forge script script/DeployGoverned.s.sol:DeployGovernedSepolia \
  --rpc-url "$SEPOLIA_RPC_URL" --broadcast --verify -vvvv
```

This deploys mock USDT, both Chainlink oracle adapters, core modules, and a `TimelockController`. Product and oracle configuration roles are assigned to the timelock; operational roles are assigned directly to env-provided safes/accounts.

## Mainnet Fork

```bash
MAINNET_RPC_URL=<rpc> forge script script/DeployMainnetFork.s.sol --rpc-url "$MAINNET_RPC_URL" -vvvv
```

Do not broadcast fork scripts to mainnet.

## Governed Mainnet Fork Simulation

```bash
MAINNET_RPC_URL=<rpc> PRIVATE_KEY=<key> \
forge script script/DeployGoverned.s.sol:DeployGovernedMainnetFork \
  --rpc-url "$MAINNET_RPC_URL" --broadcast -vvvv
```

Do not broadcast fork scripts to mainnet.

## Recorded Risk Registration

```bash
INSURANCE_CORE=<core> PRODUCT_ID=<id> START_TIME=<unix> END_TIME=<unix> EXTERNAL_REF=<ref> \
forge script script/RegisterRecordedRisk.s.sol --rpc-url "$RPC_URL" --broadcast -vvvv
```

The script reads product data and computes the same `riskId` that `InsuranceCore.buyPolicy` will compute.

## Operational Checklist

- Confirm payment token is the intended 6-decimal token.
- Grant roles to multisigs, not EOAs, for production-like deployments.
- Grant `CORE_ROLE` on the pool to the deployed core.
- In governed deployments, confirm deployer roles were renounced and the timelock owns admin/config roles.
- Create products only after oracle assumptions are reviewed.
- For recorded Chainlink products, set `riskSource` to the feed address and register the risk window before policy purchase.
- Fund reserve before policy sales.
- Keep private keys out of `.env` commits.
