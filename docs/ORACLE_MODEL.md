# Oracle Model

The core consumes only `IInsuranceOracle.getRiskResult(bytes32 riskId)`.

## Result Fields

- `exists`: result has been reported.
- `finalized`: final settlement is allowed.
- `triggered`: whether the policy pays.
- `observedAt`: objective event timestamp.
- `reportedAt`: oracle reporting timestamp.
- `dataHash`: hash of off-chain source data.
- `observedValue`: price/index value.

## Manual Oracle

`ManualResultOracle` is role-gated and intended for deterministic tests, local demos, and testnet simulations. Finalized results cannot be overwritten.

## Chainlink Adapter

`ChainlinkPriceFeedOracle` registers immutable risk configs:

```text
riskId -> feed, trigger direction, trigger value, staleness tolerance
```

It rejects missing rounds, non-positive answers, and stale data. Thresholds are expressed in feed answer units.

This adapter reads the latest feed answer at settlement time. It is useful for demos and fork smoke tests, but it does not store a history of every in-window observation.

## Keeper-Recorded Chainlink Adapter

`KeeperRecordedChainlinkOracle` registers immutable risk configs:

```text
riskId -> feed, trigger direction, trigger value, start time, end time, staleness tolerance
```

Only `KEEPER_ROLE` can call `recordLatest`. The adapter rejects unregistered risks, missing rounds, non-positive answers, stale answers, and observations outside the registered risk window.

Default result policy:

- trigger wins;
- the first triggered in-window observation finalizes permanently;
- non-trigger observations remain unfinalized until `finalizeNoTrigger` is called after `endTime`;
- non-trigger finalization requires at least one recorded non-trigger observation.

## Risk ID Construction

Core computes:

```text
keccak256(chainId, productId, oracle, feedOrEventId, direction, triggerValue, startTime, endTime, externalRefHash)
```

`buyPolicy` uses `product.riskSource` as `feedOrEventId`. Manual/demo products usually set it to `address(0)`. Chainlink products should set it to the feed address so risk registration and policy purchase compute the same `riskId`.

## Trust Assumptions

- Manual oracle reporters are trusted for demo/testnet use.
- Chainlink feed security depends on the selected feed.
- Recorded oracle correctness depends on keeper availability and honest role administration.
- Core verifies finality and coverage-window observation before settlement.
- If oracle data never arrives, active policies can expire after the claim window.
