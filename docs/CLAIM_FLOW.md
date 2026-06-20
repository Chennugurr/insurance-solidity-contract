# Claim Flow

## Purchase

```mermaid
sequenceDiagram
    actor Buyer
    participant Core as InsuranceCore
    participant Registry as ProductRegistry
    participant Pool as InsurancePool
    Buyer->>Pool: approve premium
    Buyer->>Core: buyPolicy(product, coverage, window, refHash)
    Core->>Registry: getProduct
    Core->>Pool: getAvailableReserve / exposure
    Core->>Pool: collectPremiumFrom
    Core->>Pool: lockCoverage
    Core-->>Buyer: policyId
```

## Oracle Result

```mermaid
sequenceDiagram
    actor Reporter
    participant Oracle as ManualResultOracle
    Reporter->>Oracle: submitResult(riskId, triggered, observedAt, dataHash, value, finalized)
    Oracle-->>Oracle: reject overwrite if finalized
```

Recorded Chainlink products use a keeper instead:

```mermaid
sequenceDiagram
    actor Keeper
    participant Oracle as KeeperRecordedChainlinkOracle
    participant Feed as Chainlink Feed
    Keeper->>Oracle: recordLatest(riskId)
    Oracle->>Feed: latestRoundData()
    alt trigger met
        Oracle-->>Oracle: store and finalize triggered result
    else no trigger
        Oracle-->>Oracle: store non-final observation
        Keeper->>Oracle: finalizeNoTrigger(riskId) after endTime
    end
```

## Settlement

```mermaid
sequenceDiagram
    actor Buyer
    participant Core as InsuranceCore
    participant Oracle as IInsuranceOracle
    participant Pool as InsurancePool
    Buyer->>Core: claim(policyId)
    Core->>Oracle: getRiskResult(riskId)
    alt triggered
        Core-->>Core: status = Paid
        Core->>Pool: releaseAndPay
    else not triggered
        Core-->>Core: status = Denied
        Core->>Pool: releaseCoverage
    end
```

## Expiration

Anyone may expire an active policy after `endTime + claimWindow`. Claim-submitted policies are not expired in v1; they should be settled or denied.

## Cancellation

The policyholder may cancel only before `startTime`. The full gross premium is refunded, the fee accrual is reversed, and locked coverage is released.
