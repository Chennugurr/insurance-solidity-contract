# Threat Model

## Double Claim

Mitigation: explicit policy status machine, state update before payout, locked coverage released once, reentrancy guards, tests with callback token.

## Oracle Manipulation

Mitigation: role-gated manual oracle, immutable finalized results, latest-price Chainlink adapter, keeper-recorded Chainlink adapter, stale-data checks, coverage-window observation checks.

## Undercollateralization

Mitigation: reserve lock checks before purchase, product exposure caps, invariants proving `totalLockedCoverage <= claimReserveBalance`.

## Keeper Failure

Mitigation: recorded oracle requires explicit keeper role, rejects stale/out-of-window observations, and finalizes trigger observations permanently. Residual risk remains if keepers fail to record during the window.

## Admin Key Abuse

Mitigation: role separation, no payment-token rescue, no owner drain, event logs. Governed deployment scripts assign admin/config roles to a timelock and operational roles to safes/accounts.

## Reentrancy

Mitigation: `nonReentrant`, checks-effects-interactions, policy status set before payout, `SafeERC20`.

## Non-Standard USDT Behavior

Mitigation: `SafeERC20`, 6-decimal token validation, no-return USDT compatibility tests.

## Stale Oracle Data

Mitigation: Chainlink adapters enforce staleness tolerance. Manual results are finalized by trusted reporters.

## Personal Data Leakage

Mitigation: only hashes and objective risk IDs are stored on-chain.

## Product Mutation

Mitigation: purchased policies store immutable policy terms. Product configs are not mutated after creation; products can only be deactivated for future purchases.

## Paused System

Mitigation: emergency pause blocks purchases, claims, cancellation, and withdrawals. Reserve funding remains available.
