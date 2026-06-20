# USDT Parametric Insurance Protocol

Production-style portfolio implementation of a USDT-denominated parametric insurance protocol. Users buy immutable coverage policies with a 6-decimal USDT-style token, the insurer funds a reserve pool, and claims settle from approved oracle results.

> Demo only: this repository is not a real insurance offering, does not accept public funds, stores no personal information, and would require legal, regulatory, actuarial, operational, and security review before any real-world use.

## Architecture

```mermaid
flowchart LR
    Buyer[Policyholder] -->|approve premium| Pool[InsurancePool]
    Buyer -->|buy/claim/cancel| Core[InsuranceCore]
    Insurer -->|fund/withdraw excess| Pool
    Treasury -->|withdraw fees| Pool
    Manager --> Registry[ProductRegistry]
    Core --> Registry
    Core --> Pool
    Core --> Oracle[IInsuranceOracle]
    Oracle --> Manual[ManualResultOracle]
    Oracle --> Chainlink[ChainlinkPriceFeedOracle]
    Oracle --> Recorded[KeeperRecordedChainlinkOracle]
    Safe[Safe / Ops Accounts] --> Timelock[TimelockController]
    Timelock --> Registry
    Timelock --> Oracle
```

## Contracts

- `InsuranceCore`: policy purchase, deterministic risk IDs, claim submission/settlement, cancellation, expiration, read APIs.
- `InsurancePool`: only token custodian; reserve funding, coverage locks/releases, payouts, refunds, fee/excess withdrawals.
- `ProductRegistry`: flat-rate and duration-tiered product creation, tier storage, and deactivation for future policy purchases.
- `ManualResultOracle`: role-gated oracle for deterministic local/testnet demos.
- `ChainlinkPriceFeedOracle`: Chainlink-compatible latest-price feed adapter.
- `KeeperRecordedChainlinkOracle`: keeper-recorded Chainlink adapter for stored in-window observations.
- `MockUSDT` and `MockNonStandardUSDT`: 6-decimal test tokens, including no-return USDT transfer behavior.

## Roles

- `ADMIN_ROLE`: grants/revokes roles; cannot drain payment-token reserves.
- `INSURER_ROLE`: funds reserve and withdraws only excess reserve.
- `PRODUCT_MANAGER_ROLE`: creates/deactivates products.
- `ORACLE_MANAGER_ROLE`: registers Chainlink risk configs.
- `KEEPER_ROLE`: records latest Chainlink observations and finalizes non-trigger recorded risks.
- `PAUSER_ROLE`: pauses emergency-sensitive functions.
- `TREASURY_ROLE`: withdraws accrued protocol fees.
- `CORE_ROLE`: lets `InsuranceCore` call restricted pool accounting functions.

Governed deployment scripts transfer admin/config roles to an OpenZeppelin `TimelockController`; operational roles remain with env-provided safes/accounts.

## Policy Lifecycle

```text
None -> Active
Active -> ClaimSubmitted
ClaimSubmitted -> Paid
ClaimSubmitted -> Denied
Active -> Expired
Active -> Cancelled
```

Policy terms are immutable after purchase. Each policy stores `termsHash`, `riskId`, coverage, premium, fee, start/end time, and status. No names, documents, medical records, IDs, or other PII are stored on-chain.

## Reserve Accounting

Amounts are stored in smallest USDT units:

```text
1 USDT = 1_000_000
tokenBalance = paymentToken.balanceOf(InsurancePool)
claimReserveBalance = tokenBalance - accruedProtocolFees
availableReserve = claimReserveBalance - totalLockedCoverage
```

Before purchase:

```text
availableReserve >= coverageAmount
activeExposureByProduct[productId] + coverageAmount <= product.maxActiveExposure
```

Premium math:

```text
flat grossPremium = coverageAmount * premiumRateBps / 10_000
tiered grossPremium = ceil(coverageAmount * annualRateBps * duration / 365 days / 10_000)
protocolFee = grossPremium * protocolFeeRateBps / 10_000
reservePremium = grossPremium - protocolFee
```

Tiered products store 1 to 8 ascending duration tiers and require `premiumRateBps == 0`.

## Install

```bash
forge install
forge build
```

## Test

```bash
forge fmt --check
forge build
forge test -vvv
forge test --match-path 'test/invariant/*.sol' -vvv
forge test --gas-report
forge coverage --ir-minimum
slither .
```

Fork tests skip when `MAINNET_RPC_URL` is not set:

```bash
MAINNET_RPC_URL=<rpc> forge test --match-path 'test/fork/*.sol' --fork-url "$MAINNET_RPC_URL" -vvv
```

## Local Simulation

```bash
anvil
forge script script/RunLocalScenario.s.sol --rpc-url http://127.0.0.1:8545 --broadcast -vvvv
```

## Sepolia Demo Deployment

Uses mock USDT and manual oracle:

```bash
SEPOLIA_RPC_URL=<rpc> PRIVATE_KEY=<key> \
forge script script/DeploySepolia.s.sol --rpc-url "$SEPOLIA_RPC_URL" --broadcast --verify -vvvv
```

## Governed Deployment Simulation

Uses Safe-style env accounts, `TimelockController`, `KeeperRecordedChainlinkOracle`, and `ChainlinkPriceFeedOracle`:

```bash
SAFE_PROPOSER=<safe> INSURER_SAFE=<safe> TREASURY_SAFE=<safe> PAUSER_SAFE=<safe> KEEPER_ADDRESS=<keeper> \
SEPOLIA_RPC_URL=<rpc> PRIVATE_KEY=<key> \
forge script script/DeployGoverned.s.sol:DeployGovernedSepolia --rpc-url "$SEPOLIA_RPC_URL" --broadcast --verify -vvvv
```

Register recorded risks with `script/RegisterRecordedRisk.s.sol` after product configuration is scheduled/executed.

## Security Notes

- No `tx.origin`, delegatecall, upgradeable proxy, ETH handling, unbounded policy loops in production contracts, or user-controlled arbitrary calls.
- `SafeERC20` is used for all production token transfers.
- Payment token must report 6 decimals.
- Payout state is updated before token transfer.
- Reserve withdrawals cannot touch locked coverage.
- Payment-token rescue is blocked.
- Oracle finalized results cannot be overwritten.
- Product deactivation does not mutate purchased policy terms.
- Keeper-recorded triggered observations finalize immediately and cannot be overwritten.
- Governed deployments renounce deployer admin/config roles after granting them to the timelock.

See `docs/THREAT_MODEL.md`, `docs/SECURITY.md`, `docs/AUDIT_CHECKLIST.md`, and the audit-prep bundle under `docs/`.

## Limitations

- Chainlink latest-price products do not store historical observations; use `KeeperRecordedChainlinkOracle` for production-like in-window recording.
- Manual oracle is for demos/tests only and depends on trusted reporters.
- No legal/regulatory compliance layer is implemented.

## License

MIT
