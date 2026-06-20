# Invariant Map

## Reserve Solvency

Invariant:

```text
totalLockedCoverage <= claimReserveBalance
```

Covered by:

- `test/invariant/InsuranceInvariant.t.sol`
- purchase checks in `InsuranceCore`
- lock checks in `InsurancePool`

## Product Exposure

Invariant:

```text
activeExposureByProduct[productId] <= product.maxActiveExposure
```

Covered by:

- `InsuranceCore.buyPolicy`
- `InsurancePool.lockCoverage`
- invariant handler exposure checks

## Locked Coverage Releases Once

Terminal states release locked coverage exactly once:

- `Paid`
- `Denied`
- `Expired`
- `Cancelled`

Covered by unit, integration, and invariant tests.

## Premium And Fee Accounting

Flat-rate products:

```text
grossPremium = coverageAmount * premiumRateBps / 10_000
```

Duration-tiered products:

```text
grossPremium = ceil(coverageAmount * annualRateBps * duration / 365 days / 10_000)
```

Protocol fee:

```text
protocolFee = grossPremium * protocolFeeRateBps / 10_000
```

Covered by `TieredPricingTest`, fee accounting tests, and reserve invariants.

## Oracle Settlement

Claims can settle only when the oracle result:

- exists;
- is finalized;
- has `observedAt` inside the policy coverage window.

Covered by core unit tests, recorded-oracle unit tests, and recorded-oracle settlement integration tests.

## Immutable Terms

Purchased policies store `termsHash`, `riskId`, premium, fee, coverage, and coverage window. Product deactivation affects future purchases only.

Covered by invariant tests and policy lifecycle unit tests.
