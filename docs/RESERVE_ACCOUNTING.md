# Reserve Accounting

`InsurancePool` is the only token custodian.

## Definitions

```text
tokenBalance = paymentToken.balanceOf(pool)
claimReserveBalance = tokenBalance - accruedProtocolFees
availableReserve = claimReserveBalance - totalLockedCoverage
```

Views return zero instead of underflowing if an unexpected external token condition makes a subtraction unsafe.

## Purchase

Before locking coverage:

```text
availableReserve >= coverageAmount
productExposure + coverageAmount <= product.maxActiveExposure
```

After purchase:

```text
totalLockedCoverage += coverageAmount
activeExposureByProduct[productId] += coverageAmount
accruedProtocolFees += protocolFee
```

## Premium Models

Flat-rate products:

```text
grossPremium = coverageAmount * premiumRateBps / 10_000
```

Duration-tiered products:

```text
grossPremium = ceil(coverageAmount * annualRateBps * duration / 365 days / 10_000)
```

Tiered gross premium uses ceiling rounding so a valid positive coverage, duration, and rate cannot round down to zero. Protocol fees use the same formula for both models:

```text
protocolFee = grossPremium * protocolFeeRateBps / 10_000
```

## Release Events

Locked coverage is released once on payout, denial, expiration, or cancellation.

## Withdrawals

Protocol fees are withdrawn only from `accruedProtocolFees`. Excess reserve withdrawals require:

```text
availableReserve >= amount
```

Payment-token rescue is blocked, so admin cannot drain USDT reserves through rescue.

## Example

Reserve funded: `10,000 USDT`.

Policy: `100 USDT` coverage, 5% premium, 10% protocol fee.

```text
grossPremium = 5 USDT
protocolFee = 0.5 USDT
reservePremium = 4.5 USDT
lockedCoverage = 100 USDT
claimReserveBalance = 10,004.5 USDT
availableReserve = 9,904.5 USDT
```
