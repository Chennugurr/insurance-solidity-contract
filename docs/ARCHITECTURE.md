# Architecture

This protocol is split into narrow modules so accounting, policy state, products, and oracle logic can be reviewed independently.

```mermaid
flowchart TB
    ProductManager --> ProductRegistry
    Policyholder --> InsuranceCore
    InsuranceCore --> ProductRegistry
    InsuranceCore --> InsurancePool
    InsuranceCore --> IInsuranceOracle
    IInsuranceOracle --> ManualResultOracle
    IInsuranceOracle --> ChainlinkPriceFeedOracle
    IInsuranceOracle --> KeeperRecordedChainlinkOracle
    Safe[Safe / Ops Accounts] --> TimelockController
    TimelockController --> ProductRegistry
    TimelockController --> IInsuranceOracle
    Insurer --> InsurancePool
    Treasury --> InsurancePool
```

## Responsibilities

- `InsuranceCore` owns policy lifecycle and never directly stores PII.
- `InsurancePool` is the only payment-token custodian and enforces reserve solvency.
- `ProductRegistry` stores active flat-rate and duration-tiered product configs for future purchases.
- Oracle adapters implement `IInsuranceOracle` and are replaceable by product.
- `KeeperRecordedChainlinkOracle` records in-window Chainlink observations before claim settlement.

## Data Flow

1. Product manager creates a product with an oracle, pricing model, fee rate, coverage bounds, duration bounds, claim window, staleness tolerance, exposure cap, risk source, and trigger threshold.
2. Insurer funds the pool.
3. Buyer approves `InsurancePool` and buys through `InsuranceCore`.
4. Core pulls premium into the pool, locks coverage, stores immutable policy terms, and emits `PolicyPurchased`.
5. Oracle finalizes an objective result for the deterministic `riskId`. Recorded Chainlink products require keepers to store observations during the risk window.
6. Policyholder submits/settles a claim.
7. Core updates policy status before the pool transfers payout.

## Modularity Rationale

The pool exposes only `CORE_ROLE` functions for locks/releases/payouts. This prevents product or policy code from becoming token-custody code and makes solvency invariants straightforward to test.
