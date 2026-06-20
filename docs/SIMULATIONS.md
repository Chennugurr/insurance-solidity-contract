# Simulations

## Local Anvil

```bash
anvil
forge script script/RunLocalScenario.s.sol --rpc-url http://127.0.0.1:8545 --broadcast -vvvv
```

The script deploys mock USDT, manual oracle, registry, pool, core, creates a product, funds reserve, buys a policy, posts a triggered result, and claims.

## Mainnet Fork USDT

```bash
MAINNET_RPC_URL=<rpc> forge test --match-path test/fork/MainnetForkUSDT.t.sol --fork-url "$MAINNET_RPC_URL" -vvv
```

Verifies real Ethereum mainnet USDT decimals and transfer behavior on a fork.

## Mainnet Fork Chainlink

```bash
MAINNET_RPC_URL=<rpc> forge test --match-path test/fork/MainnetForkChainlink.t.sol --fork-url "$MAINNET_RPC_URL" -vvv
```

Reads the live ETH/USD feed and checks both threshold directions.

## Full Fork Scenario

```bash
MAINNET_RPC_URL=<rpc> forge test --match-path test/fork/MainnetForkScenario.t.sol --fork-url "$MAINNET_RPC_URL" -vvv
```

Deploys local protocol contracts on forked mainnet state using real USDT and ETH/USD feed.

## Sepolia Mock Demo

```bash
SEPOLIA_RPC_URL=<rpc> PRIVATE_KEY=<key> \
forge script script/DeploySepolia.s.sol --rpc-url "$SEPOLIA_RPC_URL" --broadcast --verify -vvvv
```

Sepolia uses mock USDT and manual oracle for deterministic demos.

## Governed Sepolia Simulation

```bash
SAFE_PROPOSER=<safe> INSURER_SAFE=<safe> TREASURY_SAFE=<safe> PAUSER_SAFE=<safe> KEEPER_ADDRESS=<keeper> \
SEPOLIA_RPC_URL=<rpc> PRIVATE_KEY=<key> \
forge script script/DeployGoverned.s.sol:DeployGovernedSepolia --rpc-url "$SEPOLIA_RPC_URL" --broadcast --verify -vvvv
```

This path deploys a timelock-governed protocol shell and keeps product/oracle configuration as delayed governance actions.
