# Architecture Boundaries

The protocol is intentionally split into modules with narrow ownership.

## Core

`InsuranceCore` owns user-facing policy lifecycle:

- validates product, coverage, and time windows;
- computes immutable `riskId` and `termsHash`;
- pulls premiums through `InsurancePool`;
- locks coverage;
- submits and settles claims against `IInsuranceOracle`.

It does not custody tokens directly and does not create products or oracle risk configs.

## Pool

`InsurancePool` is the only payment-token custodian:

- receives reserve funding and premiums;
- accounts for locked coverage and accrued protocol fees;
- pays claims and refunds;
- blocks rescue of the configured payment token.

Only `CORE_ROLE` can lock, release, pay, or refund policy accounting flows.

## Registry

`ProductRegistry` stores product configurations for future purchases:

- flat-rate products use `premiumRateBps`;
- duration-tiered products use immutable arrays of `PremiumTier`;
- products can be deactivated for future purchases;
- existing policy terms are not mutated.

## Oracles

All oracle adapters implement `IInsuranceOracle`.

- `ManualResultOracle` is for deterministic demos and tests.
- `ChainlinkPriceFeedOracle` derives settlement from the latest Chainlink-compatible answer at read time.
- `KeeperRecordedChainlinkOracle` stores keeper-recorded in-window observations and settles from recorded data.

## Governance

Local scripts grant roles directly for demos. Governed scripts transfer admin/config roles to `TimelockController` and grant operational roles to configured safes/accounts.

The timelock does not custody funds. It administers product and oracle configuration.
